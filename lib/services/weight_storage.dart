import 'package:shared_preferences/shared_preferences.dart';
import '../models/weight_record.dart';

/// Persistência local simples dos registros de peso usando SharedPreferences.
class WeightStorage {
  static const _storageKey = 'okok_weight_records_v1';

  Future<List<WeightRecord>> loadRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_storageKey) ?? <String>[];
    final records = rawList.map(WeightRecord.fromJson).toList();
    records.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return records;
  }

  Future<void> saveRecord(WeightRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await loadRecords();
    current.insert(0, record);
    await prefs.setStringList(
      _storageKey,
      current.map((r) => r.toJson()).toList(),
    );
  }

  Future<void> deleteRecord(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await loadRecords();
    current.removeWhere((r) => r.id == id);
    await prefs.setStringList(
      _storageKey,
      current.map((r) => r.toJson()).toList(),
    );
  }
}
