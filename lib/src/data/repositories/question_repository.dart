import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';

abstract class QuestionRepository {
  Future<void> saveDraft(QuestionRecord record);
  Future<void> saveDrafts(List<QuestionRecord> records);
  Future<List<QuestionRecord>> listAll();
  Future<QuestionRecord?> getById(String id);
  Future<void> delete(String id);
  Future<void> update(QuestionRecord record);

  /// 只更新复习相关的三个字段，避免为了记一次复习重写整条记录（含练习题）。
  Future<void> updateReviewStats(
    String id, {
    required int reviewCount,
    DateTime? lastReviewedAt,
    required MasteryLevel masteryLevel,
  });

  /// 标星 / 取消标星。
  Future<void> setFavorite(String id, bool favorite);

  /// 移动到文件夹（folderId 为 null 表示移出到未分类）。
  ///
  /// 传入 [subject] 时同步把题目的科目改成目标文件夹所属科目（树状分类：科目 → 文件夹）。
  Future<void> setFolder(String id, String? folderId, {Subject? subject});

  /// 批量移动到文件夹。
  Future<void> setFolderBatch(List<String> ids, String? folderId,
      {Subject? subject});
}

QuestionRecord _copyWithOverrides(
  QuestionRecord old, {
  int? reviewCount,
  DateTime? lastReviewedAt,
  bool clearLastReviewedAt = false,
  bool? isFavorite,
  String? folderId,
  bool clearFolderId = false,
  MasteryLevel? masteryLevel,
  Subject? subject,
}) {
  return QuestionRecord(
    id: old.id,
    imagePath: old.imagePath,
    subject: subject ?? old.subject,
    extractedQuestionText: old.extractedQuestionText,
    normalizedQuestionText: old.normalizedQuestionText,
    contentFormat: old.contentFormat,
    tags: old.tags,
    createdAt: old.createdAt,
    updatedAt: DateTime.now(),
    lastReviewedAt: clearLastReviewedAt
        ? null
        : (lastReviewedAt ?? old.lastReviewedAt),
    reviewCount: reviewCount ?? old.reviewCount,
    isFavorite: isFavorite ?? old.isFavorite,
    contentStatus: old.contentStatus,
    masteryLevel: masteryLevel ?? old.masteryLevel,
    analysisResult: old.analysisResult,
    savedExercises: old.savedExercises,
    aiTags: old.aiTags,
    aiKnowledgePoints: old.aiKnowledgePoints,
    customTags: old.customTags,
    sourceNote: old.sourceNote,
    splitResult: old.splitResult,
    candidateAnalyses: old.candidateAnalyses,
    parentQuestionId: old.parentQuestionId,
    rootQuestionId: old.rootQuestionId,
    splitOrder: old.splitOrder,
    folderId: clearFolderId ? null : (folderId ?? old.folderId),
  );
}

class InMemoryQuestionRepository implements QuestionRepository {
  final List<QuestionRecord> _items = <QuestionRecord>[];

  @override
  Future<List<QuestionRecord>> listAll() async =>
      List<QuestionRecord>.unmodifiable(_items);

  @override
  Future<QuestionRecord?> getById(String id) async {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> saveDraft(QuestionRecord record) async {
    _items.removeWhere((QuestionRecord item) => item.id == record.id);
    _items.add(record);
  }

  @override
  Future<void> saveDrafts(List<QuestionRecord> records) async {
    for (final record in records) {
      _items.removeWhere((QuestionRecord item) => item.id == record.id);
      _items.add(record);
    }
  }

  @override
  Future<void> delete(String id) async {
    _items.removeWhere((QuestionRecord item) => item.id == id);
  }

  @override
  Future<void> update(QuestionRecord record) async {
    final index =
        _items.indexWhere((QuestionRecord item) => item.id == record.id);
    if (index >= 0) {
      _items[index] = record;
    }
  }

  @override
  Future<void> updateReviewStats(
    String id, {
    required int reviewCount,
    DateTime? lastReviewedAt,
    required MasteryLevel masteryLevel,
  }) async {
    final index = _items.indexWhere((QuestionRecord item) => item.id == id);
    if (index < 0) return;
    _items[index] = _copyWithOverrides(
      _items[index],
      reviewCount: reviewCount,
      lastReviewedAt: lastReviewedAt,
      clearLastReviewedAt: lastReviewedAt == null,
      masteryLevel: masteryLevel,
    );
  }

  @override
  Future<void> setFavorite(String id, bool favorite) async {
    final index = _items.indexWhere((QuestionRecord item) => item.id == id);
    if (index < 0) return;
    _items[index] = _copyWithOverrides(_items[index], isFavorite: favorite);
  }

  @override
  Future<void> setFolder(String id, String? folderId,
      {Subject? subject}) async {
    final index = _items.indexWhere((QuestionRecord item) => item.id == id);
    if (index < 0) return;
    _items[index] = _copyWithOverrides(
      _items[index],
      folderId: folderId,
      clearFolderId: folderId == null,
      subject: subject,
    );
  }

  @override
  Future<void> setFolderBatch(List<String> ids, String? folderId,
      {Subject? subject}) async {
    for (final id in ids) {
      await setFolder(id, folderId, subject: subject);
    }
  }
}
