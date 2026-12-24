import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/review_log_repository.dart';

class SharedPrefsReviewLogRepository implements ReviewLogRepository {
  static const _key = 'review_logs';

  Future<List<ReviewLog>> _loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((e) => ReviewLog.fromJson(e.map((k, v) => MapEntry(k.toString(), v))))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveAll(List<ReviewLog> logs) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(logs.map((l) => l.toJson()).toList());
    await prefs.setString(_key, raw);
  }

  @override
  Future<void> insert(ReviewLog log) async {
    final logs = await _loadAll();
    logs.add(log);
    await _saveAll(logs);
  }

  @override
  Future<void> update(ReviewLog log) async {
    final logs = await _loadAll();
    final index = logs.indexWhere((l) => l.id == log.id);
    if (index >= 0) {
      logs[index] = log;
      await _saveAll(logs);
    }
  }

  @override
  Future<void> delete(String id) async {
    final logs = await _loadAll();
    logs.removeWhere((l) => l.id == id);
    await _saveAll(logs);
  }

  @override
  Future<List<ReviewLog>> getByQuestionId(String questionId) async {
    final logs = await _loadAll();
    final filtered =
        logs.where((l) => l.questionRecordId == questionId).toList();
    filtered.sort((a, b) => b.reviewedAt.compareTo(a.reviewedAt));
    return filtered;
  }

  @override
  Future<List<ReviewLog>> listAll() async => _loadAll();

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
