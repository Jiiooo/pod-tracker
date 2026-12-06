import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pod_tracker/screens/widgets/config_form_sections.dart';
import 'package:pod_tracker/theme/app_theme.dart';

void main() {
  test('input koma desimal valid, teks ngawur ditolak', () {
    expect(parseDecimal('0,8'), 0.8);
    expect(parseDecimal(' 1.2 '), 1.2);
    expect(parseDecimal('0,8,1'), isNull);
  });

  testWidgets('airflow kosong dan rating 0 tidak membuat form edit crash',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: AirflowAndRatingSection(
          airflow: '',
          rating: 0,
          onAirflowChanged: (_) {},
          onRatingChanged: (_) {},
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('0.0'), findsOneWidget);
  });
}
