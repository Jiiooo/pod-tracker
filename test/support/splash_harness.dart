import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pod_tracker/main.dart';
import 'package:pod_tracker/models/pod_config.dart';
import 'package:pod_tracker/providers/auth_provider.dart';
import 'package:pod_tracker/providers/catalog_provider.dart';
import 'package:pod_tracker/providers/pod_provider.dart';
import 'package:pod_tracker/providers/profile_provider.dart';
import 'package:pod_tracker/providers/theme_provider.dart';
import 'package:pod_tracker/splash/splash_overlay.dart';
import 'package:pod_tracker/splash/splash_painter.dart';
import 'package:pod_tracker/theme/app_theme.dart';

/// Layar masuk hanya membaca status memuat.
class IdleAuth extends ChangeNotifier implements AuthProvider {
  @override
  bool get isLoading => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Semua permintaan dijawab daftar kosong; tidak ada jaringan.
SupabaseClient fakeClient() => SupabaseClient(
      'http://localhost',
      'test-key',
      httpClient: MockClient((request) async => http.Response('[]', 200,
          headers: {'content-type': 'application/json'}, request: request)),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

final splashFinder = find.byKey(const Key('splash'));

SplashScene sceneOf(WidgetTester tester) =>
    (tester.widget<CustomPaint>(splashFinder).painter! as SplashPainter).scene;

/// Layar asli dengan data palsu di bawah splash, seperti di `main.dart`.
/// Frame pertama sudah tampil; waktu splash belum berjalan.
Future<void> pumpSplash(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(360, 820),
  ThemeData? theme,
  Key? boundary,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = fakeClient();
  final pods = await Hive.openBox<PodConfig>('podBox', bytes: Uint8List(0));
  final settings = await Hive.openBox(ThemeProvider.boxName, bytes: Uint8List(0));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => IdleAuth()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(
          create: (_) => PodProvider(
              box: pods, client: client, autoSync: false, currentUserId: () => null),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              ProfileProvider(client: client, settings: settings, currentUserId: () => null),
        ),
        ChangeNotifierProvider(create: (_) => CatalogProvider(client: client)),
      ],
      child: RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme ?? AppTheme.dark,
          builder: MyApp.frame,
          home: SplashOverlay(child: child),
        ),
      ),
    ),
  );
}

/// Majukan [ms] milidetik, frame demi frame seperti di HP.
Future<void> run(WidgetTester tester, int ms) async {
  for (var left = ms; left > 0; left -= 16) {
    await tester.pump(Duration(milliseconds: left < 16 ? left : 16));
  }
}
