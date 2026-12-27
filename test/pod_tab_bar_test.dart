import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;

import 'package:pod_tracker/models/pod_config.dart';
import 'package:pod_tracker/screens/add_config_screen.dart';
import 'package:pod_tracker/screens/home_screen.dart';
import 'package:pod_tracker/screens/info_screen.dart';
import 'package:pod_tracker/screens/profile_screen.dart';
import 'package:pod_tracker/screens/views/archive_view.dart';
import 'package:pod_tracker/screens/views/stats_view.dart';
import 'package:pod_tracker/screens/views/tracker_view.dart';
import 'package:pod_tracker/theme/app_theme.dart';
import 'package:pod_tracker/theme/app_tokens.dart';
import 'package:pod_tracker/utils/language.dart';
import 'package:pod_tracker/widgets/pod_tab_bar.dart';

import 'support/app_harness.dart';

/// Menu bawah "pod terisi": isi cairan, ketuk, geser, ukuran, sembunyi, ruang.

const labelsId = ['Statistik', 'Arsip', 'Tracker', 'Panduan', 'Profil'];
const labelsEn = ['Stats', 'Archive', 'Tracker', 'Guide', 'Profile'];

const icons = [
  Icons.insights_rounded,
  Icons.archive_rounded,
  Icons.list_alt_rounded,
  Icons.menu_book_rounded,
  Icons.person_rounded,
];

final bar = find.byType(PodTabBar);
final fab = find.byType(FloatingActionButton);
Finder tabAt(int i) => find.byKey(ValueKey(icons[i]));

PodTabBarState state(WidgetTester tester) => tester.state<PodTabBarState>(bar);
PodLiquid liquid(WidgetTester tester) => state(tester).liquid;
List<double> levels(WidgetTester tester) => [...liquid(tester).levels];
List<double> only(int i) => [for (var p = 0; p < 5; p++) p == i ? 1.0 : 0.0];

int selected(WidgetTester tester) =>
    tester.widget<PodTabBar>(bar).selectedIndex;

List<PodConfig> many() => [
  for (var i = 0; i < 4; i++) samplePod('p$i', liquid: 'Aktif $i'),
  for (var i = 0; i < 14; i++)
    samplePod('a$i', liquid: 'Lama $i', active: false),
];

/// Menu sendirian, tanpa layar aplikasi.
Widget alone({
  ThemeData? theme,
  double scale = 1,
  bool disableAnimations = false,
  List<String> labels = labelsId,
  ValueChanged<int>? onSelected,
  List<IconData> glyphs = icons,
}) {
  var sel = 0;
  return MaterialApp(
    theme: theme ?? AppTheme.dark,
    debugShowCheckedModeBanner: false,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: disableAnimations,
      ),
      child: RepaintBoundary(key: const ValueKey('foto'), child: child!),
    ),
    home: StatefulBuilder(
      builder: (context, set) => Scaffold(
        bottomNavigationBar: PodTabBar(
          selectedIndex: sel,
          onSelected: (i) {
            onSelected?.call(i);
            set(() => sel = i);
          },
          tabs: [
            for (var i = 0; i < 5; i++)
              PodTab(icon: glyphs[i], label: labels[i]),
          ],
        ),
      ),
    ),
  );
}

void sized(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Hitung getaran.
List<Object?> haptics(WidgetTester tester) {
  final calls = <Object?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') calls.add(call.arguments);
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return calls;
}

void main() {
  late Directory tmp;

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('pod_tabs_');
    Hive.init(tmp.path);
    Hive.registerAdapter(PodConfigAdapter());
    await loadAppFont();
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));
  tearDown(() async {
    appLanguage = AppLanguage.id;
    await Hive.close();
  });

  Future<AppHarness> show(
    WidgetTester tester, {
    List<PodConfig>? items,
    AppLanguage lang = AppLanguage.id,
    ThemeMode mode = ThemeMode.dark,
    double scale = 1,
    Size size = const Size(360, 780),
    bool sync = true,
    bool syncFails = false,
    Future<http.Response?> Function(http.Request)? intercept,
  }) => AppHarness.pump(
    tester,
    const HomeScreen(),
    items: items ?? many(),
    lang: lang,
    mode: mode,
    scale: scale,
    size: size,
    sync: sync,
    syncFails: syncFails,
    intercept: intercept,
  );

  Future<void> go(WidgetTester tester, int i) async {
    await tester.tap(tabAt(i));
    await settle(tester);
  }

  /// Geser daftar di tengah layar.
  Future<void> scroll(WidgetTester tester, double dy) async {
    await tester.dragFrom(const Offset(180, 450), Offset(0, dy));
    await settle(tester);
  }

  bool hidden(WidgetTester tester) =>
      tester.getRect(bar).top >= tester.view.physicalSize.height;

  group('isi pod', () {
    testWidgets('diam: pod aktif penuh, lainnya kosong, ticker mati', (
      tester,
    ) async {
      await tester.pumpWidget(alone());
      expect(levels(tester), only(0));
      expect(state(tester).ticking, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.tap(tabAt(3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      // Yang lama surut selagi yang baru terisi.
      expect(levels(tester)[0], inExclusiveRange(0, 1));
      expect(levels(tester)[3], inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(levels(tester), only(3));
      await tester.pumpAndSettle();
      expect(state(tester).ticking, isFalse);
    });

    testWidgets('uap terbatas, lalu hilang dan ticker berhenti', (
      tester,
    ) async {
      await tester.pumpWidget(alone());
      await tester.tap(tabAt(4));
      var shown = 0;
      var oldest = 0.0;
      for (var f = 0; f < 100; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        final ages = liquid(tester).puffAge.where((a) => a >= 0).toList();
        expect(ages.length, lessThanOrEqualTo(1));
        if (ages.isNotEmpty) {
          shown++;
          oldest = math.max(oldest, ages.single);
        }
      }
      expect(shown, greaterThan(0));
      expect(oldest, lessThan(PodLiquid.puffLife));
      expect(shown * 16, lessThanOrEqualTo(800));
      expect(liquid(tester).puffAge, everyElement(-1));
      expect(state(tester).ticking, isFalse);
    });

    testWidgets('selesai geser di tab baru: satu uap kecil', (tester) async {
      await tester.pumpWidget(alone());
      final finger = await tester.startGesture(tester.getCenter(tabAt(0)));
      await finger.moveTo(tester.getCenter(tabAt(1)));
      await finger.moveTo(tester.getCenter(tabAt(2)));
      await tester.pumpAndSettle();
      expect(liquid(tester).puffAge, everyElement(-1));
      await finger.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(liquid(tester).puffAge[2], greaterThanOrEqualTo(0));
      expect(liquid(tester).puffCount[2], 1);
      await tester.pumpAndSettle();
      expect(liquid(tester).puffAge, everyElement(-1));

      // Kembali ke tab asal: tanpa uap.
      final back = await tester.startGesture(tester.getCenter(tabAt(2)));
      await back.moveTo(tester.getCenter(tabAt(3)));
      await back.moveTo(tester.getCenter(tabAt(2)));
      await back.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(liquid(tester).puffAge, everyElement(-1));
      await tester.pumpAndSettle();
    });

    testWidgets('pod aktif diketuk lagi: guncang, uap, satu getaran', (
      tester,
    ) async {
      final buzz = haptics(tester);
      final seen = <int>[];
      await tester.pumpWidget(alone(onSelected: seen.add));
      await tester.tap(tabAt(0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(liquid(tester).shaking[0], greaterThan(0));
      expect(liquid(tester).puffAge[0], greaterThanOrEqualTo(0));
      expect(levels(tester), only(0));
      expect(seen, isEmpty);
      expect(buzz, ['HapticFeedbackType.lightImpact']);
      await tester.pumpAndSettle();
      expect(liquid(tester).shaking[0], 0);
      expect(state(tester).ticking, isFalse);
    });

    testWidgets('ketukan beruntun lanjut dari tinggi sekarang', (tester) async {
      await tester.pumpWidget(alone());
      await tester.tap(tabAt(4));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (final next in [1, 3, 0]) {
        final before = levels(tester);
        final sizes = [for (var i = 0; i < 5; i++) tester.getSize(tabAt(i))];
        await tester.tap(tabAt(next));
        await tester.pump();
        for (var p = 0; p < 5; p++) {
          expect(levels(tester)[p], moreOrLessEquals(before[p], epsilon: 0.01));
          expect(tester.getSize(tabAt(p)), sizes[p]);
        }
        for (var f = 0; f < 6; f++) {
          final last = levels(tester);
          await tester.pump(const Duration(milliseconds: 16));
          for (var p = 0; p < 5; p++) {
            expect((levels(tester)[p] - last[p]).abs(), lessThan(0.15));
          }
        }
      }
      await tester.pumpAndSettle();
      expect(levels(tester), only(0));
    });
  });

  group('ketuk dan geser', () {
    testWidgets('ketuk memilih tab, satu getaran tiap ketukan', (tester) async {
      final buzz = haptics(tester);
      await tester.pumpWidget(alone());
      for (final i in [3, 1, 4, 0]) {
        await tester.tap(tabAt(i));
        await tester.pumpAndSettle();
        expect(selected(tester), i);
      }
      expect(buzz.length, 4);
    });

    testWidgets('di antara dua pod, keduanya terisi sebagian', (tester) async {
      await tester.pumpWidget(alone());
      final a = tester.getCenter(tabAt(1)), b = tester.getCenter(tabAt(2));
      final finger = await tester.startGesture(tester.getCenter(tabAt(0)));
      await finger.moveTo(a);
      await finger.moveTo(Offset.lerp(a, b, 0.5)!);
      await tester.pumpAndSettle();
      expect(levels(tester)[1], moreOrLessEquals(0.5, epsilon: 0.01));
      expect(levels(tester)[2], moreOrLessEquals(0.5, epsilon: 0.01));
      expect(levels(tester)[0], 0);
      expect(state(tester).ticking, isFalse);
      await finger.moveTo(Offset.lerp(a, b, 0.75)!);
      await tester.pumpAndSettle();
      expect(levels(tester)[2], moreOrLessEquals(0.75, epsilon: 0.01));
      await finger.up();
      await tester.pumpAndSettle();
      expect(levels(tester), only(2));
    });

    for (final width in [360.0, 800.0]) {
      testWidgets('geser jari membawa cairan dari tab ke tab, $width dp', (
        tester,
      ) async {
        sized(tester, width);
        final buzz = haptics(tester);
        final seen = <int>[];
        await tester.pumpWidget(alone(onSelected: seen.add));
        final y = tester.getCenter(bar).dy;
        final finger = await tester.startGesture(tester.getCenter(tabAt(0)));
        final end = tester.getRect(tabAt(4)).right - 10;
        for (var x = tester.getCenter(tabAt(0)).dx; x < end; x += 6) {
          await finger.moveTo(Offset(x, y));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(seen, [1, 2, 3, 4]);
        expect(buzz.length, 4);
        // Balik lagi: tiap tab sekali, tanpa bolak-balik di batas.
        seen.clear();
        final start = tester.getRect(tabAt(0)).left + 10;
        for (var x = end; x > start; x -= 6) {
          await finger.moveTo(Offset(x, y));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(seen, [3, 2, 1, 0]);
        await finger.up();
        await tester.pumpAndSettle();
        expect(levels(tester), only(0));
        expect(tester.binding.transientCallbackCount, 0);
      });
    }

    testWidgets('geseran tegak dan gestur Kembali di tepi diabaikan', (
      tester,
    ) async {
      sized(tester, 360);
      tester.view.systemGestureInsets = const FakeViewPadding(
        left: 32,
        right: 32,
      );
      await tester.pumpWidget(alone());
      // Naik miring dari menu.
      await tester.dragFrom(tester.getCenter(tabAt(0)), const Offset(60, -200));
      await tester.pumpAndSettle();
      expect(selected(tester), 0);
      // Mulai di tepi layar.
      await tester.dragFrom(
        Offset(20, tester.getCenter(bar).dy),
        const Offset(250, 0),
      );
      await tester.pumpAndSettle();
      expect(selected(tester), 0);
      expect(levels(tester), only(0));
      // Sedikit goyang saat mengetuk tetap dihitung ketukan.
      final finger = await tester.startGesture(tester.getCenter(tabAt(2)));
      await finger.moveBy(const Offset(4, 6));
      await finger.up();
      await tester.pumpAndSettle();
      expect(selected(tester), 2);
    });
  });

  group('ukuran', () {
    for (final width in [320.0, 360.0, 411.0]) {
      for (final scale in [1.0, 2.0]) {
        for (final (lang, labels) in [('id', labelsId), ('en', labelsEn)]) {
          testWidgets('lima label utuh di $width dp, huruf $scale, $lang', (
            tester,
          ) async {
            sized(tester, width);
            await tester.pumpWidget(alone(scale: scale, labels: labels));
            expect(tester.getSize(bar).height, PodTabBar.height);
            expect(PodTabBar.height, lessThanOrEqualTo(80));
            for (var i = 0; i < 5; i++) {
              await tester.tap(tabAt(i));
              await tester.pumpAndSettle();
              for (var t = 0; t < 5; t++) {
                final slot = tester.getRect(tabAt(t));
                expect(slot.width, moreOrLessEquals(width / 5, epsilon: 0.01));
                expect(slot.height, PodTabBar.height);
                final text = find.text(labels[t]);
                final rect = tester.getRect(text);
                expect(rect.left, greaterThanOrEqualTo(slot.left));
                expect(rect.right, lessThanOrEqualTo(slot.right));
                expect(rect.bottom, lessThanOrEqualTo(slot.bottom));
                expect(
                  tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
                  isFalse,
                );
                // Huruf biasa tidak perlu diperkecil.
                if (scale == 1) {
                  expect(
                    rect.width,
                    moreOrLessEquals(tester.getSize(text).width, epsilon: 0.01),
                  );
                }
              }
              expect(tester.takeException(), isNull);
            }
          });
        }
      }
    }
  });

  group('tampilan dan aksesibilitas', () {
    testWidgets('role tab, terpilih, label, dan urutan', (tester) async {
      final handle = tester.ensureSemantics();
      final app = await show(tester);
      for (var i = 0; i < 5; i++) {
        final data = tester.getSemantics(tabAt(i)).getSemanticsData();
        expect(data.role, SemanticsRole.tab);
        expect(data.label, labelsId[i]);
        expect(data.flagsCollection.isSelected.toBoolOrNull(), i == 2);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        expect(
          tester.getSemantics(tabAt(i)).parent!.role,
          SemanticsRole.tabBar,
        );
        if (i > 0) {
          expect(
            tester.getRect(tabAt(i)).left,
            greaterThan(tester.getRect(tabAt(i - 1)).left),
          );
        }
      }
      app.language.setLanguage(AppLanguage.en);
      await settle(tester);
      for (var i = 0; i < 5; i++) {
        expect(tester.getSemantics(tabAt(i)).label, labelsEn[i]);
      }
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    for (final (name, theme) in [
      ('gelap', AppTheme.dark),
      ('terang', AppTheme.light),
    ]) {
      testWidgets('warna label, cairan, dan kontras tema $name', (
        tester,
      ) async {
        await tester.pumpWidget(alone(theme: theme));
        double ratio(Color x, Color y) {
          final a = x.computeLuminance() + 0.05;
          final b = y.computeLuminance() + 0.05;
          return a > b ? a / b : b / a;
        }

        final scheme = theme.colorScheme;
        final active = tester.widget<Text>(find.text('Statistik')).style!;
        final idle = tester.widget<Text>(find.text('Arsip')).style!;
        expect(active.color, scheme.primary);
        expect(active.fontWeight, FontWeight.w800);
        expect(ratio(active.color!, scheme.surface), greaterThanOrEqualTo(4.5));
        expect(ratio(idle.color!, scheme.surface), greaterThanOrEqualTo(4.5));
        expect(
          ratio(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
        );
      });

      testWidgets('ikon berganti warna tepat di permukaan, tema $name', (
        tester,
      ) async {
        // Font ikon tidak ada di tes; huruf biasa digambar kotak penuh.
        const boxes = [
          IconData(0x41),
          IconData(0x42),
          IconData(0x43),
          IconData(0x44),
          IconData(0x45),
        ];
        Finder box(int i) => find.byKey(ValueKey(boxes[i]));
        await tester.pumpWidget(alone(theme: theme, glyphs: boxes));
        final a = tester.getCenter(box(1)), b = tester.getCenter(box(2));
        final finger = await tester.startGesture(tester.getCenter(box(0)));
        await finger.moveTo(a);
        await finger.moveTo(Offset.lerp(a, b, 0.5)!);
        await tester.pumpAndSettle();

        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('foto')),
        );
        final image = (await tester.runAsync(() => boundary.toImage()))!;
        final bytes = (await tester.runAsync(() => image.toByteData()))!;
        int pixel(double x, double y) {
          final at = (y.round() * image.width + x.round()) * 4;
          return (bytes.getUint8(at) << 16) |
              (bytes.getUint8(at + 1) << 8) |
              bytes.getUint8(at + 2);
        }

        int rgb(Color c) => c.toARGB32() & 0xffffff;
        final top = tester.getRect(bar).top;
        final x = a.dx;
        expect(
          pixel(x, top + 27),
          rgb(theme.extension<AppTokens>()!.textSecondary),
        );
        expect(pixel(x, top + 42), rgb(theme.colorScheme.onPrimary));
        // Cairannya sendiri, di samping ikon.
        expect(pixel(x - 15, top + 44), rgb(theme.colorScheme.primary));
        image.dispose();
        await finger.up();
        await tester.pumpAndSettle();
      });

      testWidgets('navigation bar HP sewarna menu, tema $name', (tester) async {
        await show(
          tester,
          mode: theme.brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
        );
        final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
        );
        expect(
          region.value.systemNavigationBarColor,
          theme.colorScheme.surface,
        );
      });
    }

    testWidgets('animasi tetap jalan saat disableAnimations', (tester) async {
      await tester.pumpWidget(alone(disableAnimations: true));
      await tester.tap(tabAt(4));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final mid = levels(tester)[4];
      expect(mid, inExclusiveRange(0, 1));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpAndSettle();
      expect(levels(tester), only(4));
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('Kembali saat jari masih menggeser menang', (tester) async {
      await show(tester);
      final finger = await tester.startGesture(tester.getCenter(tabAt(2)));
      await finger.moveTo(tester.getCenter(tabAt(3)));
      await finger.moveTo(tester.getCenter(tabAt(4)));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await settle(tester);
      await finger.moveBy(const Offset(4, 0));
      await finger.up();
      await settle(tester);
      expect(selected(tester), 2);
      expect(levels(tester), only(2));
    });

    testWidgets('Kembali dari tab lain menuju Tracker', (tester) async {
      await show(tester);
      await go(tester, 4);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(selected(tester), 2);
    });
  });

  group('sembunyi saat digulir', () {
    testWidgets('turun sembunyi, naik kembali, ganti tab kembali', (
      tester,
    ) async {
      await show(tester);
      await go(tester, 1);
      await scroll(tester, -250);
      expect(hidden(tester), isTrue);
      await scroll(tester, 80);
      expect(hidden(tester), isFalse);
      await scroll(tester, -250);
      expect(hidden(tester), isTrue);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(hidden(tester), isFalse);
    });

    testWidgets('di ujung bawah dan atas kembali', (tester) async {
      await show(tester);
      await go(tester, 1);
      for (var i = 0; i < 6; i++) {
        await scroll(tester, -500);
      }
      expect(hidden(tester), isFalse);
      await scroll(tester, 100);
      await scroll(tester, -40);
      expect(hidden(tester), isTrue);
      for (var i = 0; i < 6; i++) {
        await scroll(tester, 500);
      }
      expect(hidden(tester), isFalse);
    });

    testWidgets('isi mendadak pendek: menu kembali', (tester) async {
      final app = await show(tester);
      await go(tester, 1);
      await scroll(tester, -250);
      expect(hidden(tester), isTrue);
      for (var i = 0; i < 14; i++) {
        await app.pods.deleteConfig('a$i');
      }
      await settle(tester);
      expect(hidden(tester), isFalse);
    });

    testWidgets('daftar pendek tidak menyembunyikan', (tester) async {
      await show(tester, items: []);
      await scroll(tester, -200);
      expect(hidden(tester), isFalse);
    });

    testWidgets('geser baris rasa dan geser arsip tidak berpengaruh', (
      tester,
    ) async {
      await show(tester);
      await tester.drag(find.text('Semua'), const Offset(-200, 0));
      await settle(tester);
      expect(hidden(tester), isFalse);
      await tester.drag(find.text('Aktif 0'), const Offset(-330, 0));
      await settle(tester);
      expect(hidden(tester), isFalse);
      // Snackbar arsip berada di atas menu.
      expect(
        tester.getRect(find.byType(SnackBar)).bottom,
        lessThanOrEqualTo(tester.getRect(bar).top),
      );
    });

    testWidgets('tarik untuk segarkan tidak membuat menu berkedip', (
      tester,
    ) async {
      await show(tester);
      final top = tester.getRect(bar).top;
      final finger = await tester.startGesture(const Offset(180, 330));
      for (var i = 0; i < 12; i++) {
        await finger.moveBy(const Offset(0, 25));
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getRect(bar).top, top);
      }
      await finger.up();
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getRect(bar).top, top);
      }
      await settle(tester);
    });

    testWidgets('tombol tambah selalu di atas menu dan ikut turun', (
      tester,
    ) async {
      await show(tester);
      final high = tester.getRect(fab);
      expect(tester.getRect(bar).top - high.bottom, greaterThanOrEqualTo(12));
      for (final dy in [-250.0, 120.0]) {
        await tester.dragFrom(const Offset(180, 450), Offset(0, dy));
        for (var f = 0; f < 25; f++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            tester.getRect(fab).bottom,
            lessThanOrEqualTo(tester.getRect(bar).top),
          );
        }
      }
      await settle(tester);
      await scroll(tester, -250);
      final low = tester.getRect(fab);
      expect(
        low.top,
        moreOrLessEquals(high.top + PodTabBar.height, epsilon: 0.5),
      );
      expect(low.bottom, lessThanOrEqualTo(780));
      // Tetap bisa diketuk di posisi bawah.
      await tester.tapAt(low.center);
      await settle(tester);
      expect(find.byType(AddConfigScreen), findsOneWidget);
    });
  });

  group('ruang di bawah', () {
    const pages = [
      StatsView,
      ArchiveView,
      TrackerView,
      InfoScreen,
      ProfileScreen,
    ];

    /// Gulir tab ke ujung, lalu pastikan semua teksnya di atas menu.
    Future<void> reachable(WidgetTester tester, int i) async {
      await go(tester, i);
      final page = find.byType(pages[i]);
      for (var pass = 0; pass < 3; pass++) {
        for (final s in tester.stateList<ScrollableState>(
          find.descendant(of: page, matching: find.byType(Scrollable)),
        )) {
          if (s.axisDirection == AxisDirection.down) {
            s.position.jumpTo(s.position.maxScrollExtent);
          }
        }
        await settle(tester);
      }
      final texts = find.descendant(of: page, matching: find.byType(RichText));
      var lowest = 0.0;
      for (var t = 0; t < texts.evaluate().length; t++) {
        final bottom = tester.getRect(texts.at(t)).bottom;
        if (bottom > lowest) lowest = bottom;
      }
      // Tombol "gulir ke ujung" tidak menyembunyikan menu.
      expect(hidden(tester), isFalse);
      expect(
        lowest,
        lessThanOrEqualTo(tester.getRect(bar).top),
        reason: 'tab $i',
      );
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('item terakhir tiap tab bisa di atas menu, huruf $scale', (
        tester,
      ) async {
        await show(tester, scale: scale);
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
        tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
        await settle(tester);
        // Menempel di tepi; safe area ada di dalam menu.
        expect(tester.getRect(bar).bottom, 780);
        expect(tester.getRect(bar).height, PodTabBar.height + 48);
        for (var i = 0; i < 5; i++) {
          await reachable(tester, i);
        }
      });
    }

    testWidgets('keadaan kosong dan gagal', (tester) async {
      await show(
        tester,
        items: [],
        syncFails: true,
        scale: 2,
        size: const Size(360, 560),
      );
      for (var i = 0; i < 4; i++) {
        await reachable(tester, i);
      }
    });

    testWidgets('muat pertama', (tester) async {
      await show(
        tester,
        items: [],
        sync: false,
        scale: 2,
        size: const Size(360, 560),
        intercept: (r) => Completer<http.Response?>().future,
      );
      await tester.pump(const Duration(seconds: 16));
      await settle(tester);
      for (var i = 0; i < 5; i++) {
        await reachable(tester, i);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('tombol tambah tidak meloncat saat papan ketik dan ganti tab', (
      tester,
    ) async {
      await show(tester);
      final rest = tester.getRect(fab);
      for (final inset in [300.0, 0.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        for (var f = 0; f < 30; f++) {
          await tester.pump(const Duration(milliseconds: 16));
          final rect = tester.getRect(fab);
          expect(rect.size, rest.size);
          expect(
            rect.bottom,
            lessThanOrEqualTo(inset == 0 ? rest.bottom : 464),
          );
        }
      }
      await go(tester, 4);
      expect(fab, findsNothing);
      await tester.tap(tabAt(2));
      for (var f = 0; f < 20; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect((tester.getCenter(fab) - rest.center).distance, lessThan(0.5));
      }
    });

    testWidgets('snackbar di tab lain tepat di atas menu', (tester) async {
      await show(tester);
      await go(tester, 1);
      ScaffoldMessenger.of(
        tester.element(find.byType(ArchiveView)),
      ).showSnackBar(const SnackBar(content: Text('x')));
      await settle(tester);
      final gap =
          tester.getRect(bar).top -
          tester
              .getRect(
                find
                    .descendant(
                      of: find.byType(SnackBar),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .bottom;
      expect(gap, inInclusiveRange(0, 16));
    });

    testWidgets('papan ketik tidak mengangkat menu', (tester) async {
      await show(tester);
      final rest = tester.getRect(bar);
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await settle(tester);
      expect(tester.getRect(bar), rest);
      // Isi berhenti di atas papan ketik, tombol tambah juga.
      expect(tester.getRect(find.byType(IndexedStack).first).bottom, 480);
      expect(tester.getRect(fab).bottom, lessThanOrEqualTo(480));
      tester.view.resetViewInsets();
      await settle(tester);
      await go(tester, 0);
      expect(
        FocusManager.instance.primaryFocus?.context?.widget,
        isNot(isA<EditableText>()),
      );
    });
  });
}
