import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pod_tracker/models/pod_config.dart';
import 'package:pod_tracker/providers/pod_provider.dart';
import 'package:pod_tracker/providers/profile_provider.dart';
import 'package:pod_tracker/screens/add_config_screen.dart';
import 'package:pod_tracker/theme/app_theme.dart';
import 'package:pod_tracker/utils/photo_storage.dart';
import 'package:pod_tracker/utils/ui_helpers.dart';
import 'package:pod_tracker/widgets/app_widgets.dart';

/// Regresi untuk bug hasil QA emulator (PR #6, #7, #8).
void main() {
  late Directory tmp;
  late SupabaseClient offline;

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('pod_reg_');
    Hive.init(tmp.path);
    Hive.registerAdapter(PodConfigAdapter());
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  setUp(() {
    // Port 9 (discard) menolak koneksi: request gagal seketika = offline.
    offline = SupabaseClient('http://127.0.0.1:9', 'test-key');
  });

  tearDown(() async {
    await offline.dispose();
    await Hive.close();
    for (final f in tmp.listSync()) {
      if (f.path.endsWith('.hive') || f.path.endsWith('.lock')) f.deleteSync();
    }
  });

  group('PR #7', () {
    testWidgets(
        'MaxWidth di bottomNavigationBar setinggi child dan body tetap terlihat',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: const Text('isi body'),
          bottomNavigationBar: MaxWidth(
            width: 300,
            child: const SizedBox(
                key: Key('bar'), width: double.infinity, height: 56),
          ),
        ),
      ));
      expect(find.text('isi body'), findsOneWidget);
      final h = tester.getSize(find.byType(MaxWidth)).height;
      expect(h, 56);
      expect(tester.getSize(find.byKey(const Key('bar'))).width, 300);
    });

    testWidgets(
        'showActionAnimation mengembalikan Future; setelah selesai hanya dialog yang tertutup',
        (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(builder: (c) {
          ctx = c;
          return const Scaffold(body: Text('halaman bawah'));
        }),
      ));
      final nav = Navigator.of(ctx);
      final future = showActionAnimation(ctx, 'Halo', Icons.check, Colors.green);
      expect(future, isA<Future<void>>());
      var done = false;
      future.then((_) => done = true);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Halo'), findsOneWidget);
      expect(done, isFalse); // Future baru selesai setelah dialog tertutup
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pumpAndSettle();
      expect(done, isTrue);
      expect(find.text('Halo'), findsNothing);
      expect(find.text('halaman bawah'), findsOneWidget);
      expect(nav.canPop(), isFalse); // rute dasar tidak ikut terpop
    });

    testWidgets(
        'simpan setingan: form tertutup, rute sebelumnya tetap tampil, data pending tersimpan offline',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final box = await Hive.openBox<PodConfig>('podBox', bytes: Uint8List(0));
      final pods = PodProvider(
          box: box,
          client: offline,
          autoSync: false,
          currentUserId: () => 'user-1');
      addTearDown(pods.dispose);

      await tester.pumpWidget(ChangeNotifierProvider<PodProvider>.value(
        value: pods,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.push(ctx,
                      MaterialPageRoute(builder: (_) => const AddConfigScreen())),
                  child: const Text('Buka form'),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Buka form'));
      await tester.pumpAndSettle();
      expect(find.byType(AddConfigScreen), findsOneWidget);

      await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama liquid'), 'Mangga');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Resistance (Ω)'), '0.8');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Wattage (W)'), '20');
      await tester.tap(find.text('Simpan setingan'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pumpAndSettle();

      expect(find.byType(AddConfigScreen), findsNothing);
      expect(find.text('Buka form'), findsOneWidget);
      expect(box.values, hasLength(1));
      expect(box.values.single.syncStatus, 'pending');
      expect(box.values.single.userId, 'user-1');
    });

    test('ProfileProvider offline dengan cache: profil dikenal dan tidak dipaksa isi profil',
        () async {
      final settings = await Hive.openBox('settings');
      await settings.put('profile_u1',
          {'nickname': 'Rio', 'bio': 'b', 'avatar_url': null});
      final p = ProfileProvider(
          client: offline, settings: settings, currentUserId: () => 'u1');
      await p.loadProfile();
      expect(p.profileKnown, isTrue);
      expect(p.nickname, 'Rio');
      expect(p.mustCompleteProfile, isFalse);
      expect(p.isLoading, isFalse);
      p.dispose();
    });

    test('ProfileProvider offline tanpa cache: tidak memaksa layar profil wajib',
        () async {
      final settings = await Hive.openBox('settings');
      final p = ProfileProvider(
          client: offline, settings: settings, currentUserId: () => 'u1');
      await p.loadProfile();
      expect(p.profileKnown, isFalse);
      expect(p.mustCompleteProfile, isFalse);
      expect(p.isLoading, isFalse);
      p.dispose();
    });

    testWidgets('StoragePhoto menampilkan Image dari disk cache tanpa memanggil resolver',
        (tester) async {
      final file = File('${tmp.path}/cached.png')
        ..writeAsBytesSync(_png1x1);
      var resolverCalls = 0;
      final oldLookup = StoragePhoto.cacheLookup;
      final oldResolver = StoragePhoto.resolver;
      addTearDown(() {
        StoragePhoto.cacheLookup = oldLookup;
        StoragePhoto.resolver = oldResolver;
      });
      StoragePhoto.cacheLookup = (path) async => FileInfo(
          const LocalFileSystem().file(file.path),
          FileSource.Cache,
          DateTime.now().add(const Duration(days: 1)),
          path);
      StoragePhoto.resolver = SignedUrlResolver.withFetcher((path) async {
        resolverCalls++;
        throw StateError('offline');
      });

      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 100,
                height: 100,
                child: StoragePhoto(value: 'uid/foto.jpg'))),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(resolverCalls, 0);
    });
  });

  group('PR #6', () {
    test('SignedUrlResolver.resolve selesai dan panggilan bersamaan berbagi satu fetch',
        () async {
      var fetches = 0;
      final gate = Completer<String>();
      final r = SignedUrlResolver.withFetcher((path) {
        fetches++;
        return gate.future;
      });
      final a = r.resolve('uid/a.jpg');
      final b = r.resolve('uid/a.jpg');
      gate.complete('https://x/signed');
      expect(await a.timeout(const Duration(seconds: 1)), 'https://x/signed');
      expect(await b.timeout(const Duration(seconds: 1)), 'https://x/signed');
      expect(fetches, 1);
      // Setelah selesai, panggilan berikutnya dari cache memori.
      expect(await r.resolve('uid/a.jpg').timeout(const Duration(seconds: 1)),
          'https://x/signed');
      expect(fetches, 1);
    });
  });

  group('PR #8', () {
    testWidgets(
        'simpan dengan resistance kosong di layar pendek: field resistance terlihat dan fokus',
        (tester) async {
      tester.view.physicalSize = const Size(400, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Font uji (Ahem) lebih lebar dari font asli: abaikan overflow dropdown.
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exception.toString().contains('overflowed')) return;
        oldOnError?.call(d);
      };
      addTearDown(() => FlutterError.onError = oldOnError);

      final box = await Hive.openBox<PodConfig>('podBox', bytes: Uint8List(0));
      final pods = PodProvider(
          box: box,
          client: offline,
          autoSync: false,
          currentUserId: () => 'user-1');
      addTearDown(pods.dispose);

      await tester.pumpWidget(ChangeNotifierProvider<PodProvider>.value(
        value: pods,
        child: MaterialApp(
            theme: AppTheme.light, home: const AddConfigScreen()),
      ));
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama liquid'), 'Mangga');
      await tester.pump();
      // Layar pendek: field resistance berada di luar layar. Dulu ListView
      // tidak membangunnya, sehingga validate() melewatinya dan Simpan
      // melempar FormatException; kini semua field selalu dibangun.
      final field = find.widgetWithText(TextFormField, 'Resistance (Ω)',
          skipOffstage: false);
      expect(tester.getRect(field).top, greaterThan(700 - 80));

      await tester.tap(find.text('Simpan setingan'));
      await tester.pumpAndSettle();

      expect(field, findsOneWidget);
      final rect = tester.getRect(field);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(700 - 80));
      final editable = tester.widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)));
      expect(editable.focusNode.hasFocus, isTrue);
    });
  });

  group('best setup', () {
    testWidgets('typing a known liquid shows card; button fills fields',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exception.toString().contains('overflowed')) return;
        oldOnError?.call(d);
      };
      addTearDown(() => FlutterError.onError = oldOnError);

      final box = await Hive.openBox<PodConfig>('podBox', bytes: Uint8List(0));
      final seed = PodConfig(
            id: 'x', userId: 'user-1', deviceName: 'Oxva Nexlim',
            resistance: 0.6, liquidName: 'Mangga', optimalWattage: 22,
            airflowLevel: 'Terbuka Penuh', flavorRating: 4.5,
            dateStarted: DateTime(2026, 11, 12), notes: 'segar',
          );
      final pods = PodProvider(
          box: box, client: offline, autoSync: false,
          currentUserId: () => 'user-1');
      addTearDown(pods.dispose);
      await pods.addConfig(seed);

      await tester.pumpWidget(ChangeNotifierProvider<PodProvider>.value(
        value: pods,
        child: MaterialApp(theme: AppTheme.light, home: const AddConfigScreen()),
      ));
      expect(find.text('Pakai setelan ini'), findsNothing);
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama liquid'), 'mangga ');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Setup terbaik: 0.6'), findsOneWidget);

      await tester.tap(find.text('Pakai setelan ini'));
      await tester.pump();
      expect(find.widgetWithText(TextFormField, '0.6'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '22'), findsOneWidget);
    });
  });
}

const _png1x1 = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xFF, 0xFF, 0x3F,
  0x00, 0x05, 0xFE, 0x02, 0xFE, 0xA7, 0x35, 0x81, 0x84, 0x00, 0x00, 0x00,
  0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];
