import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:pod_tracker/models/pod_config.dart';
import 'package:pod_tracker/providers/language_provider.dart';
import 'package:pod_tracker/screens/add_config_screen.dart';
import 'package:pod_tracker/screens/home_screen.dart';
import 'package:pod_tracker/screens/login_screen.dart';
import 'package:pod_tracker/screens/mandatory_profile_screen.dart';
import 'package:pod_tracker/screens/profile_screen.dart';
import 'package:pod_tracker/screens/register_screen.dart';
import 'package:pod_tracker/screens/set_password_screen.dart';
import 'package:pod_tracker/utils/csv_codec.dart';
import 'package:pod_tracker/utils/display_names.dart';
import 'package:pod_tracker/widgets/floating_dock.dart';
import 'package:pod_tracker/utils/language.dart';
import 'package:pod_tracker/widgets/share_poster.dart';

import 'support/app_harness.dart';

void main() {
  late Directory tmp;

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('pod_lang_');
    Hive.init(tmp.path);
    Hive.registerAdapter(PodConfigAdapter());
    await loadAppFont();
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));
  tearDown(() async {
    appLanguage = AppLanguage.id;
    await Hive.close();
  });

  group('pilihan bahasa', () {
    test('bawaan Indonesia, disimpan, dan nilai tak dikenal kembali ke Indonesia',
        () async {
      final settings = await Hive.openBox('settings', bytes: Uint8List(0));
      LanguageProvider();
      expect(appLanguage, AppLanguage.id);
      LanguageProvider().setLanguage(AppLanguage.en);
      appLanguage = AppLanguage.id;
      LanguageProvider();
      expect(appLanguage, AppLanguage.en);
      await settings.put(LanguageProvider.key, 'jv');
      LanguageProvider();
      expect(appLanguage, AppLanguage.id);
    });

    testWidgets('tetap tersimpan setelah keluar akun', (tester) async {
      final app = await AppHarness.pump(tester, const HomeScreen());
      await app.profile.logout();
      expect(app.settings.get(LanguageProvider.key), 'en');
      appLanguage = AppLanguage.id;
      LanguageProvider();
      expect(appLanguage, AppLanguage.en);
    });

    testWidgets('di layar Masuk berlaku seketika, isian tetap', (tester) async {
      await AppHarness.pump(tester, const LoginScreen(), lang: AppLanguage.id);
      await tester.enterText(find.byType(TextField).first, 'sam@example.com');
      await tapOn(tester, find.widgetWithText(TextButton, 'English'));
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Masuk'), findsNothing);
      expect(find.text('sam@example.com'), findsOneWidget);
      await tapOn(tester, find.widgetWithText(TextButton, 'Indonesia'));
      expect(find.text('Masuk'), findsOneWidget);
      expect(find.text('sam@example.com'), findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('tombol bahasa terlihat tanpa gulir, 48 dp, huruf $scale',
          (tester) async {
        await AppHarness.pump(tester, const LoginScreen(), scale: scale);
        for (final name in ['Indonesia', 'English']) {
          final rect = tester.getRect(find.widgetWithText(TextButton, name));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.width, greaterThanOrEqualTo(48));
          // Di bawah status bar, di dalam layar.
          expect(rect.top, greaterThanOrEqualTo(24));
          expect(rect.right, lessThanOrEqualTo(360));
          expect(rect.bottom, lessThan(820 / 2));
        }
      });
    }

    testWidgets('di Profil berlaku seketika, posisi gulir dan rute tetap',
        (tester) async {
      await AppHarness.pump(tester, const HomeScreen(), lang: AppLanguage.id);
      await tester.tap(find.descendant(
          of: find.byType(FloatingDock),
          matching: find.byIcon(Icons.person_rounded)).first);
      await settle(tester);
      final list = find
          .descendant(
              of: find.byType(ProfileScreen),
              matching: find.byType(Scrollable))
          .first;
      // Tidak sampai ujung: di ujung, tinggi isi yang berbeda menjepit posisi.
      await tester.drag(list, const Offset(0, -100));
      await settle(tester);
      final offset = tester.state<ScrollableState>(list).position.pixels;
      expect(offset, greaterThan(0));

      await tester.tap(find.text('English'));
      await settle(tester);
      expect(find.text('Language (Bahasa)'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Guide'), findsOneWidget);
      expect(find.text('Panduan'), findsNothing);
      expect(tester.state<ScrollableState>(list).position.pixels, offset);

      await tester.tap(find.text('Indonesia'));
      await settle(tester);
      expect(find.text('Bahasa (Language)'), findsOneWidget);
      expect(find.text('Panduan'), findsOneWidget);
    });

    testWidgets('pesan sinkron ikut bahasa selagi tampil', (tester) async {
      final app = await AppHarness.pump(tester, const HomeScreen(),
          items: [samplePod('p', status: 'pending')], syncFails: true);
      final english = app.pods.syncError!;
      expect(find.text(english), findsOneWidget);
      app.language.setLanguage(AppLanguage.id);
      await settle(tester);
      expect(app.pods.syncError, isNot(english));
      expect(find.text(app.pods.syncError!), findsOneWidget);
      expect(find.text(english), findsNothing);
    });

    testWidgets('date picker mengikuti bahasa', (tester) async {
      await AppHarness.pump(tester, const AddConfigScreen(),
          lang: AppLanguage.id);
      await tapOn(tester, find.text('Tanggal mulai pakai'));
      expect(find.text('Batal'), findsOneWidget);
    });
  });

  // Sapuan overflow bahasa Indonesia untuk layar yang teksnya berubah.
  group('tata letak Indonesia', () {
    for (final scale in [1.0, 2.0]) {
      for (final (name, screen) in <(String, Widget)>[
        ('login', const LoginScreen()),
        ('register', const RegisterScreen()),
        ('set password', const SetPasswordScreen()),
        ('profil wajib', const MandatoryProfileScreen()),
        ('beranda', const HomeScreen()),
        ('form', const AddConfigScreen()),
        (
          'poster',
          Scaffold(
              body: SingleChildScrollView(
                  child: FittedBox(child: SharePoster(config: samplePod('a')))))
        ),
      ]) {
        testWidgets('$name huruf $scale', (tester) async {
          await AppHarness.pump(tester, screen,
              lang: AppLanguage.id, scale: scale, items: [samplePod('a')]);
          if (screen is! HomeScreen) return;
          for (final icon in [
            Icons.insights_rounded,
            Icons.archive_rounded,
            Icons.menu_book_rounded,
            Icons.person_rounded,
          ]) {
            await tester.tap(find.descendant(
                of: find.byType(FloatingDock), matching: find.byIcon(icon)).first);
            await settle(tester);
          }
          await tester.drag(
              find.byType(ProfileScreen), const Offset(0, -3000));
          await settle(tester);
        });
      }
    }
  });

  group('data', () {
    test('tampilan Inggris tidak mengubah nilai tersimpan', () {
      appLanguage = AppLanguage.en;
      expect([for (final a in airflowValues) airflowName(a)],
          ['Fully closed', 'Half open', 'Fully open']);
      expect(airflowName('Medium'), 'Medium');
      expect(deviceLabel('Lainnya'), 'Other');
      expect(deviceLabel('Caliburn'), 'Caliburn');
      expect(formatDate(DateTime(2026, 12, 27)), '27 Dec 2026');
      expect(monthLabel(DateTime(2026, 5)), "May '26");
      expect(guideText('baris baru dari server'), 'baris baru dari server');
      appLanguage = AppLanguage.id;
      expect(airflowName('Setengah'), 'Setengah');
      expect(formatDate(DateTime(2026, 12, 27)), '27/12/2026');
      expect(monthLabel(DateTime(2026, 5)), "Mei '26");
    });

    testWidgets('data Indonesia diedit dalam bahasa Inggris tetap sama',
        (tester) async {
      final seed = samplePod('a',
          device: 'Oxva Nexlim', airflow: 'Tertutup Rapat');
      final app = await AppHarness.pump(
          tester, AddConfigScreen(configToEdit: seed),
          items: [seed]);
      expect(find.text('Fully closed'), findsOneWidget);
      await tapOn(tester, find.widgetWithText(FilledButton, 'Save changes'));
      await settle(tester);
      final saved = app.box.get('a')!;
      expect(saved.airflowLevel, 'Tertutup Rapat');
      expect(saved.deviceName, 'Oxva Nexlim');
      expect(saved.flavorTags, ['Fruity', 'Mint']);
      expect(saved.notes, 'smooth and sweet');
    });

    test('CSV ekspor identik di kedua bahasa', () {
      final items = [
        samplePod('a'),
        samplePod('b', airflow: 'Terbuka Penuh', active: false),
      ];
      final indonesian = podsToCsv(items);
      appLanguage = AppLanguage.en;
      expect(podsToCsv(items), indonesian);
    });

    test('impor menerima judul dan nama airflow Inggris', () {
      final result = parsePodCsv(
        ' DEVICE ,Liquid,Resistance,Wattage,Air flow,Rating,Price,Pod Price,Date,Tags,Active,Notes\n'
        'Caliburn,Mango,0.8,18,fully CLOSED,4,100000,30000,2026-05-01,Fruity|Mint,no,ok\n'
        'Caliburn,Mango,0.8,18,Half open,,,,,,,\n'
        'Caliburn,Mango,0.8,18,Fully Open,,,,,,,\n'
        'Caliburn,Mango,0.8,18,Terbuka Penuh,,,,,,,\n',
        userId: 'u1',
        newId: (i) => '$i',
      );
      expect(result.skipped, isEmpty);
      expect([for (final c in result.configs) c.airflowLevel],
          ['Tertutup Rapat', 'Setengah', 'Terbuka Penuh', 'Terbuka Penuh']);
      final first = result.configs.first;
      expect(first.price, 100000);
      expect(first.podPrice, 30000);
      expect(first.optimalWattage, 18);
      expect(first.isStillActive, isFalse);
      expect(first.notes, 'ok');
      expect(first.flavorTags, ['Fruity', 'Mint']);
    });

  });
}
