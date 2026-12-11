import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'scale_parser.dart';

/// Dispositivo BLE encontrado durante o scan, com dados brutos para inspeção.
class DiscoveredScaleDevice {
  final BluetoothDevice device;
  final String id;
  final String name;
  final int rssi;
  final Map<int, List<int>> manufacturerData;
  final Map<String, List<int>> serviceData;
  final List<String> serviceUuids;
  final ParsedScaleReading? parsedReading;
  final DateTime lastSeen;

  const DiscoveredScaleDevice({
    required this.device,
    required this.id,
    required this.name,
    required this.rssi,
    required this.manufacturerData,
    required this.serviceData,
    required this.serviceUuids,
    required this.parsedReading,
    required this.lastSeen,
  });

  bool get looksLikeScale {
    final lower = name.toLowerCase();
    return parsedReading != null ||
        lower.contains('okok') ||
        lower.contains('scale') ||
        lower.contains('chipsea') ||
        lower.contains('qn-') ||
        lower.contains('yunmai') ||
        serviceUuids.any((u) => u.toLowerCase().contains('181d'));
  }

  String get manufacturerSummary {
    if (manufacturerData.isEmpty) return 'Nenhum';
    return manufacturerData.entries
        .map((e) =>
            '0x${e.key.toRadixString(16).padLeft(4, '0').toUpperCase()}: ${ScaleParser.formatHex(e.value)}')
        .join(' | ');
  }

  String get serviceDataSummary {
    if (serviceData.isEmpty) return 'Nenhum';
    return serviceData.entries
        .map((e) => '${e.key}: ${ScaleParser.formatHex(e.value)}')
        .join(' | ');
  }
}

/// Serviço responsável por permissões, scan BLE e leitura de pacotes da balança.
class BleScaleService {
  StreamSubscription<List<ScanResult>>? _scanSub;
  final _devicesController =
      StreamController<List<DiscoveredScaleDevice>>.broadcast();
  final Map<String, DiscoveredScaleDevice> _discovered = {};

  Stream<List<DiscoveredScaleDevice>> get devicesStream =>
      _devicesController.stream;

  Stream<bool> get isScanningStream => FlutterBluePlus.isScanning;

  Stream<BluetoothAdapterState> get adapterStateStream =>
      FlutterBluePlus.adapterState;

  /// Solicita permissões de Bluetooth e Localização necessárias no Android/iOS.
  Future<bool> requestPermissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();

    final scanGranted = statuses[Permission.bluetoothScan]?.isGranted ?? true;
    final connectGranted =
        statuses[Permission.bluetoothConnect]?.isGranted ?? true;
    final locationGranted =
        statuses[Permission.locationWhenInUse]?.isGranted ?? true;

    return scanGranted && connectGranted && locationGranted;
  }

  /// Inicia o scan BLE contínuo (com timeout padrão de 30s).
  Future<void> startScan({Duration timeout = const Duration(seconds: 30)}) async {
    final supported = await FlutterBluePlus.isSupported;
    if (!supported) {
      throw Exception('Bluetooth Low Energy (BLE) não é suportado neste dispositivo.');
    }

    final granted = await requestPermissions();
    if (!granted) {
      throw Exception('Permissões de Bluetooth/Localização não concedidas.');
    }

    _discovered.clear();
    _devicesController.add([]);

    await _scanSub?.cancel();
    _scanSub = FlutterBluePlus.scanResults.listen((results) {
      final now = DateTime.now();
      for (final r in results) {
        final id = r.device.remoteId.str;
        final adv = r.advertisementData;
        final name = adv.advName.isNotEmpty
            ? adv.advName
            : (r.device.platformName.isNotEmpty
                ? r.device.platformName
                : 'Dispositivo sem nome');

        final serviceDataMap = <String, List<int>>{
          for (final entry in adv.serviceData.entries)
            entry.key.str: entry.value,
        };

        final parsed = ScaleParser.parseAdvertisement(
          manufacturerData: adv.manufacturerData,
          serviceData: serviceDataMap,
          deviceName: name,
        );

        _discovered[id] = DiscoveredScaleDevice(
          device: r.device,
          id: id,
          name: name,
          rssi: r.rssi,
          manufacturerData: adv.manufacturerData,
          serviceData: serviceDataMap,
          serviceUuids: adv.serviceUuids.map((g) => g.str).toList(),
          parsedReading: parsed,
          lastSeen: now,
        );
      }

      final sorted = _discovered.values.toList()
        ..sort((a, b) {
          if (a.looksLikeScale != b.looksLikeScale) {
            return a.looksLikeScale ? -1 : 1;
          }
          return b.rssi.compareTo(a.rssi);
        });

      _devicesController.add(sorted);
    });

    await FlutterBluePlus.startScan(
      timeout: timeout,
      androidUsesFineLocation: true,
    );
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
  }

  /// Conecta via GATT ao dispositivo e escuta notificações (útil se a balança
  /// não transmitir o peso apenas via Advertisement).
  Stream<ParsedScaleReading> connectAndListenGatt(BluetoothDevice device) async* {
    await device.connect(timeout: const Duration(seconds: 12));
    final services = await device.discoverServices();

    final controller = StreamController<ParsedScaleReading>();
    final subscriptions = <StreamSubscription<List<int>>>[];

    for (final service in services) {
      for (final char in service.characteristics) {
        if (char.properties.notify || char.properties.indicate) {
          await char.setNotifyValue(true);
          final sub = char.onValueReceived.listen((bytes) {
            final parsed = ScaleParser.parseGattWeightMeasurement(bytes);
            if (parsed != null) {
              controller.add(parsed);
            } else {
              // Emite também pacotes brutos caso seja protocolo proprietário
              controller.add(
                ParsedScaleReading(
                  weightKg: 0,
                  isStabilized: false,
                  protocol: 'GATT Raw (${char.uuid.str})',
                  rawHex: ScaleParser.formatHex(bytes),
                ),
              );
            }
          });
          subscriptions.add(sub);
        }
      }
    }

    try {
      yield* controller.stream;
    } finally {
      for (final sub in subscriptions) {
        await sub.cancel();
      }
      await controller.close();
      await device.disconnect();
    }
  }

  void dispose() {
    _scanSub?.cancel();
    _devicesController.close();
  }
}
