import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:pod_tracker/providers/language_provider.dart';
import 'package:pod_tracker/providers/pod_provider.dart';
import 'package:pod_tracker/providers/profile_provider.dart';
import 'package:pod_tracker/providers/theme_provider.dart';
import 'package:pod_tracker/utils/language.dart';

class IdleAuth extends ChangeNotifier implements AuthProvider {
  @override
  bool get isLoading => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePicker extends FilePicker {
  FakePicker(this.csv);
  final String csv;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(csv));
    return FilePickerResult(
        [PlatformFile(name: 'a.csv', size: bytes.length, bytes: bytes)]);
  }
}

/// Baris katalog yang sama dengan isi server.
const catalogRows = [
  {
    'title': 'Freebase',
    'nicotine': '3mg - 6mg',
    'subtitle': 'Karakter: Asap tebal, butuh watt besar',
    'icon_name': 'water_drop_outlined',
    'setups': [
      {
        'deviceName': 'Oxva Nexlim',
        'specs': [
          'Resistance: 0.6 Ohm (Terendah untuk Nexlim)',
          'Wattage: 22W - 25W (Maksimal)',
          'Airflow: Terbuka Penuh (Los)',
          'Airflow: Terbuka Penuh',
          'Alternatif: 0.6 Ohm (22W-25W, Airflow Setengah)',
          'Airflow: Setengah tertutup',
        ],
      },
    ],
  },
  {
    'title': 'Saltnic',
    'nicotine': '15mg - 30mg',
    'subtitle': 'Karakter: Rasa manis pas, throat hit menengah',
    'icon_name': 'water_drop_rounded',
    'setups': [
      {
        'deviceName': 'Oxva Xlim Ultra 3',
        'specs': [
          'Resistance: 0.8 Ohm (Jika cartridge tersedia)',
          'Airflow: Ditutup hampir rapat (Tight MTL)',
          'Catatan: Kurang maksimal jika dipaksa pakai 0.6 Ohm',
        ],
      },
    ],
  },
  {
    'title': 'Saltnic HN',
    'nicotine': '30mg+',
    'subtitle': 'Karakter: Asap sedikit, nikotin tinggi (MTL)',
    'icon_name': 'opacity_rounded',
    'setups': [
      {
        'deviceName': 'Thelema Nano Lost Vape',
        'specs': [
          'Airflow: Hampir tertutup rapat (Tight MTL)',
          'Catatan: Jangan gunakan 0.4 Ohm atau 0.6 Ohm untuk Saltnic tinggi!',
          'Airflow: Hampir tertutup rapat',
        ],
      },
    ],
  },
];

PodConfig samplePod(String id,
        {String liquid = 'Mango Ice',
        String device = 'Lainnya',
        String airflow = 'Setengah',
        bool active = true,
        String status = 'synced',
        int month = 12}) =>
    PodConfig(
      id: id,
      userId: 'u1',
      deviceName: device,
      resistance: 0.8,
      liquidName: liquid,
      optimalWattage: 18,
      airflowLevel: airflow,
      flavorRating: 4.5,
      dateStarted: DateTime(2026, month, 12),
      isStillActive: active,
      price: 120000,
      podPrice: 35000,
      notes: 'smooth and sweet',
      flavorTags: ['Fruity', 'Mint'],
      syncStatus: status,
    );

class AppHarness {
  AppHarness._(this.box, this.settings, this.pods, this.profile, this.language);

  final Box<PodConfig> box;
  final Box settings;
  final PodProvider pods;
  final ProfileProvider profile;
  final LanguageProvider language;

  static Future<AppHarness> pump(
    WidgetTester tester,
    Widget home, {
    AppLanguage lang = AppLanguage.en,
    List<PodConfig> items = const [],
    Size size = const Size(360, 820),
    double scale = 1,
    ThemeMode mode = ThemeMode.dark,
    bool syncFails = false,
    String nickname = 'Sam',
    String bio = 'Sweet vapes only',
    Key? boundary,
    /// Menyela permintaan: kembalikan null untuk jawaban biasa.
    Future<http.Response?> Function(http.Request request)? intercept,
    bool sync = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    final client = SupabaseClient(
      'http://localhost',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        http.Response json(Object body, [int status = 200]) => http.Response(
            jsonEncode(body), status,
            headers: {'content-type': 'application/json'}, request: request);
        final path = request.url.path;
        final taken = await intercept?.call(request);
        if (taken != null) return taken;
        if (path.endsWith('vape_catalogs')) return json(catalogRows);
        if (path.endsWith('profiles')) {
          return json([
            {'nickname': nickname, 'bio': bio, 'avatar_url': null}
          ]);
        }
        if (syncFails) return json({'message': 'x'}, 500);
        if (request.method != 'GET') return json([], 201);
        return json([
          for (final c in items)
            if (c.syncStatus == 'synced') podConfigToRow(c)
        ]);
      }),
    );
    final box = await Hive.openBox<PodConfig>('podBox', bytes: Uint8List(0));
    final settings =
        await Hive.openBox(ThemeProvider.boxName, bytes: Uint8List(0));
    await box.clear();
    for (final c in items) {
      await box.put(c.id, c);
    }
    await settings.put('themeMode', mode.name);
    await settings.put(LanguageProvider.key, lang.name);
    final language = LanguageProvider();
    final pods = PodProvider(
        box: box, client: client, autoSync: false, currentUserId: () => 'u1');
    final profile = ProfileProvider(
        client: client, settings: settings, currentUserId: () => 'u1');
    final harness = AppHarness._(box, settings, pods, profile, language);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<LanguageProvider>.value(value: language),
        ChangeNotifierProvider<AuthProvider>(create: (_) => IdleAuth()),
        ChangeNotifierProvider<PodProvider>.value(value: pods),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider(create: (_) => CatalogProvider(client: client)),
      ],
      child: RepaintBoundary(key: boundary, child: MyApp.withHome(home: home)),
    ));
    if (sync) await pods.syncData();
    await settle(tester);
    return harness;
  }
}

/// Tanpa pumpAndSettle: indikator memuat berputar terus.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await settle(tester);
  await tester.tap(finder.first);
  await settle(tester);
}

Future<void> loadAppFont() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await (FontLoader('PlusJakartaSans')
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf')))
      .load();
}
