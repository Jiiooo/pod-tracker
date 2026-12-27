import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;

import 'package:pod_tracker/models/pod_config.dart';
import 'package:pod_tracker/screens/add_config_screen.dart';
import 'package:pod_tracker/screens/home_screen.dart';
import 'package:pod_tracker/screens/login_screen.dart';
import 'package:pod_tracker/screens/mandatory_profile_screen.dart';
import 'package:pod_tracker/screens/profile_screen.dart';
import 'package:pod_tracker/screens/register_screen.dart';
import 'package:pod_tracker/screens/set_password_screen.dart';
import 'package:pod_tracker/screens/widgets/image_picker_card.dart';
import 'package:pod_tracker/widgets/floating_dock.dart';
import 'package:pod_tracker/utils/language.dart';
import 'package:pod_tracker/widgets/share_poster.dart';

import 'support/app_harness.dart';
import 'support/indonesian_words.dart';

/// Semua layar dalam bahasa Inggris: tidak ada kata Indonesia yang terlihat
/// atau dibacakan, dan tidak ada overflow di 360 dp. Data karangan.

const _variants = [
  ('360x820 huruf 1.0', Size(360, 820), 1.0),
  ('360x820 huruf 2.0', Size(360, 820), 2.0),
  ('360x4000 huruf 1.0', Size(360, 4000), 1.0),
];

List<PodConfig> _items() => [
      samplePod('a'),
      samplePod('b',
          liquid: 'Vanilla Custard',
          device: 'Oxva Nexlim',
          airflow: 'Terbuka Penuh',
          month: 5),
      samplePod('c', liquid: 'Old Mint', airflow: 'Tertutup Rapat', active: false),
    ];

void main() {
  late Directory tmp;
  final found = <String>{};

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('pod_en_');
    Hive.init(tmp.path);
    Hive.registerAdapter(PodConfigAdapter());
    await loadAppFont();
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));
  tearDown(() async {
    appLanguage = AppLanguage.id;
    await Hive.close();
  });

  /// Kumpulkan semua teks, label, dan tooltip yang sedang ada.
  void scan(WidgetTester tester, String where) {
    final texts = <String?>[
      for (final w in tester.allWidgets) ...[
        if (w is RichText) w.text.toPlainText(),
        if (w is Tooltip) w.message,
        if (w is Semantics) ...[
          w.properties.label,
          w.properties.value,
          w.properties.hint
        ],
      ],
    ];
    void walk(SemanticsNode node) {
      final data = node.getSemanticsData();
      texts.addAll([data.label, data.value, data.hint, data.tooltip]);
      node.visitChildren((child) {
        walk(child);
        return true;
      });
    }

    walk(tester.binding.renderViews.first.owner!.semanticsOwner!
        .rootSemanticsNode!);
    for (final text in texts) {
      if (text != null && indonesianWords.hasMatch(text)) {
        found.add('$where: $text');
      }
    }
  }

  for (final (variant, size, scale) in _variants) {
    group(variant, () {
      void screen(String name, Future<void> Function(WidgetTester) body) {
        testWidgets(name, (tester) async {
          final handle = tester.ensureSemantics();
          found.clear();
          await body(tester);
          scan(tester, name);
          expect(found, isEmpty, reason: found.join('\n'));
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 10));
          handle.dispose();
        });
      }

      Future<AppHarness> show(WidgetTester tester, Widget home,
              {List<PodConfig>? items,
              bool syncFails = false,
              String nickname = 'Sam'}) =>
          AppHarness.pump(tester, home,
              size: size,
              scale: scale,
              items: items ?? _items(),
              syncFails: syncFails,
              nickname: nickname);

      Future<void> tab(WidgetTester tester, IconData icon) async {
        await tester.tap(find.descendant(
            of: find.byType(FloatingDock), matching: find.byIcon(icon)).first);
        await settle(tester);
      }

      /// Daftar profil dibangun malas: gulir sampai tombolnya ada.
      Future<void> reveal(WidgetTester tester, String text) async {
        await tester.scrollUntilVisible(find.text(text), 150,
            scrollable: find
                .descendant(
                    of: find.byType(ProfileScreen),
                    matching: find.byType(Scrollable))
                .first);
        await settle(tester);
      }

      screen('login', (tester) async {
        await show(tester, const LoginScreen());
        scan(tester, 'login');
        await tapOn(tester, find.widgetWithText(FilledButton, 'Sign in'));
      });

      screen('register', (tester) async {
        await show(tester, const RegisterScreen());
      });

      screen('set password', (tester) async {
        await show(tester, const SetPasswordScreen());
        scan(tester, 'form');
        await tapOn(tester, find.widgetWithText(FilledButton, 'Save and sign in'));
      });

      screen('mandatory profile', (tester) async {
        await show(tester, const MandatoryProfileScreen(), nickname: '');
        scan(tester, 'form');
        await tapOn(tester, find.widgetWithText(FilledButton, 'Save and start'));
      });

      screen('tracker, sync banner, sort, snackbar', (tester) async {
        await show(tester, const HomeScreen(), items: [
          ..._items(),
          samplePod('p', liquid: 'Grape', status: 'pending'),
        ], syncFails: true);
        scan(tester, 'tracker');
        expect(find.textContaining('reached the cloud'), findsNothing);
        await tapOn(tester, find.byTooltip('Sort'));
        scan(tester, 'sort');
        await tester.tapAt(const Offset(5, 5));
        await settle(tester);
        await tester.drag(find.byType(Dismissible).first, const Offset(-340, 0));
        await settle(tester);
      });

      screen('pending banner', (tester) async {
        final app = await show(tester, const HomeScreen());
        await app.box.put('p', samplePod('p', status: 'pending'));
        app.pods.setSearchQuery('');
        await settle(tester);
        expect(find.text('1 change not synced'), findsOneWidget);
      });

      screen('tracker empty and no match', (tester) async {
        final app = await show(tester, const HomeScreen(), items: []);
        scan(tester, 'empty');
        app.pods.setSearchQuery('zzz');
        await settle(tester);
      });

      screen('archive and delete dialog', (tester) async {
        await show(tester, const HomeScreen());
        await tab(tester, Icons.archive_rounded);
        scan(tester, 'archive');
        await tapOn(tester, find.byTooltip('Delete permanently'));
        scan(tester, 'delete');
        await tapOn(tester, find.widgetWithText(TextButton, 'Delete'));
      });

      screen('archive restore and empty', (tester) async {
        await show(tester, const HomeScreen());
        await tab(tester, Icons.archive_rounded);
        await tester.tap(find.byTooltip('Restore to Tracker'));
        await tester.pump(const Duration(milliseconds: 400));
        scan(tester, 'restored');
        await settle(tester);
      });

      screen('stats', (tester) async {
        await show(tester, const HomeScreen());
        await tab(tester, Icons.insights_rounded);
        scan(tester, 'top');
        if (size.height < 4000) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -1500));
          await settle(tester);
        }
      });

      screen('stats empty', (tester) async {
        await show(tester, const HomeScreen(), items: []);
        await tab(tester, Icons.insights_rounded);
      });

      screen('guide', (tester) async {
        await show(tester, const HomeScreen());
        await tab(tester, Icons.menu_book_rounded);
        for (final (title, device) in [
          ('Freebase', 'Oxva Nexlim'),
          ('Saltnic', 'Oxva Xlim Ultra 3'),
          ('Saltnic HN', 'Thelema Nano Lost Vape'),
        ]) {
          await tapOn(tester, find.text(title));
          await tapOn(tester, find.text(device));
          scan(tester, title);
          await tapOn(tester, find.text(title));
        }
      });

      screen('profile view, edit, sign out', (tester) async {
        await show(tester, const HomeScreen());
        await tab(tester, Icons.person_rounded);
        scan(tester, 'view');
        await reveal(tester, 'Import from CSV');
        scan(tester, 'data');
        await reveal(tester, 'Sign out');
        await tapOn(tester, find.text('Sign out'));
        scan(tester, 'sign out');
        await tapOn(tester, find.widgetWithText(TextButton, 'Cancel'));
        await tester.drag(find.byType(ProfileScreen), const Offset(0, 3000));
        await settle(tester);
        await reveal(tester, 'Edit profile');
        await tapOn(tester, find.text('Edit profile'));
      });

      screen('import summary', (tester) async {
        FilePicker.platform = FakePicker(
            'Device,Liquid,Resistance(Ohm),Watt,Date\n'
            'Caliburn,Mango,0.8,18,2026-05-01\n'
            ',Mango,0.8,18,\n'
            'Caliburn,,0.8,18,\n'
            'Caliburn,Mango,x,18,\n'
            'Caliburn,Mango,0.8,x,\n'
            'Caliburn,Mango,0.8,18,x\n');
        await show(tester, const HomeScreen());
        await tab(tester, Icons.person_rounded);
        await reveal(tester, 'Import from CSV');
        await tapOn(tester, find.text('Import from CSV'));
        expect(find.text('Import results'), findsOneWidget);
      });

      screen('add form: errors, history, photo sheet, date picker',
          (tester) async {
        await show(tester, const AddConfigScreen());
        scan(tester, 'form');
        await tapOn(tester, find.widgetWithText(FilledButton, 'Save setup'));
        scan(tester, 'errors');
        await tester.enterText(
            find.widgetWithText(TextFormField, 'Liquid name'), 'mango ice');
        await settle(tester);
        expect(find.textContaining('Best setup:'), findsOneWidget);
        scan(tester, 'history');
        await tapOn(tester, find.byType(ImagePickerCard));
        scan(tester, 'sheet');
        await tester.tapAt(const Offset(5, 30));
        await settle(tester);
        await tapOn(tester, find.text('First used on'));
      });

      screen('edit form with custom device', (tester) async {
        await show(
            tester, AddConfigScreen(configToEdit: samplePod('a', device: 'Caliburn')));
      });

      screen('first load stages on every tab', (tester) async {
        await AppHarness.pump(tester, const HomeScreen(),
            size: size,
            scale: scale,
            sync: false,
            intercept: (r) => Completer<http.Response?>().future);
        for (final icon in [
          Icons.list_alt_rounded,
          Icons.insights_rounded,
          Icons.archive_rounded,
          Icons.menu_book_rounded,
          Icons.person_rounded,
        ]) {
          await tab(tester, icon);
          scan(tester, 'loading $icon');
        }
        await tester.pump(const Duration(seconds: 5));
        scan(tester, 'slow');
        await tester.pump(const Duration(seconds: 11));
        await settle(tester);
        scan(tester, 'stuck');
      });

      screen('failed load and pull', (tester) async {
        final app = await show(tester, const HomeScreen(),
            items: [], syncFails: true);
        expect(find.text("Data didn't load"), findsOneWidget);
        scan(tester, 'failed');
        await tab(tester, Icons.archive_rounded);
        scan(tester, 'failed archive');
        await app.box.put('a', samplePod('a', active: false));
        await app.pods.syncData();
        await settle(tester);
        final finger =
            await tester.startGesture(tester.getCenter(find.text('Mango Ice')));
        for (var i = 0; i < 4; i++) {
          await finger.moveBy(const Offset(0, 25));
          await tester.pump(const Duration(milliseconds: 16));
        }
        scan(tester, 'pulling');
        for (var i = 0; i < 8; i++) {
          await finger.moveBy(const Offset(0, 25));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await finger.up();
        await settle(tester);
        expect(find.text("Couldn't refresh. Check your internet."), findsOneWidget);
      });

      screen('share poster', (tester) async {
        // Poster dipotret selebar 400, tidak mengikuti layar.
        await show(
            tester,
            Scaffold(
                body: SingleChildScrollView(
                    child: FittedBox(
                        child: SharePoster(config: samplePod('a'))))));
      });
    });
  }
}
