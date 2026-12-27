import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:pod_tracker/main.dart';
import 'package:pod_tracker/models/pod_config.dart';
import 'package:pod_tracker/screens/home_screen.dart';
import 'package:pod_tracker/screens/login_screen.dart';
import 'package:pod_tracker/splash/splash_painter.dart';
import 'package:pod_tracker/splash/splash_physics.dart';
import 'package:pod_tracker/splash/splash_target.dart';
import 'package:pod_tracker/splash/vape_mark.dart';
import 'package:pod_tracker/theme/app_theme.dart';

import 'support/splash_harness.dart';

const _res = 'android/app/src/main/res';

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Kotak pembatas dari angka-angka pathData.
Rect _bounds(String data) {
  final points = RegExp(r'[MLQ ]?(-?[\d.]+),(-?[\d.]+)')
      .allMatches(data)
      .map((m) => Offset(double.parse(m[1]!), double.parse(m[2]!)))
      .toList();
  return points.skip(1).fold(Rect.fromPoints(points.first, points.first),
      (r, p) => r.expandToInclude(Rect.fromPoints(p, p)));
}

void main() {
  late Directory tmp;
  late int haptics;

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('pod_splash_');
    Hive.init(tmp.path);
    Hive.registerAdapter(PodConfigAdapter());
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  setUp(() {
    haptics = 0;
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics++;
        return null;
      },
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    await Hive.close();
  });

  /// Milidetik sampai splash hilang (paling lama [limit]).
  Future<int> untilGone(WidgetTester tester, {int limit = 8000}) async {
    var ms = 0;
    while (splashFinder.evaluate().isNotEmpty && ms < limit) {
      await tester.pump(const Duration(milliseconds: 16));
      ms += 16;
    }
    return ms;
  }

  const spinner = Scaffold(body: Center(child: CircularProgressIndicator()));
  const blank = Scaffold(body: SizedBox.expand());

  group('native', () {
    test('vektor splash sama dengan geometri dan warna VapeMark', () {
      final xml = File('$_res/drawable/splash_dim.xml').readAsStringSync();
      expect(xml, contains('android:width="288dp"'));
      expect(xml, contains('android:viewportWidth="288"'));
      expect(xml, contains('android:translateX="32"'));
      expect((288 - splashMarkSide) / 2, 32);
      expect(xml, contains('android:scaleX="${splashMarkSide / VapeMark.canvas}"'));
      final paths = [for (final m in RegExp(r'pathData="([^"]+)"').allMatches(xml)) m[1]!];
      expect(_bounds(paths[0]), VapeMark.capRect);
      expect(_bounds(paths[1]), VapeMark.bodyRect);
      expect(paths[0], startsWith('M${(VapeMark.capRect.left + VapeMark.capRadius.width).round()},'));
      expect(paths[1], startsWith('M${(VapeMark.bodyRect.left + VapeMark.bodyRadius.width).round()},'));
      expect(paths[2], 'M338.5,666L512.5,492L686.5,737');
      expect(xml, contains('android:strokeWidth="26"'));
      for (var i = 0; i < 3; i++) {
        final n = VapeMark.nodes[i];
        expect(paths[3 + i], startsWith('M${n.dx - VapeMark.nodeRadius},${n.dy.round()}A36.3,36.3'));
      }
      expect(xml, contains(_hex(VapeMark.dimCap)));
      expect(xml, contains(_hex(VapeMark.dimBody)));
      expect('"${_hex(VapeMark.dimCoil)}"'.allMatches(xml), hasLength(4));
    });

    test('pod muat dalam lingkaran 192 dp Android 12', () {
      // Titik terjauh: lengkung sudut bawah badan pada t = 0,5.
      final corner = Offset(VapeMark.bodyRect.right - VapeMark.bodyRadius.width / 4,
          VapeMark.bodyRect.bottom - VapeMark.bodyRadius.height / 4);
      const middle = Offset(512, 512);
      expect((corner - middle).distance * splashMarkSide / VapeMark.canvas, lessThan(96));
    });

    test('sebelum dan sesudah Android 12 memakai vektor dan warna yang sama', () {
      for (final folder in ['drawable', 'drawable-v21']) {
        final xml = File('$_res/$folder/launch_background.xml').readAsStringSync();
        expect(xml, contains('@drawable/splash_dim'));
        expect(xml, contains('android:width="288dp"'));
        expect(xml, contains('android:gravity="center"'));
      }
      for (final folder in ['values', 'values-night', 'values-v31', 'values-night-v31']) {
        final xml = File('$_res/$folder/styles.xml').readAsStringSync();
        expect('@drawable/launch_background'.allMatches(xml), hasLength(2), reason: folder);
        if (!folder.endsWith('v31')) continue;
        expect(xml, contains('windowSplashScreenBackground">@color/launch_background'));
        expect(xml, contains('windowSplashScreenAnimatedIcon">@drawable/splash_dim'));
      }
      expect(File('$_res/values/colors.xml').readAsStringSync(), contains(_hex(splashBackground)));
    });

    test('splash hanya satu, di rumah aplikasi', () {
      final main = File('lib/main.dart').readAsStringSync();
      expect(main, contains('home: const SplashOverlay(child: AuthWrapper())'));
      expect('SplashOverlay('.allMatches(main), hasLength(1));
    });
  });

  testWidgets('logo vektor sama dengan assets/logo_foreground.png pada 256 px', (tester) async {
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(
          File('assets/logo_foreground.png').readAsBytesSync());
      final png = (await codec.getNextFrame()).image;
      Future<Uint8List> render(void Function(Canvas) draw) async {
        final recorder = ui.PictureRecorder();
        draw(Canvas(recorder)..scale(256 / VapeMark.canvas));
        final image = await recorder.endRecording().toImage(256, 256);
        final data = await image.toByteData();
        return data!.buffer.asUint8List();
      }

      final a = await render(VapeMark.paintFull);
      final b = await render((c) => c.drawImage(
          png, Offset.zero, Paint()..filterQuality = FilterQuality.medium));
      var sum = 0, off = 0;
      for (var i = 0; i < a.length; i += 4) {
        var worst = 0;
        for (var k = 0; k < 4; k++) {
          final d = (a[i + k] - b[i + k]).abs();
          sum += d;
          worst = math.max(worst, d);
        }
        if (worst > 48) off++;
      }
      debugPrint('logo: rata-rata ${sum / a.length}, piksel meleset $off');
      expect(sum / a.length, lessThan(1.2));
      expect(off, lessThan(256 * 256 * 0.004));
    });
  });

  testWidgets('frame pertama: persis pod redup di latar', (tester) async {
    final boundary = GlobalKey();
    await pumpSplash(tester, blank, theme: AppTheme.light, boundary: boundary);
    await tester.runAsync(() async {
      final shown = await (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..drawColor(splashBackground, BlendMode.src);
      canvas
        ..translate((360 - splashMarkSide) / 2, (820 - splashMarkSide) / 2)
        ..scale(splashMarkSide / VapeMark.canvas);
      VapeMark.paintShape(canvas, VapeMark.bodyPath, VapeMark.dimBody);
      VapeMark.paintShape(canvas, VapeMark.capPath, VapeMark.dimCap);
      VapeMark.paintCoil(canvas, VapeMark.dimCoil);
      final expected = await recorder.endRecording().toImage(360, 820);
      final a = (await shown.toByteData())!.buffer.asUint8List();
      final b = (await expected.toByteData())!.buffer.asUint8List();
      expect(a, b);
    });
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tanpa sentuhan: hilang dalam 2,2 detik, tanpa getar, tanpa ticker tersisa',
      (tester) async {
    await pumpSplash(tester, blank);
    final ms = await untilGone(tester);
    expect(ms, inInclusiveRange(1850, 2200));
    expect(haptics, 0);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"hapus animasi" Android tidak mengubah apa pun', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpSplash(tester, blank);
    expect(MediaQuery.disableAnimationsOf(tester.element(find.byWidget(blank))), isFalse);
    expect(await untilGone(tester), inInclusiveRange(1850, 2200));
    await tester.pumpAndSettle();
  });

  testWidgets('jari menempel menahan; keluar 0,7 detik sesudah diangkat', (tester) async {
    await pumpSplash(tester, blank);
    await run(tester, 100);
    final finger = await tester.startGesture(const Offset(40, 100));
    await run(tester, 6000);
    final scene = sceneOf(tester);
    expect(scene.exiting, isFalse);
    expect(scene.physics.fingers.values.single.warmth, 1);
    expect(scene.physics.heat.reduce(math.max), greaterThan(0.5));
    await finger.up();
    await run(tester, 650);
    expect(scene.exiting, isFalse);
    expect(await untilGone(tester), lessThan(700));
    expect(haptics, 0);
    await tester.pumpAndSettle();
  });

  test('jari bergerak menyingkirkan uap di dekatnya dan meninggalkan pusaran', () {
    final still = SplashPhysics()..resize(const Size(360, 820));
    final moved = SplashPhysics()..resize(const Size(360, 820));
    final at = Offset(moved.x[0], moved.y[0]);
    moved
      ..down(1, at + const Offset(-70, 10))
      ..move(1, at + const Offset(-20, 10));
    still.step(0.016);
    moved.step(0.016);
    expect(moved.x[0] - still.x[0], greaterThan(10));
    expect(moved.eddies, hasLength(2));
    expect(moved.eddies[0].power, -moved.eddies[1].power);
    // Sapuan 50 dp mencatat titik pita tiap 10 dp, semuanya di lintasan jari.
    expect(moved.trailHead, 6);
    for (var i = 1; i < moved.trailHead; i++) {
      expect(moved.trailX[i] - moved.trailX[i - 1], closeTo(10, 0.01));
    }
    for (var i = 0; i < 30; i++) {
      moved.step(0.05);
    }
    expect(moved.eddies, isEmpty);
  });

  group('pita uap jari', () {
    late SplashScene scene;
    late SplashPainter painter;
    setUp(() {
      scene = SplashScene();
      painter = SplashPainter(scene, onError: () => fail('paint'));
    });
    tearDown(() {
      painter.dispose();
      scene.dispose();
    });

    /// Seret lewat [stops], satu kejadian tiap [every] dp dan 8 ms.
    void swipe(List<Offset> stops, {int id = 1, double every = 7}) {
      final p = scene.physics..down(id, stops.first);
      for (var s = 1; s < stops.length; s++) {
        final steps = ((stops[s] - stops[s - 1]).distance / every).ceil();
        for (var k = 1; k <= steps; k++) {
          p
            ..step(0.008)
            ..move(id, Offset.lerp(stops[s - 1], stops[s], k / steps)!);
        }
      }
      p.up(id);
    }

    void wait(double seconds) {
      for (var t = 0.0; t < seconds; t += 0.02) {
        scene.physics.step(0.02);
      }
    }

    /// Alpha baris tengah untai pertama.
    List<int> centres() {
      painter.buildRibbon(1);
      final colors = painter.ribbonColors;
      return [for (var v = 1; v < colors.length ~/ 2; v += 3) (colors[v] >> 24) & 0xFF];
    }

    /// Kedua ujung nol, naik dan turun bertahap.
    void expectSoft(List<int> alpha) {
      final peak = alpha.reduce(math.max);
      expect(peak, greaterThan(8));
      expect(alpha.first, 0);
      expect(alpha.last, 0);
      for (var i = 1; i < alpha.length; i++) {
        expect((alpha[i] - alpha[i - 1]).abs(), lessThan(peak * 0.6), reason: '$i: $alpha');
      }
      expect(alpha[1], lessThan(peak * 0.35), reason: '$alpha');
      expect(alpha[alpha.length - 2], lessThan(peak * 0.35), reason: '$alpha');
    }

    test('sapuan selesai: alpha nol di ujung dan naik bertahap', () {
      swipe(const [Offset(40, 600), Offset(300, 560)]);
      wait(0.2);
      expectSoft(centres());
    });

    test('tetap lembut saat titik lama tertimpa dan kedaluwarsa', () {
      swipe(const [Offset(20, 600), Offset(340, 600), Offset(20, 660), Offset(340, 660),
          Offset(20, 720)], every: 11);
      expect(scene.physics.trailHead, greaterThan(SplashPhysics.trailPoints));
      wait(0.1);
      expectSoft(centres());
      final before = centres().length;
      wait(0.6);
      expect(centres().length, lessThan(before));
      expectSoft(centres());
    });

    test('bolak-balik: titik balik ikut meruncing, bukan terlipat', () {
      swipe(const [Offset(40, 600), Offset(300, 600), Offset(40, 610)]);
      wait(0.1);
      final alpha = centres();
      expectSoft(alpha);
      final turn = alpha.sublist(alpha.length ~/ 2 - 3, alpha.length ~/ 2 + 3);
      expect(turn.reduce(math.min), 0, reason: '$alpha');
    });

    test('jari lambat dan sapuan pendek juga meruncing', () {
      swipe(const [Offset(60, 600), Offset(200, 600)], every: 2);
      wait(0.1);
      expectSoft(centres());
      wait(1.1);
      swipe(const [Offset(60, 600), Offset(100, 600)]);
      wait(0.1);
      final alpha = centres();
      expect((alpha.first, alpha.last), (0, 0));
      expect(alpha.reduce(math.max), greaterThan(2));
    });

    test('dua jari bersamaan: tiap sapuan tetap satu pita', () {
      final p = scene.physics
        ..down(1, const Offset(40, 560))
        ..down(2, const Offset(40, 660));
      for (var k = 1; k <= 20; k++) {
        p
          ..step(0.008)
          ..move(1, Offset(40 + 10.0 * k, 560))
          ..move(2, Offset(40 + 10.0 * k, 660));
      }
      wait(0.2);
      painter.buildRibbon(1);
      // 2 untai x 2 sapuan x 21 titik x 3 baris.
      expect(painter.ribbonColors.length, 252);
    });
  });

  testWidgets('ketukan: satu cincin dan satu getar; pod: kumparan menyala dan satu getar',
      (tester) async {
    await pumpSplash(tester, blank);
    await run(tester, 900);
    final scene = sceneOf(tester);
    await tester.tapAt(const Offset(60, 650));
    await tester.pump(const Duration(milliseconds: 16));
    expect(scene.physics.rings, hasLength(1));
    expect(haptics, 1);
    await tester.tapAt(const Offset(180, 430));
    await tester.pump(const Duration(milliseconds: 16));
    expect(scene.physics.rings, hasLength(1));
    expect(scene.flaredAt, greaterThan(0.8));
    expect(haptics, 2);
    await untilGone(tester);
    await tester.pumpAndSettle();
  });

  testWidgets('multi-sentuh liar: semua pool tetap terbatas', (tester) async {
    await pumpSplash(tester, blank);
    await run(tester, 100);
    final random = math.Random(3);
    Offset spot() => Offset(random.nextDouble() * 360, random.nextDouble() * 820);
    final fingers = [for (var i = 1; i <= 5; i++) await tester.startGesture(spot(), pointer: i)];
    for (var frame = 0; frame < 300; frame++) {
      for (final f in fingers) {
        await f.moveTo(spot());
      }
      await tester.tapAt(spot(), pointer: 100 + frame);
      await tester.pump(const Duration(milliseconds: 16));
    }
    final physics = sceneOf(tester).physics;
    expect(physics.eddies.length, lessThanOrEqualTo(SplashPhysics.maxEddies));
    expect(physics.rings.length, lessThanOrEqualTo(SplashPhysics.maxRings));
    expect(physics.x.every((v) => v.isFinite), isTrue);
    expect(physics.y.every((v) => v.isFinite), isTrue);
    expect(tester.takeException(), isNull);
    for (final f in fingers) {
      await f.up();
    }
    await untilGone(tester);
    await tester.pumpAndSettle();
  });

  for (final (mode, theme) in [('gelap', AppTheme.dark), ('terang', AppTheme.light)]) {
    for (final (name, screen) in [('masuk', const LoginScreen()), ('beranda', const HomeScreen())]) {
      testWidgets('logo mendarat tepat di logo layar $name, tema $mode', (tester) async {
        await pumpSplash(tester, screen, theme: theme);
        await run(tester, 100);
        final scene = sceneOf(tester);
        final logo = find.descendant(of: find.byType(SplashTarget), matching: find.byType(Image));
        double opacity() => tester
            .widget<Opacity>(find.ancestor(of: logo, matching: find.byType(Opacity)).first)
            .opacity;
        expect(opacity(), 0);
        while (!scene.done) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(splashFinder, findsOneWidget);
        expect(scene.mark, rectMoreOrLessEquals(tester.getRect(logo), epsilon: 0.01));
        await tester.pump(const Duration(milliseconds: 16));
        expect(splashFinder, findsNothing);
        expect(opacity(), 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('tanpa logo tujuan: larut jadi uap tanpa galat', (tester) async {
    await pumpSplash(tester, spinner);
    await run(tester, 1700);
    final scene = sceneOf(tester);
    expect(scene.exiting, isTrue);
    expect(scene.target, isNull);
    expect(scene.mark!.top, lessThan(scene.markRect.top));
    await untilGone(tester);
    expect(splashFinder, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('logo yang baru muncul di tengah keluar tidak menarik tanda kembali', (tester) async {
    final ready = ValueNotifier(false);
    addTearDown(ready.dispose);
    await pumpSplash(
      tester,
      ValueListenableBuilder(
        valueListenable: ready,
        builder: (_, value, _) => value ? const LoginScreen() : spinner,
      ),
    );
    await run(tester, 1700);
    final scene = sceneOf(tester);
    ready.value = true;
    await run(tester, 100);
    expect(scene.target, isNull);
    await untilGone(tester);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('galat saat menggambar: splash dibuang, aplikasi tetap tampil', (tester) async {
    await pumpSplash(tester, blank);
    await run(tester, 100);
    // Bentuk uap di luar daftar membuat painter melempar.
    sceneOf(tester).physics.variant[0] = 200;
    await run(tester, 100);
    expect(splashFinder, findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('HP sangat lambat: tanpa sentuhan keluar sesudah 3,5 detik nyata', (tester) async {
    await pumpSplash(tester, blank);
    await tester.pump();
    await tester.pump();
    final scene = sceneOf(tester);
    for (var ms = 0; ms <= 3600; ms += 400) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    // Langkah dibatasi 40 ms, jadi jam splash masih jauh di bawah 1,4 detik.
    expect(scene.clock, lessThan(0.5));
    expect(scene.exiting, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('ikon navigation bar mengikuti tema', (tester) async {
    for (final (theme, icons) in [
      (AppTheme.light, Brightness.dark),
      (AppTheme.dark, Brightness.light),
    ]) {
      await tester.pumpWidget(MaterialApp(theme: theme, builder: MyApp.frame, home: blank));
      await tester.pumpAndSettle();
      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first);
      expect(region.value.systemNavigationBarIconBrightness, icons);
    }
  });

  testWidgets('splash tidak dibacakan', (tester) async {
    await pumpSplash(tester, blank);
    expect(find.ancestor(of: splashFinder, matching: find.byType(ExcludeSemantics)), findsWidgets);
    await tester.pumpAndSettle();
  });
}
