import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:intl/intl.dart';
import '../models/weight_record.dart';
import '../services/ble_scale_service.dart';
import '../services/scale_parser.dart';
import '../services/weight_storage.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _bleService = BleScaleService();
  final _storage = WeightStorage();
  final _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

  List<WeightRecord> _records = [];
  List<DiscoveredScaleDevice> _devices = [];
  bool _isScanning = false;
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;

  ParsedScaleReading? _liveReading;
  String? _liveDeviceName;
  StreamSubscription? _devicesSub;
  StreamSubscription? _scanningSub;
  StreamSubscription? _adapterSub;
  StreamSubscription? _gattSub;

  @override
  void initState() {
    super.initState();
    _loadRecords();

    _devicesSub = _bleService.devicesStream.listen((devices) {
      if (!mounted) return;
      setState(() {
        _devices = devices;
        // Atualiza leitura ao vivo se algum dispositivo trouxe peso válido
        for (final d in devices) {
          if (d.parsedReading != null && d.parsedReading!.weightKg > 0) {
            _liveReading = d.parsedReading;
            _liveDeviceName = d.name;
            break;
          }
        }
      });
    });

    _scanningSub = _bleService.isScanningStream.listen((scanning) {
      if (!mounted) return;
      setState(() => _isScanning = scanning);
    });

    _adapterSub = _bleService.adapterStateStream.listen((state) {
      if (!mounted) return;
      setState(() => _adapterState = state);
    });
  }

  @override
  void dispose() {
    _devicesSub?.cancel();
    _scanningSub?.cancel();
    _adapterSub?.cancel();
    _gattSub?.cancel();
    _bleService.dispose();
    super.dispose();
  }

  Future<void> _loadRecords() async {
    final loaded = await _storage.loadRecords();
    if (!mounted) return;
    setState(() => _records = loaded);
  }

  Future<void> _toggleScan() async {
    if (_isScanning) {
      await _bleService.stopScan();
      return;
    }

    try {
      await _bleService.startScan();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _saveWeight({
    required double weightKg,
    required String source,
    String? deviceName,
    String? rawHex,
  }) async {
    final record = WeightRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      weightKg: weightKg,
      recordedAt: DateTime.now(),
      source: source,
      deviceName: deviceName,
      rawHex: rawHex,
    );

    await _storage.saveRecord(record);
    await _loadRecords();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Peso ${weightKg.toStringAsFixed(2)} kg registrado!'),
      ),
    );
  }

  Future<void> _deleteRecord(String id) async {
    await _storage.deleteRecord(id);
    await _loadRecords();
  }

  Future<void> _connectGatt(DiscoveredScaleDevice scaleDevice) async {
    await _gattSub?.cancel();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Conectando em ${scaleDevice.name}...')),
    );

    _gattSub = _bleService.connectAndListenGatt(scaleDevice.device).listen(
      (reading) {
        if (!mounted) return;
        setState(() {
          if (reading.weightKg > 0) {
            _liveReading = reading;
            _liveDeviceName = scaleDevice.name;
          }
        });
        if (reading.weightKg == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${reading.protocol}: ${reading.rawHex}'),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      },
      onError: (err) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro GATT: $err')),
        );
      },
    );
  }

  Future<void> _showManualEntryDialog() async {
    final controller = TextEditingController(
      text: _liveReading != null ? _liveReading!.weightKg.toStringAsFixed(2) : '',
    );

    final confirmed = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Registrar Peso'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Peso (kg)',
            hintText: 'Ex: 72.5',
            suffixText: 'kg',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final normalized = controller.text.trim().replaceAll(',', '.');
              final value = double.tryParse(normalized);
              if (value != null && value >= 10 && value <= 250) {
                Navigator.pop(ctx, value);
              }
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );

    if (confirmed != null) {
      await _saveWeight(weightKg: confirmed, source: 'manual');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final latestWeight = _liveReading?.weightKg ??
        (_records.isNotEmpty ? _records.first.weightKg : null);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('OKOK Scale'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.monitor_weight_outlined), text: 'Peso'),
              Tab(icon: Icon(Icons.bluetooth_searching), text: 'Scanner BLE'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildWeightTab(theme, latestWeight),
            _buildScannerTab(theme),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showManualEntryDialog,
          icon: const Icon(Icons.add),
          label: const Text('Manual'),
        ),
      ),
    );
  }

  Widget _buildWeightTab(ThemeData theme, double? latestWeight) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  _liveReading != null
                      ? 'Leitura BLE (${_liveReading!.protocol})'
                      : 'Último peso registrado',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  latestWeight != null
                      ? '${latestWeight.toStringAsFixed(2)} kg'
                      : '--.-- kg',
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (_liveDeviceName != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Balança: $_liveDeviceName',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: _toggleScan,
                      icon: Icon(_isScanning ? Icons.stop : Icons.bluetooth_searching),
                      label: Text(_isScanning ? 'Parar Scan' : 'Buscar Balança'),
                    ),
                    if (_liveReading != null)
                      FilledButton.tonalIcon(
                        onPressed: () => _saveWeight(
                          weightKg: _liveReading!.weightKg,
                          source: 'ble',
                          deviceName: _liveDeviceName,
                          rawHex: _liveReading!.rawHex,
                        ),
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('Registrar Peso'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Histórico (${_records.length})',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        if (_records.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'Nenhum peso registrado ainda.\nSuba na balança durante o scan ou toque em "Manual".',
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          ..._records.map(
            (r) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(
                    r.source == 'ble' ? Icons.bluetooth_connected : Icons.edit,
                    size: 20,
                  ),
                ),
                title: Text(
                  '${r.weightKg.toStringAsFixed(2)} kg',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${_dateFormat.format(r.recordedAt)} • ${r.source == 'ble' ? (r.deviceName ?? 'BLE') : 'Manual'}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _deleteRecord(r.id),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildScannerTab(ThemeData theme) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _adapterState == BluetoothAdapterState.on
                      ? 'Suba na balança e toque em Buscar para inspecionar os pacotes BLE.'
                      : 'Ative o Bluetooth do celular para escanear.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _toggleScan,
                icon: Icon(_isScanning ? Icons.stop : Icons.play_arrow),
                label: Text(_isScanning ? 'Parar' : 'Buscar'),
              ),
            ],
          ),
        ),
        if (_isScanning) const LinearProgressIndicator(),
        Expanded(
          child: _devices.isEmpty
              ? const Center(
                  child: Text('Nenhum dispositivo BLE encontrado ainda.'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _devices.length,
                  itemBuilder: (context, index) {
                    final d = _devices[index];
                    return Card(
                      color: d.looksLikeScale
                          ? theme.colorScheme.secondaryContainer.withValues(alpha: 0.4)
                          : null,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  d.looksLikeScale
                                      ? Icons.monitor_weight
                                      : Icons.bluetooth,
                                  color: d.looksLikeScale
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    d.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Text('${d.rssi} dBm',
                                    style: theme.textTheme.bodySmall),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text('ID: ${d.id}', style: theme.textTheme.bodySmall),
                            if (d.parsedReading != null) ...[
                              const SizedBox(height: 6),
                              Chip(
                                label: Text(
                                  'Peso detectado: ${d.parsedReading!.weightKg.toStringAsFixed(2)} kg (${d.parsedReading!.protocol})',
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Text(
                              'Manufacturer: ${d.manufacturerSummary}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                              ),
                            ),
                            if (d.serviceData.isNotEmpty)
                              Text(
                                'Service Data: ${d.serviceDataSummary}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                ),
                              ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: () {
                                    final dump =
                                        'Name: ${d.name}\nID: ${d.id}\nMfr: ${d.manufacturerSummary}\nSvcData: ${d.serviceDataSummary}\nUUIDs: ${d.serviceUuids.join(", ")}';
                                    Clipboard.setData(ClipboardData(text: dump));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Dados BLE copiados!'),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.copy, size: 16),
                                  label: const Text('Copiar Hex'),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  onPressed: () => _connectGatt(d),
                                  child: const Text('Conectar GATT'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
