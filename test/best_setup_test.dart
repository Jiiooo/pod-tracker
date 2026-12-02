import 'package:flutter_test/flutter_test.dart';
import 'package:pod_tracker/models/pod_config.dart';
import 'package:pod_tracker/providers/pod_provider.dart';

PodConfig _c(String id, String liquid, double rating, DateTime date,
        {String user = 'u', bool deleted = false, double res = 0.8, int w = 20, String notes = ''}) =>
    PodConfig(
      id: id, userId: user, deviceName: 'Oxva Nexlim', resistance: res,
      liquidName: liquid, optimalWattage: w, airflowLevel: 'Setengah',
      flavorRating: rating, dateStarted: date, isDeleted: deleted, notes: notes,
    );

void main() {
  final d1 = DateTime(2026, 1, 1), d2 = DateTime(2026, 5, 1);

  test('highest rating wins', () {
    final b = pickBestSetup([_c('a', 'Mango', 3, d2), _c('b', 'Mango', 4.5, d1, w: 25)], 'Mango');
    expect(b!.wattage, 25);
    expect(b.rating, 4.5);
  });

  test('tie -> newest date', () {
    final b = pickBestSetup([_c('a', 'Mango', 4, d1, w: 15), _c('b', 'Mango', 4, d2, w: 30)], 'Mango');
    expect(b!.wattage, 30);
  });

  test('case/whitespace-insensitive, carries notes', () {
    final b = pickBestSetup([_c('a', '  MANGO ', 4, d1, notes: 'manis')], 'mango  ');
    expect(b!.notes, 'manis');
  });

  test('deleted, other user, excluded and other liquid ignored; none -> null', () {
    final all = [
      _c('a', 'Mango', 5, d1, deleted: true),
      _c('b', 'Mango', 5, d1, user: 'other'),
      _c('c', 'Mango', 5, d1),
      _c('d', 'Grape', 5, d1),
    ];
    expect(pickBestSetup(all, 'Mango', userId: 'u', excludeId: 'c'), isNull);
    expect(pickBestSetup(all, 'Mango', userId: 'u')!.rating, 5);
    expect(pickBestSetup(all, '', userId: 'u'), isNull);
    expect(pickBestSetup(const [], 'Mango'), isNull);
  });
}
