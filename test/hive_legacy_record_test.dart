import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pod_tracker/models/pod_config.dart';

/// Writes a PodConfig the way app versions before fields 14-16 existed did
/// (fields 0-2 and 4-13 only).
class _LegacyAdapter extends TypeAdapter<PodConfig> {
  @override
  final int typeId = 0;

  @override
  PodConfig read(BinaryReader reader) => throw UnimplementedError();

  @override
  void write(BinaryWriter writer, PodConfig obj) {
    writer
      ..writeByte(13)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.deviceName)
      ..writeByte(2)
      ..write(obj.resistance)
      ..writeByte(4)
      ..write(obj.liquidName)
      ..writeByte(5)
      ..write(obj.optimalWattage)
      ..writeByte(6)
      ..write(obj.airflowLevel)
      ..writeByte(7)
      ..write(obj.flavorRating)
      ..writeByte(8)
      ..write(obj.dateStarted)
      ..writeByte(9)
      ..write(obj.isStillActive)
      ..writeByte(10)
      ..write(obj.price)
      ..writeByte(11)
      ..write(obj.imagePath)
      ..writeByte(12)
      ..write(obj.flavorTags)
      ..writeByte(13)
      ..write(obj.userId);
  }
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('hive_legacy');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('records saved before syncStatus/isDeleted/podPrice existed still load',
      () async {
    Hive.registerAdapter(_LegacyAdapter(), override: true);
    final legacy = await Hive.openBox<PodConfig>('podBox');
    await legacy.put(
        'a',
        PodConfig(
          id: 'a',
          userId: 'u',
          deviceName: 'Oxva',
          resistance: 0.8,
          liquidName: 'Mango',
          optimalWattage: 20,
          airflowLevel: 'Setengah',
          dateStarted: DateTime(2026, 1, 1),
          price: 90000,
        ));
    await Hive.close();

    Hive.registerAdapter(PodConfigAdapter(), override: true);
    final box = await Hive.openBox<PodConfig>('podBox');
    final c = box.get('a')!;
    expect(c.liquidName, 'Mango');
    expect(c.syncStatus, 'synced');
    expect(c.isDeleted, isFalse);
    expect(c.podPrice, 0.0);
    expect(c.notes, '');
    expect(c.totalPrice, 90000);
  });

  test('notes round-trips through the current adapter', () async {
    Hive.registerAdapter(PodConfigAdapter(), override: true);
    final box = await Hive.openBox<PodConfig>('podBox');
    await box.put(
        'n',
        PodConfig(
          id: 'n', userId: 'u', deviceName: 'Oxva', resistance: 0.8,
          liquidName: 'Mango', optimalWattage: 20, airflowLevel: 'Setengah',
          dateStarted: DateTime(2026, 1, 1), notes: 'manis',
        ));
    await Hive.close();
    final reopened = await Hive.openBox<PodConfig>('podBox');
    expect(reopened.get('n')!.notes, 'manis');
  });

  test('row without notes parses to empty string', () {
    final c = podConfigFromRow({'id': 'a', 'notes': null});
    expect(c.notes, '');
    expect(podConfigFromRow({'id': 'a', 'notes': 'enak'}).notes, 'enak');
  });
}
