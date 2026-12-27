import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pod_tracker/models/pod_config.dart';
import 'package:pod_tracker/providers/catalog_provider.dart';
import 'package:pod_tracker/providers/pod_provider.dart';
import 'package:pod_tracker/providers/profile_provider.dart';
import 'package:pod_tracker/screens/home_screen.dart';
import 'package:pod_tracker/splash/splash_target.dart';
import 'package:pod_tracker/widgets/floating_dock.dart';
import 'package:pod_tracker/utils/language.dart';
import 'package:pod_tracker/widgets/pod_refresh.dart';

import 'support/app_harness.dart';

/// Muat pertama, tarik-untuk-segarkan, dan keamanan data saat internet lambat.

http.Response reply(http.Request request, Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json'}, request: request);

/// Permintaan yang ditahan sampai tes menjawabnya.
class Held {
  Held(this.request);
  final http.Request request;
  final _answer = Completer<http.Response>();
  Future<http.Response> get response => _answer.future;
  void send(Object body, [int status = 200]) =>
      _answer.complete(reply(request, body, status));
}

/// Tahan GET (atau [method]) ke tabel yang namanya diawali [table].
class Gate {
  Gate(this.table, {this.method = 'GET'});
  final String table;
  final String method;
  final held = <Held>[];
  bool open = false;

  Future<http.Response?> call(http.Request request) async {
    // Baca foto lama juga GET, tapi bukan select penuh.
    if (open ||
        request.method != method ||
        !request.url.path.endsWith(table) ||
        request.url.queryParameters['select'] == 'image_path') {
      return null;
    }
    final h = Held(request);
    held.add(h);
    return h.response;
  }
}

List<Map<String, dynamic>> rows(List<PodConfig> pods) =>
    [for (final p in pods) podConfigToRow(p)];

final card = find.byKey(const Key('first-load-card'));
const loading = 'Memuat data…';
const slow = 'Koneksinya lambat. Masih memuat…';
const stuck = 'Belum berhasil juga. Periksa internetmu.';
const couldNot = 'Belum bisa menyegarkan. Periksa internetmu.';
const pullLabel = 'Tarik untuk segarkan';
const busyLabel = 'Menyegarkan';

Finder labelled(String label) => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label);

Future<void> end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 20));
}

Future<void> tab(WidgetTester tester, IconData icon) async {
  await tester.tap(find.descendant(
      of: find.byType(FloatingDock), matching: find.byIcon(icon)).first);
  await settle(tester);
}

/// Tarik dari [finder] sejauh [distance] lalu lepas.
Future<void> pull(WidgetTester tester, Finder finder, [double distance = 300]) async {
  await tester.drag(finder.first, Offset(0, distance));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  late Directory tmp;

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('pod_load_');
    Hive.init(tmp.path);
    Hive.registerAdapter(PodConfigAdapter());
    await loadAppFont();
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));
  tearDown(() async {
    appLanguage = AppLanguage.id;
    await Hive.close();
  });

  Future<AppHarness> show(WidgetTester tester, Gate? gate,
          {List<PodConfig> items = const [],
          AppLanguage lang = AppLanguage.id,
          bool syncFails = false,
          Widget home = const HomeScreen(),
          double scale = 1}) =>
      AppHarness.pump(tester, home,
          lang: lang,
          items: items,
          intercept: gate?.call,
          sync: false,
          syncFails: syncFails,
          scale: scale);

  group('muat pertama', () {
    for (final (lang, texts, again) in [
      (AppLanguage.id, [loading, slow, stuck], 'Coba lagi'),
      (
        AppLanguage.en,
        [
          'Loading data…',
          'Slow connection. Still loading…',
          'Still not working. Check your internet.'
        ],
        'Try again'
      ),
    ]) {
      testWidgets('tahapan ${lang.name} dihitung sesudah splash', (tester) async {
        final gate = Gate('pod_configs');
        final cover = ValueNotifier(true);
        await show(tester, gate,
            lang: lang,
            home: SplashScope(
                targets: SplashTargets(), notifier: cover, child: const HomeScreen()));
        await tester.pump(const Duration(seconds: 20));
        expect(card, findsNothing);
        cover.value = false;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        expect(card, findsNothing);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text(texts[0]), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 4200));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(texts[1]), findsOneWidget);
        expect(find.text(again), findsNothing);
        await tester.pump(const Duration(seconds: 10));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(texts[2]), findsOneWidget);
        expect(find.widgetWithText(FilledButton, again), findsOneWidget);
        await end(tester);
      });
    }

    testWidgets('coba lagi memulai percobaan baru; jawaban lama diabaikan',
        (tester) async {
      final gate = Gate('pod_configs');
      final app = await show(tester, gate);
      expect(gate.held, hasLength(1));
      await tester.pump(const Duration(seconds: 16));
      await tester.tap(find.widgetWithText(FilledButton, 'Coba lagi'));
      await settle(tester);
      expect(gate.held, hasLength(2));
      expect(find.text(loading), findsOneWidget);

      // Jawaban lama datang dulu: tidak mengubah apa pun, penanda muat tetap.
      gate.held[0].send(rows([samplePod('old', liquid: 'Basi')]));
      await settle(tester);
      expect(app.pods.isLoading, isTrue);
      expect(app.pods.configs, isEmpty);
      expect(app.box.get('old'), isNull);

      gate.held[1].send(rows([samplePod('new', liquid: 'Segar')]));
      await settle(tester);
      expect(app.pods.isLoading, isFalse);
      expect(find.text('Segar'), findsOneWidget);
      expect(find.text('Basi'), findsNothing);
      await end(tester);
    });

    testWidgets('muat cepat tanpa kartu; data di HP tampil seketika', (tester) async {
      final gate = Gate('pod_configs');
      await show(tester, gate, items: [samplePod('a')]);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('Mango Ice'), findsOneWidget);
      expect(card, findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await end(tester);

      final quick = await show(tester, null);
      await quick.pods.syncData();
      await settle(tester);
      expect(card, findsNothing);
      expect(find.text('Belum ada pod'), findsOneWidget);
      await end(tester);
    });

    testWidgets('arsip dan statistik tidak mengaku kosong selagi memuat', (tester) async {
      final gate = Gate('pod_configs');
      await show(tester, gate);
      await tab(tester, Icons.archive_rounded);
      expect(find.text('Arsip kosong'), findsNothing);
      expect(card, findsOneWidget);
      await tab(tester, Icons.insights_rounded);
      expect(find.text('Belum cukup data'), findsNothing);
      expect(card, findsOneWidget);
      gate.held.single.send([]);
      await settle(tester);
      expect(find.text('Belum cukup data'), findsOneWidget);
      await tab(tester, Icons.archive_rounded);
      expect(find.text('Arsip kosong'), findsOneWidget);
      await end(tester);
    });

    testWidgets('gagal tanpa data bukan akun kosong, dan bisa diulang', (tester) async {
      final gate = Gate('pod_configs');
      await show(tester, gate);
      gate.held.single.send({'message': 'x'}, 500);
      await settle(tester);
      expect(find.text('Data belum termuat'), findsOneWidget);
      expect(find.text('Periksa internetmu, lalu coba lagi.'), findsOneWidget);
      expect(find.textContaining('Gagal sinkronisasi'), findsNothing);
      expect(find.text('Belum ada pod'), findsNothing);
      await tab(tester, Icons.archive_rounded);
      expect(find.text('Data belum termuat'), findsOneWidget);
      await tab(tester, Icons.insights_rounded);
      expect(find.text('Data belum termuat'), findsOneWidget);
      await tester.tap(find.text('Coba lagi'));
      await settle(tester);
      expect(gate.held, hasLength(2));
      expect(find.text('Data belum termuat'), findsNothing);
      gate.held[1].send([]);
      await settle(tester);
      expect(find.text('Belum cukup data'), findsOneWidget);
      await end(tester);
    });
  });

  group('tarik untuk segarkan', () {
    testWidgets('di bawah ambang batal; di atas ambang menyegarkan, isi tetap',
        (tester) async {
      final handle = tester.ensureSemantics();
      final gate = Gate('pod_configs')..open = true;
      final app = await show(tester, gate, items: [samplePod('a')]);
      await app.pods.syncData();
      await settle(tester);
      gate.open = false;

      await pull(tester, find.text('Mango Ice'), 100);
      await settle(tester);
      expect(gate.held, isEmpty);

      final finger = await tester.startGesture(tester.getCenter(find.text('Mango Ice')));
      for (var i = 0; i < 6; i++) {
        await finger.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(labelled(pullLabel), findsOneWidget);
      for (var i = 0; i < 8; i++) {
        await finger.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await settle(tester);
      expect(gate.held, hasLength(1));
      expect(labelled(busyLabel), findsOneWidget);
      expect(find.text('Mango Ice'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      // Tarikan kedua selagi menyegarkan tidak berbuat apa-apa.
      await pull(tester, find.text('Mango Ice'));
      expect(gate.held, hasLength(1));

      gate.held.single.send(rows([samplePod('a', liquid: 'Mango Baru')]));
      await settle(tester);
      expect(labelled(busyLabel), findsNothing);
      expect(find.text('Mango Baru'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await end(tester);
      handle.dispose();
    });

    testWidgets('batas 15 detik memberi tahu, permintaan boleh terus jalan',
        (tester) async {
      final gate = Gate('pod_configs')..open = true;
      final app = await show(tester, gate, items: [samplePod('a', active: false)]);
      await app.pods.syncData();
      await tab(tester, Icons.archive_rounded);
      gate.open = false;
      await pull(tester, find.text('Mango Ice'));
      await tester.pump(const Duration(seconds: 14));
      expect(labelled(busyLabel), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(labelled(busyLabel), findsNothing);
      expect(find.text(couldNot), findsOneWidget);
      expect(app.pods.isLoading, isTrue);
      await end(tester);
    });

    testWidgets('gagal: banner Tracker saja, layar lain dengan snackbar', (tester) async {
      final app = await show(tester, null, items: [samplePod('a')], syncFails: true);
      await app.pods.syncData();
      await settle(tester);
      await pull(tester, find.text('Mango Ice'));
      await settle(tester);
      expect(find.textContaining('Gagal sinkronisasi'), findsOneWidget);
      expect(find.text(couldNot), findsNothing);
      await tab(tester, Icons.insights_rounded);
      await pull(tester, find.text('Total pod'));
      await settle(tester);
      expect(find.text(couldNot), findsOneWidget);
      expect(find.text('Total pod'), findsOneWidget);
      await end(tester);
    });

    testWidgets('daftar kosong dan keadaan gagal juga bisa ditarik', (tester) async {
      final gate = Gate('pod_configs');
      await show(tester, gate);
      gate.held[0].send([]);
      await settle(tester);
      // Dari ruang kosong di bawah isi, bukan hanya dari teksnya.
      await tester.dragFrom(const Offset(180, 640), const Offset(0, 300));
      await settle(tester);
      expect(gate.held, hasLength(2));
      expect(find.text('Belum ada pod'), findsOneWidget);
      gate.held[1].send([]);
      await settle(tester);
      await tab(tester, Icons.archive_rounded);
      await pull(tester, find.text('Arsip kosong'));
      expect(gate.held, hasLength(3));
      await end(tester);
    });

    testWidgets('geser mendatar, geser arsip, dan tengah daftar tidak memicu',
        (tester) async {
      final gate = Gate('pod_configs')..open = true;
      final items = [for (var i = 0; i < 4; i++) samplePod('$i', liquid: 'Liquid $i')];
      final app = await show(tester, gate, items: items);
      await app.pods.syncData();
      await settle(tester);
      gate.open = false;
      await tester.drag(find.byType(FilterChip).first, const Offset(300, 0));
      await settle(tester);
      expect(gate.held, isEmpty);
      await tester.drag(find.byType(Dismissible).first, const Offset(-100, 0));
      await settle(tester);
      expect(gate.held, isEmpty);
      // Gulir ke tengah, lalu satu tarikan panjang yang melewati puncak.
      final list = find.byType(PodRefresh);
      await tester.drag(list.first, const Offset(0, -400));
      await settle(tester);
      await tester.drag(list.first, const Offset(0, 900));
      await settle(tester);
      expect(gate.held, isEmpty);
      await end(tester);
    });

    testWidgets('panduan tetap tampil selagi disegarkan', (tester) async {
      final gate = Gate('vape_catalogs')..open = true;
      await show(tester, gate);
      await tab(tester, Icons.menu_book_rounded);
      gate.open = false;
      await pull(tester, find.text('Freebase'));
      expect(gate.held, hasLength(1));
      expect(find.text('Freebase'), findsOneWidget);
      expect(card, findsNothing);
      gate.held.single.send({'message': 'x'}, 500);
      await settle(tester);
      expect(find.text('Freebase'), findsOneWidget);
      expect(find.text(couldNot), findsOneWidget);
      await end(tester);
    });

    testWidgets('profil: disegarkan saat dilihat, tidak saat diedit', (tester) async {
      final gate = Gate('profiles')..open = true;
      await show(tester, gate);
      await tab(tester, Icons.person_rounded);
      gate.open = false;
      await pull(tester, find.text('Sam'));
      expect(gate.held, hasLength(1));
      expect(find.text('Sam'), findsOneWidget);
      gate.held.single.send([
        {'nickname': 'Sami', 'bio': 'x', 'avatar_url': null}
      ]);
      await settle(tester);
      expect(find.text('Sami'), findsOneWidget);

      await tapOn(tester, find.text('Edit profil'));
      await tester.enterText(find.byType(TextField).first, 'Ketikan');
      await pull(tester, find.byType(TextField));
      await settle(tester);
      expect(gate.held, hasLength(1));
      expect(find.text('Ketikan'), findsOneWidget);
      await end(tester);
    });

    testWidgets('pembaca layar punya aksi Segarkan', (tester) async {
      final handle = tester.ensureSemantics();
      final gate = Gate('pod_configs')..open = true;
      final app = await show(tester, gate, items: [samplePod('a')]);
      await app.pods.syncData();
      await settle(tester);
      gate.open = false;
      final action = tester
          .widgetList<Semantics>(find.byType(Semantics))
          .expand((s) => s.properties.customSemanticsActions?.entries ??
              const <MapEntry<CustomSemanticsAction, VoidCallback>>[])
          .firstWhere((e) => e.key.label == 'Segarkan');
      action.value();
      await settle(tester);
      expect(gate.held, hasLength(1));
      await end(tester);
      handle.dispose();
    });
  });

  group('keamanan sinkron', () {
    late Box<PodConfig> box;
    late Gate select;
    late Gate upsert;
    late SupabaseClient client;
    var user = 'u1';
    var posts = 0;

    setUp(() async {
      user = 'u1';
      posts = 0;
      select = Gate('pod_configs');
      upsert = Gate('pod_configs', method: 'POST')..open = true;
      box = await Hive.openBox<PodConfig>('podBox');
      await box.clear();
      client = SupabaseClient('http://localhost', 'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            if (request.method == 'POST') posts++;
            return await select.call(request) ??
                await upsert.call(request) ??
                reply(request, [], request.method == 'GET' ? 200 : 201);
          }));
    });

    PodProvider provider() => PodProvider(
        box: box, client: client, autoSync: false, currentUserId: () => user);

    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 200 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(done(), isTrue);
    }

    test('tambah, ubah, dan hapus selagi select menggantung tetap utuh', () async {
      await box.put('edit', samplePod('edit', liquid: 'Lama'));
      await box.put('gone', samplePod('gone'));
      await box.put('stale', samplePod('stale'));
      final pods = provider();
      final sync = pods.syncData();
      await until(() => select.held.length == 1);

      await pods.addConfig(samplePod('new', liquid: 'Baru'));
      await pods.updateConfig(samplePod('edit', liquid: 'Diubah'));
      await pods.deleteConfig('gone');
      select.held.single.send(rows([samplePod('edit', liquid: 'Lama'), samplePod('gone')]));
      expect(await sync, isTrue);

      expect(box.get('new')!.liquidName, 'Baru');
      expect(box.get('edit')!.liquidName, 'Diubah');
      expect(box.get('gone'), isNull);
      // Sudah synced sebelum select dan tidak ada di server: dibersihkan.
      expect(box.get('stale'), isNull);
    });

    test('baris pending tidak ditimpa dan tidak dihapus', () async {
      upsert.open = false;
      await box.put('p', samplePod('p', liquid: 'Lokal', status: 'pending'));
      final pods = provider();
      final sync = pods.syncData();
      await until(() => upsert.held.length == 1);
      upsert.held.single.send({'message': 'x'}, 500);
      await until(() => select.held.length == 1);
      select.held.single.send(rows([samplePod('p', liquid: 'Server')]));
      await sync;
      expect(box.get('p')!.liquidName, 'Lokal');
      expect(box.get('p')!.syncStatus, 'pending');
    });

    test('logout selagi permintaan jalan tidak menulis apa pun', () async {
      await box.put('mine', samplePod('mine'));
      final pods = provider();
      final sync = pods.syncData();
      await until(() => select.held.length == 1);
      pods.clearData();
      expect(pods.isLoading, isFalse);
      select.held.single.send(rows([samplePod('late')]));
      await sync;
      expect(box.get('late'), isNull);
      expect(box.get('mine'), isNotNull);
      expect(pods.configs, isEmpty);
    });

    test('ganti akun: jawaban akun lama diabaikan, barisnya tidak tampil', () async {
      await box.put('mine', samplePod('mine'));
      final pods = provider();
      final first = pods.syncData();
      await until(() => select.held.length == 1);
      user = 'u2';
      expect(pods.configs, isEmpty);
      final second = pods.syncData();
      await until(() => select.held.length == 2);
      select.held[0].send(rows([samplePod('late')]));
      await first;
      expect(box.get('late'), isNull);
      expect(pods.isLoading, isTrue);
      expect(pods.configs, isEmpty);
      select.held[1].send([]);
      await second;
      expect(pods.configs, isEmpty);
      expect(box.get('mine'), isNotNull);
    });

    test('otomatis menumpang; percobaan baru tidak mengunggah dua kali', () async {
      upsert.open = false;
      await box.put('p', samplePod('p', status: 'pending'));
      final pods = provider();
      final a = pods.syncData();
      expect(identical(pods.syncData(), a), isTrue);
      await until(() => upsert.held.length == 1);
      final b = pods.syncData(fresh: true);
      await until(() => select.held.length == 1);
      expect(posts, 1);
      upsert.held.single.send([], 201);
      select.held.single.send([]);
      expect(await a, isTrue);
      expect(await b, isTrue);
      await until(() => box.get('p')!.syncStatus == 'synced');
      expect(posts, 1);
      // Jawaban select kosong diambil sebelum unggahan selesai: baris tetap ada.
      expect(box.get('p'), isNotNull);
    });

    test('menghapus baris terakhir tidak membuat layar "belum termuat"', () async {
      await box.put('a', samplePod('a'));
      final pods = provider();
      final sync = pods.syncData();
      await until(() => select.held.length == 1);
      await pods.deleteConfig('a');
      expect(pods.configs, isEmpty);
      expect(pods.hasLoaded, isTrue);
      select.held.single.send([]);
      await sync;
    });

    test('profil: menyegarkan tanpa cache tidak memuat ulang layar, akun lain bersih', () async {
      final settings = await Hive.openBox('settings');
      await settings.clear();
      final profiles = Gate('profiles');
      final profile = ProfileProvider(
          client: SupabaseClient('http://localhost', 'test-key',
              authOptions: const AuthClientOptions(autoRefreshToken: false),
              httpClient: MockClient((request) async =>
                  await profiles.call(request) ?? reply(request, []))),
          settings: settings,
          currentUserId: () => user);
      await until(() => profiles.held.length == 1);
      expect(profile.firstLoad, isTrue);
      profiles.held[0].send({'message': 'x'}, 500);
      await until(() => !profile.isLoading);
      final again = profile.loadProfile(fresh: true);
      expect(profile.firstLoad, isFalse);
      await until(() => profiles.held.length == 2);
      profiles.held[1].send([
        {'nickname': 'A', 'bio': '', 'avatar_url': null}
      ]);
      await again;

      user = 'u2';
      profile.loadProfile();
      expect(profile.nickname, isEmpty);
      expect(profile.firstLoad, isTrue);
      await until(() => profiles.held.length == 3);
      profiles.held[2].send([]);
      await until(() => !profile.isLoading);
    });

    test('profil dan katalog: jawaban percobaan lama diabaikan', () async {
      final settings = await Hive.openBox('settings');
      await settings.clear();
      final profiles = Gate('profiles');
      final catalogs = Gate('vape_catalogs');
      final slowClient = SupabaseClient('http://localhost', 'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async =>
              await profiles.call(request) ??
              await catalogs.call(request) ??
              reply(request, [])));
      final profile = ProfileProvider(
          client: slowClient, settings: settings, currentUserId: () => user);
      final catalog = CatalogProvider(client: slowClient);
      await until(() => profiles.held.length == 1 && catalogs.held.length == 1);
      final newProfile = profile.loadProfile(fresh: true);
      final newCatalog = catalog.fetchCatalogs(fresh: true);
      await until(() => profiles.held.length == 2 && catalogs.held.length == 2);

      profiles.held[0].send({'message': 'x'}, 500);
      catalogs.held[0].send(catalogRows);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(profile.isLoading, isTrue);
      expect(catalog.isLoading, isTrue);
      expect(catalog.catalogs, isEmpty);

      profiles.held[1].send([
        {'nickname': 'Baru', 'bio': '', 'avatar_url': null}
      ]);
      catalogs.held[1].send(catalogRows.take(1).toList());
      expect(await newProfile, isTrue);
      expect(await newCatalog, isTrue);
      expect(profile.nickname, 'Baru');
      expect(catalog.catalogs, hasLength(1));
      expect(profile.isLoading || catalog.isLoading, isFalse);
    });
  });
}
