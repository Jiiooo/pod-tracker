import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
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
import 'package:pod_tracker/utils/language.dart';
import 'package:pod_tracker/widgets/floating_dock.dart';

import 'support/app_harness.dart';

/// Dok navigasi melayang: ketuk, geser, ukuran, sembunyi, dan ruang di bawah.

const labelsId = ['Statistik', 'Arsip', 'Tracker', 'Panduan', 'Profil'];
const labelsEn = ['Stats', 'Archive', 'Tracker', 'Guide', 'Profile'];

final dock = find.byType(FloatingDock);
final fab = find.byType(FloatingActionButton);
Finder tabAt(int i) => find.byKey(ValueKey('dock-tab-$i'));

/// Batas pil cairan, dalam koordinat layar.
Rect pill(WidgetTester tester) {
  final clip = find.descendant(of: dock, matching: find.byType(ClipPath));
  final box = tester.renderObject<RenderBox>(clip);
  final path = tester.widget<ClipPath>(clip).clipper!.getClip(box.size);
  return path.getBounds().shift(box.localToGlobal(Offset.zero));
}

int selected(WidgetTester tester) =>
    tester.widget<FloatingDock>(dock).selectedIndex;

List<PodConfig> many() => [
  for (var i = 0; i < 4; i++) samplePod('p$i', liquid: 'Aktif $i'),
  for (var i = 0; i < 14; i++)
    samplePod('a$i', liquid: 'Lama $i', active: false),
];

/// Dok sendirian, tanpa layar aplikasi.
Widget alone({
  ThemeData? theme,
  double scale = 1,
  bool disableAnimations = false,
  List<String> labels = labelsId,
  ValueChanged<int>? onSelected,
}) {
  var sel = 0;
  return MaterialApp(
    theme: theme ?? AppTheme.dark,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: disableAnimations,
      ),
      child: child!,
    ),
    home: StatefulBuilder(
      builder: (context, set) => Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: FloatingDock.sideMargin(
                MediaQuery.sizeOf(context).width,
              ),
            ),
            child: FloatingDock(
              selectedIndex: sel,
              onSelected: (i) {
                onSelected?.call(i);
                set(() => sel = i);
              },
              items: [
                for (final l in labels) DockItem(icon: Icons.circle, label: l),
              ],
            ),
          ),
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
    tmp = Directory.systemTemp.createTempSync('pod_dock_');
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
      tester.getRect(dock).top >= tester.view.physicalSize.height;

  group('ketuk dan geser', () {
    testWidgets('ketuk memilih tab, satu getaran tiap pindah', (tester) async {
      final buzz = haptics(tester);
      await tester.pumpWidget(alone());
      for (final i in [3, 1, 4, 0]) {
        await tester.tap(tabAt(i));
        await tester.pumpAndSettle();
        expect(selected(tester), i);
      }
      expect(buzz.length, 4);
      await tester.tap(tabAt(0));
      await tester.pumpAndSettle();
      expect(buzz.length, 4);
    });

    for (final width in [360.0, 800.0]) {
      testWidgets('geser jari membawa pil dari tab ke tab, $width dp', (
        tester,
      ) async {
        sized(tester, width);
        final buzz = haptics(tester);
        final seen = <int>[];
        await tester.pumpWidget(alone(onSelected: seen.add));
        final finger = await tester.startGesture(tester.getCenter(tabAt(0)));
        final end = tester.getRect(dock).right - 20;
        for (var x = tester.getCenter(tabAt(0)).dx; x < end; x += 6) {
          await finger.moveTo(Offset(x, tester.getCenter(dock).dy));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(seen, [1, 2, 3, 4]);
        expect(buzz.length, 4);
        // Balik lagi: tiap tab sekali, tanpa bolak-balik di batas.
        seen.clear();
        for (var x = end; x > 30; x -= 6) {
          await finger.moveTo(Offset(x, tester.getCenter(dock).dy));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(seen, [3, 2, 1, 0]);
        await finger.up();
        await tester.pumpAndSettle();
        expect(
          pill(tester).center.dx,
          moreOrLessEquals(tester.getCenter(tabAt(0)).dx, epsilon: 1),
        );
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
      // Naik miring dari dok.
      await tester.dragFrom(tester.getCenter(tabAt(0)), const Offset(60, -200));
      await tester.pumpAndSettle();
      expect(selected(tester), 0);
      // Mulai di tepi layar.
      await tester.dragFrom(
        Offset(20, tester.getCenter(dock).dy),
        const Offset(250, 0),
      );
      await tester.pumpAndSettle();
      expect(selected(tester), 0);
      // Sedikit goyang saat mengetuk tetap dihitung ketukan.
      final finger = await tester.startGesture(tester.getCenter(tabAt(2)));
      await finger.moveBy(const Offset(4, 6));
      await finger.up();
      await tester.pumpAndSettle();
      expect(selected(tester), 2);
    });

    testWidgets('ketukan beruntun lanjut dari posisi sekarang', (tester) async {
      await tester.pumpWidget(alone());
      await tester.tap(tabAt(4));
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (final next in [1, 3, 0]) {
        final before = pill(tester);
        final widths = [for (var i = 0; i < 5; i++) tester.getSize(tabAt(i))];
        await tester.tap(tabAt(next));
        await tester.pump();
        expect(pill(tester).left, moreOrLessEquals(before.left, epsilon: 1));
        expect(pill(tester).right, moreOrLessEquals(before.right, epsilon: 1));
        for (var i = 0; i < 5; i++) {
          expect(
            tester.getSize(tabAt(i)).width,
            moreOrLessEquals(widths[i].width, epsilon: 0.5),
          );
        }
        await tester.pump(const Duration(milliseconds: 48));
      }
      await tester.pumpAndSettle();
    });
  });

  group('ukuran', () {
    for (final width in [320.0, 360.0, 411.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('pas di $width dp, huruf $scale, di tiap frame', (
          tester,
        ) async {
          sized(tester, width);
          await tester.pumpWidget(alone(scale: scale));
          final box = tester.getRect(dock);
          for (final i in [4, 0, 3, 1, 2]) {
            await tester.tap(tabAt(i));
            for (var f = 0; f < 32; f++) {
              await tester.pump(const Duration(milliseconds: 16));
              var total = 0.0;
              for (var t = 0; t < 5; t++) {
                final size = tester.getSize(tabAt(t));
                expect(size.width, greaterThanOrEqualTo(48));
                expect(size.height, greaterThanOrEqualTo(48));
                total += size.width;
              }
              expect(total, lessThanOrEqualTo(box.width));
              final p = pill(tester);
              expect(p.left, greaterThanOrEqualTo(box.left));
              expect(p.right, lessThanOrEqualTo(box.right));
              expect(tester.takeException(), isNull);
            }
            // Label aktif utuh di dalam pil.
            final label = tester.getRect(find.text(labelsId[i]));
            expect(label.left, greaterThan(pill(tester).left));
            expect(label.right, lessThan(pill(tester).right));
          }
        });
      }
    }

    for (final (lang, labels) in [
      (AppLanguage.id, labelsId),
      (AppLanguage.en, labelsEn),
    ]) {
      testWidgets('label aktif tidak diperkecil di 360 dp, ${lang.name}', (
        tester,
      ) async {
        sized(tester, 360);
        await tester.pumpWidget(alone(labels: labels));
        for (var i = 0; i < 5; i++) {
          await tester.tap(tabAt(i));
          await tester.pumpAndSettle();
          final label = find.text(labels[i]);
          expect(
            tester.getRect(label).width,
            moreOrLessEquals(tester.getSize(label).width, epsilon: 0.01),
          );
          expect(
            tester.getCenter(label).dy,
            moreOrLessEquals(pill(tester).center.dy, epsilon: 1),
          );
        }
      });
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
      testWidgets('warna pil dan kontras tema $name', (tester) async {
        await tester.pumpWidget(alone(theme: theme));
        final liquid = tester.widget<ColoredBox>(
          find.descendant(
            of: find.descendant(of: dock, matching: find.byType(ClipPath)),
            matching: find.byType(ColoredBox),
          ),
        );
        final ink = tester.widget<Text>(find.text('Statistik')).style!.color!;
        expect(liquid.color, theme.colorScheme.primary);
        final a = liquid.color.computeLuminance() + 0.05;
        final b = ink.computeLuminance() + 0.05;
        expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
      });

      testWidgets('navigation bar HP sewarna halaman, tema $name', (
        tester,
      ) async {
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
          theme.scaffoldBackgroundColor,
        );
      });
    }

    testWidgets('animasi tetap jalan saat disableAnimations', (tester) async {
      await tester.pumpWidget(alone(disableAnimations: true));
      await tester.tap(tabAt(4));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final mid = pill(tester);
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpAndSettle();
      expect(
        mid.center.dx,
        isNot(moreOrLessEquals(pill(tester).center.dx, epsilon: 4)),
      );
      expect(tester.binding.transientCallbackCount, 0);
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

    testWidgets('isi mendadak pendek: dok kembali', (tester) async {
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
      // Snackbar arsip berada di atas dok.
      expect(
        tester.getRect(find.byType(SnackBar)).bottom,
        lessThanOrEqualTo(tester.getRect(dock).top),
      );
    });

    testWidgets('tarik untuk segarkan tidak membuat dok berkedip', (
      tester,
    ) async {
      await show(tester);
      final top = tester.getRect(dock).top;
      final finger = await tester.startGesture(const Offset(180, 330));
      for (var i = 0; i < 12; i++) {
        await finger.moveBy(const Offset(0, 25));
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getRect(dock).top, top);
      }
      await finger.up();
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getRect(dock).top, top);
      }
      await settle(tester);
    });

    testWidgets('tombol tambah selalu di atas dok dan ikut turun', (
      tester,
    ) async {
      await show(tester);
      final high = tester.getRect(fab);
      expect(tester.getRect(dock).top - high.bottom, greaterThanOrEqualTo(12));
      for (final dy in [-250.0, 120.0]) {
        await tester.dragFrom(const Offset(180, 450), Offset(0, dy));
        for (var f = 0; f < 25; f++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            tester.getRect(fab).bottom,
            lessThanOrEqualTo(tester.getRect(dock).top),
          );
        }
      }
      await settle(tester);
      await scroll(tester, -250);
      final low = tester.getRect(fab);
      expect(low.top, moreOrLessEquals(high.top + 76, epsilon: 0.5));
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

    /// Gulir tab ke ujung, lalu pastikan semua teksnya di atas dok.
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
      // Tombol "gulir ke ujung" tidak menyembunyikan dok.
      expect(hidden(tester), isFalse);
      expect(
        lowest,
        lessThanOrEqualTo(tester.getRect(dock).top),
        reason: 'tab $i',
      );
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('item terakhir tiap tab bisa di atas dok, huruf $scale', (
        tester,
      ) async {
        await show(tester, scale: scale);
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
        tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
        await settle(tester);
        expect(tester.getRect(dock).bottom, 780 - 48 - 12);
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

    testWidgets('snackbar di tab lain tepat di atas dok', (tester) async {
      await show(tester);
      await go(tester, 1);
      ScaffoldMessenger.of(
        tester.element(find.byType(ArchiveView)),
      ).showSnackBar(const SnackBar(content: Text('x')));
      await settle(tester);
      final gap =
          tester.getRect(dock).top -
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

    testWidgets('papan ketik tidak mengangkat dok', (tester) async {
      await show(tester);
      final rest = tester.getRect(dock);
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await settle(tester);
      expect(tester.getRect(dock), rest);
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
