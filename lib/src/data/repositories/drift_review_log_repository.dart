import 'package:drift/drift.dart';
// 旧表 ReviewLogs 生成的 Drift 行类也叫 ReviewLog，与领域模型重名，这里隐藏掉。
import 'package:smart_wrong_notebook/src/data/local/app_database.dart'
    hide ReviewLog;
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/review_log_repository.dart';

/// 复习记录的 Drift 实现（表 [ReviewLogEntries]）。
///
/// 相比原先的 SharedPreferences 方案：写入只落一行，不再每次读全量 JSON、
/// 追加、再整体写回，记录多了不会越写越慢，也不会并发覆盖。
class DriftReviewLogRepository implements ReviewLogRepository {
  DriftReviewLogRepository(this._db);

  final AppDatabase _db;

  ReviewLog _toModel(ReviewLogEntry row) => ReviewLog(
        id: row.id,
        questionRecordId: row.questionId,
        reviewedAt: row.reviewedAt,
        result: ReviewResult.parse(row.result),
      );

  @override
  Future<void> insert(ReviewLog log) async {
    await _db.into(_db.reviewLogEntries).insertOnConflictUpdate(
          ReviewLogEntriesCompanion(
            id: Value<String>(log.id),
            questionId: Value<String>(log.questionRecordId),
            reviewedAt: Value<DateTime>(log.reviewedAt),
            result: Value<String>(log.result.name),
          ),
        );
  }

  @override
  Future<void> update(ReviewLog log) => insert(log);

  @override
  Future<void> delete(String id) async {
    await (_db.delete(_db.reviewLogEntries)
          ..where((t) => t.id.equals(id)))
        .go();
  }

  @override
  Future<List<ReviewLog>> getByQuestionId(String questionId) async {
    final rows = await (_db.select(_db.reviewLogEntries)
          ..where((t) => t.questionId.equals(questionId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.reviewedAt),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .get();
    return rows.map(_toModel).toList();
  }

  @override
  Future<List<ReviewLog>> listAll() async {
    final rows = await (_db.select(_db.reviewLogEntries)
          ..orderBy([(t) => OrderingTerm.desc(t.reviewedAt)]))
        .get();
    return rows.map(_toModel).toList();
  }

  @override
  Future<void> clear() async {
    await _db.delete(_db.reviewLogEntries).go();
  }

  /// 把旧版 SharedPreferences 里的复习记录搬到 Drift。
  ///
  /// 按 id 去重，可重复执行；返回实际写入的条数。
  Future<int> migrateFrom(List<ReviewLog> legacyLogs) async {
    if (legacyLogs.isEmpty) return 0;
    final existing = await listAll();
    final existingIds = existing.map((ReviewLog log) => log.id).toSet();
    final pending =
        legacyLogs.where((ReviewLog log) => !existingIds.contains(log.id)).toList();
    if (pending.isEmpty) return 0;

    await _db.batch((batch) {
      batch.insertAllOnConflictUpdate(
        _db.reviewLogEntries,
        pending
            .map((ReviewLog log) => ReviewLogEntriesCompanion(
                  id: Value<String>(log.id),
                  questionId: Value<String>(log.questionRecordId),
                  reviewedAt: Value<DateTime>(log.reviewedAt),
                  result: Value<String>(log.result.name),
                ))
            .toList(),
      );
    });
    return pending.length;
  }
}
