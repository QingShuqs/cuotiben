import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// 答案图片存储：维护 questionId → 答案图路径 的映射，
/// 用 SharedPreferences 持久化，避免改动 Drift schema。
class AnswerImageService {
  AnswerImageService();

  static const _storageKey = 'answer_images_v1';

  Future<Map<String, String>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return <String, String>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, String>{};
      final map = decoded.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      );
      // 清理已不存在文件的脏数据
      final cleaned = <String, String>{};
      for (final entry in map.entries) {
        if (await File(entry.value).exists()) {
          cleaned[entry.key] = entry.value;
        }
      }
      return cleaned;
    } catch (_) {
      return <String, String>{};
    }
  }

  Future<void> saveAll(Map<String, String> map) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(map));
  }

  /// 覆盖某题的答案图路径。
  ///
  /// 同步导入时用：此时不清理旧文件——旧图可能还被界面引用，
  /// 交给 AnswerImagesNotifier（它知道何时该删）更稳妥。
  Future<void> setPath(String questionId, String path) async {
    final map = await loadAll();
    map[questionId] = path;
    await saveAll(map);
  }
}
