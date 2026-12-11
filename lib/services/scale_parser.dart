/// Resultado da decodificação de um pacote BLE da balança.
class ParsedScaleReading {
  final double weightKg;
  final bool isStabilized;
  final String protocol;
  final String rawHex;

  const ParsedScaleReading({
    required this.weightKg,
    required this.isStabilized,
    required this.protocol,
    required this.rawHex,
  });
}

/// Utilitário para converter bytes BLE em leitura de peso (kg).
class ScaleParser {
  static const double _minValidKg = 10.0;
  static const double _maxValidKg = 250.0;
  static const double _lbToKg = 0.45359237;

  /// Formata uma lista de bytes em hexadecimal legível (ex: "10 FF 02 8A").
  static String formatHex(List<int> bytes) {
    return bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
  }

  /// Tenta extrair o peso a partir de pacotes de Advertisement BLE
  /// (Manufacturer Data e Service Data).
  static ParsedScaleReading? parseAdvertisement({
    required Map<int, List<int>> manufacturerData,
    required Map<String, List<int>> serviceData,
    required String deviceName,
  }) {
    // 1. Padrão Bluetooth SIG Weight Scale Service (0x181D)
    for (final entry in serviceData.entries) {
      final uuid = entry.key.toLowerCase();
      if (uuid.contains('181d')) {
        final parsed = parseGattWeightMeasurement(entry.value);
        if (parsed != null) return parsed;
      }
    }

    // 2. Pacotes proprietários OKOK / Chipsea em Manufacturer Data
    for (final entry in manufacturerData.entries) {
      final companyId = entry.key;
      final data = entry.value;
      final hex = formatHex(data);

      // Formato OKOK v1 / Chipsea (companyId comum: 0x0010, 0xC0XX, 0xF0FF, 0x01A8)
      // Muitas balanças OKOK enviam o peso em 0.01 kg (big-endian) nos primeiros bytes
      // ou após um cabeçalho de 2 bytes, com flag de estabilização.
      final okokParsed = _tryParseOkokManufacturer(
        companyId: companyId,
        data: data,
        rawHex: hex,
        deviceName: deviceName,
      );
      if (okokParsed != null) {
        return okokParsed;
      }
    }

    return null;
  }

  /// Decodifica a característica padrão GATT Weight Measurement (UUID 0x2A9D).
  static ParsedScaleReading? parseGattWeightMeasurement(List<int> bytes) {
    if (bytes.length < 3) return null;

    final flags = bytes[0];
    final isImperial = (flags & 0x01) != 0;
    final rawValue = bytes[1] | (bytes[2] << 8); // Little-endian uint16

    final double weightKg = isImperial
        ? (rawValue * 0.01) * _lbToKg
        : rawValue * 0.005;

    if (!_isPlausibleWeight(weightKg)) return null;

    return ParsedScaleReading(
      weightKg: _round2(weightKg),
      isStabilized: true,
      protocol: 'GATT 0x2A9D',
      rawHex: formatHex(bytes),
    );
  }

  static ParsedScaleReading? _tryParseOkokManufacturer({
    required int companyId,
    required List<int> data,
    required String rawHex,
    required String deviceName,
  }) {
    final lowerName = deviceName.toLowerCase();
    final looksLikeScale = lowerName.contains('okok') ||
        lowerName.contains('scale') ||
        lowerName.contains('chipsea') ||
        lowerName.contains('qn-') ||
        lowerName.contains('yunmai') ||
        companyId == 0x0010 ||
        companyId == 0xF0FF ||
        companyId == 0x01A8 ||
        (companyId & 0xFF00) == 0xC000;

    if (!looksLikeScale || data.length < 4) return null;

    // Padrão OKOK clássico (versão 0x10 / 0x11):
    // Bytes [0..1] ou [2..3] em big-endian representando peso * 100 (ex: 7250 = 72.50 kg)
    // ou peso * 10 (ex: 725 = 72.5 kg).
    if (data.length >= 13 && (data[0] == 0x10 || data[0] == 0x11 || data[0] == 0x20)) {
      final raw = (data[2] << 8) | data[3];
      final weightKg = raw / 100.0;
      if (_isPlausibleWeight(weightKg)) {
        final statusByte = data.length > 4 ? data[4] : 0;
        final stabilized = (statusByte & 0x01) != 0 || statusByte == 0;
        return ParsedScaleReading(
          weightKg: _round2(weightKg),
          isStabilized: stabilized,
          protocol: 'OKOK (0x${data[0].toRadixString(16).toUpperCase()})',
          rawHex: rawHex,
        );
      }
    }

    // Padrão OKOK alternativo onde os bytes [0..1] já são o peso em 0.01 kg (big-endian)
    final rawHeadBe = (data[0] << 8) | data[1];
    final weightHeadBe = rawHeadBe / 100.0;
    if (_isPlausibleWeight(weightHeadBe)) {
      return ParsedScaleReading(
        weightKg: _round2(weightHeadBe),
        isStabilized: true,
        protocol: 'OKOK-BE (0x${companyId.toRadixString(16).toUpperCase()})',
        rawHex: rawHex,
      );
    }

    return null;
  }

  static bool _isPlausibleWeight(double kg) =>
      kg >= _minValidKg && kg <= _maxValidKg;

  static double _round2(double value) =>
      (value * 100).roundToDouble() / 100.0;
}
