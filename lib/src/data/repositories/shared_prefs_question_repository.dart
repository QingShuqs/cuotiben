import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_wrong_notebook/src/data/repositories/question_repository.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';

class SharedPrefsQuestionRepository implements QuestionRepository {
  SharedPreferences? _prefs;
  static const String _questionsKey = 'questions_list';

  Future<SharedPreferences> get _preferences async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  @override
  Future<List<QuestionRecord>> listAll() async {
    final prefs = await _preferences;
    final json = prefs.getString(_questionsKey);
    if (json == null || json.isEmpty) return [];
    try {
      final list = jsonDecode(json) as List;
      return list.map((e) => QuestionRecord.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      return [];
    }
  }

  @override
  Future<QuestionRecord?> getById(String id) async {
    final all = await listAll();
    for (final q in all) {
      if (q.id == id) return q;
    }
    return null;
  }

  @override
  Future<void> saveDraft(QuestionRecord record) async {
    final all = await listAll();
    all.removeWhere((q) => q.id == record.id);
    all.add(record);
    await _saveAll(all);
  }

  @override
  Future<void> saveDrafts(List<QuestionRecord> records) async {
    final all = await listAll();
    for (final record in records) {
      all.removeWhere((q) => q.id == record.id);
      all.add(record);
    }
    await _saveAll(all);
  }

  @override
  Future<void> delete(String id) async {
    final all = await listAll();
    all.removeWhere((q) => q.id == id);
    await _saveAll(all);
  }

  @override
  Future<void> update(QuestionRecord record) async {
    await saveDraft(record);
  }

  @override
  Future<void> updateReviewStats(
    String id, {
    required int reviewCount,
    DateTime? lastReviewedAt,
    required MasteryLevel masteryLevel,
  }) async {
    final all = await listAll();
    final index = all.indexWhere((q) => q.id == id);
    if (index < 0) return;
    all[index] = all[index].copyWith(
      reviewCount: reviewCount,
      lastReviewedAt: lastReviewedAt,
      masteryLevel: masteryLevel,
    );
    await _saveAll(all);
  }

  @override
  Future<void> setFavorite(String id, bool favorite) async {
    final all = await listAll();
    final index = all.indexWhere((q) => q.id == id);
    if (index < 0) return;
    all[index] = all[index].copyWith(isFavorite: favorite);
    await _saveAll(all);
  }

  @override
  Future<void> setFolder(String id, String? folderId,
      {Subject? subject}) async {
    final all = await listAll();
    final index = all.indexWhere((q) => q.id == id);
    if (index < 0) return;
    all[index] = all[index].copyWith(
      folderId: folderId,
      clearFolderId: folderId == null,
      subject: subject,
    );
    await _saveAll(all);
  }

  @override
  Future<void> setFolderBatch(List<String> ids, String? folderId,
      {Subject? subject}) async {
    final all = await listAll();
    final idSet = ids.toSet();
    var changed = false;
    for (var i = 0; i < all.length; i++) {
      if (idSet.contains(all[i].id)) {
        all[i] = all[i].copyWith(
          folderId: folderId,
          clearFolderId: folderId == null,
          subject: subject,
        );
        changed = true;
      }
    }
    if (changed) await _saveAll(all);
  }

  Future<void> _saveAll(List<QuestionRecord> questions) async {
    final json = jsonEncode(questions.map((q) => q.toJson()).toList());
    await (await _preferences).setString(_questionsKey, json);
  }
}
