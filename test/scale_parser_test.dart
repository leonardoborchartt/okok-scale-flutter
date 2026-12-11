import 'package:flutter_test/flutter_test.dart';
import 'package:okok_scale_app/models/weight_record.dart';
import 'package:okok_scale_app/services/scale_parser.dart';

void main() {
  group('ScaleParser', () {
    test('decodes standard GATT 0x2A9D weight in kg', () {
      // 72.50 kg -> 72.50 / 0.005 = 14500 = 0x38A4 (little-endian: A4 38)
      final reading = ScaleParser.parseGattWeightMeasurement([0x00, 0xA4, 0x38]);
      expect(reading, isNotNull);
      expect(reading!.weightKg, closeTo(72.50, 0.01));
      expect(reading.protocol, 'GATT 0x2A9D');
    });

    test('decodes standard GATT 0x2A9D weight in lbs to kg', () {
      // 150.00 lbs -> 15000 = 0x3A98 (little-endian: 98 3A), flags = 0x01 (imperial)
      final reading = ScaleParser.parseGattWeightMeasurement([0x01, 0x98, 0x3A]);
      expect(reading, isNotNull);
      expect(reading!.weightKg, closeTo(68.04, 0.02));
    });

    test('decodes OKOK v0x10 manufacturer advertisement', () {
      // 75.35 kg -> 7535 = 0x1D6F (big-endian at bytes [2..3])
      final packet = [
        0x10, 0x01, 0x1D, 0x6F, 0x01,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      ];
      final reading = ScaleParser.parseAdvertisement(
        manufacturerData: {0x0010: packet},
        serviceData: {},
        deviceName: 'OKOK-Scale',
      );
      expect(reading, isNotNull);
      expect(reading!.weightKg, closeTo(75.35, 0.01));
      expect(reading.isStabilized, isTrue);
    });
  });

  group('WeightRecord', () {
    test('serializes and deserializes JSON', () {
      final now = DateTime(2026, 12, 11, 16, 0);
      final record = WeightRecord(
        id: '1',
        weightKg: 74.2,
        recordedAt: now,
        source: 'ble',
        deviceName: 'OKOK',
        rawHex: '10 01 1C FC',
      );

      final restored = WeightRecord.fromJson(record.toJson());
      expect(restored.id, '1');
      expect(restored.weightKg, 74.2);
      expect(restored.recordedAt, now);
      expect(restored.source, 'ble');
      expect(restored.deviceName, 'OKOK');
    });
  });
}
