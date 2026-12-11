import 'dart:convert';

/// Representa um registro de peso salvo localmente.
class WeightRecord {
  final String id;
  final double weightKg;
  final DateTime recordedAt;
  final String source; // 'ble' ou 'manual'
  final String? deviceName;
  final String? rawHex;

  const WeightRecord({
    required this.id,
    required this.weightKg,
    required this.recordedAt,
    required this.source,
    this.deviceName,
    this.rawHex,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'weightKg': weightKg,
      'recordedAt': recordedAt.toIso8601String(),
      'source': source,
      'deviceName': deviceName,
      'rawHex': rawHex,
    };
  }

  factory WeightRecord.fromMap(Map<String, dynamic> map) {
    return WeightRecord(
      id: map['id'] as String,
      weightKg: (map['weightKg'] as num).toDouble(),
      recordedAt: DateTime.parse(map['recordedAt'] as String),
      source: map['source'] as String? ?? 'manual',
      deviceName: map['deviceName'] as String?,
      rawHex: map['rawHex'] as String?,
    );
  }

  String toJson() => jsonEncode(toMap());

  factory WeightRecord.fromJson(String source) =>
      WeightRecord.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
