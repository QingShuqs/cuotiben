import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';

abstract class ReviewLogRepository {
  Future<void> insert(ReviewLog log);

  /// 修改一条记录（如点错结果后更正）
  Future<void> update(ReviewLog log);

  /// 删除一条记录
  Future<void> delete(String id);

  Future<List<ReviewLog>> getByQuestionId(String questionId);

  Future<List<ReviewLog>> listAll();

  Future<void> clear();
}

class InMemoryReviewLogRepository implements ReviewLogRepository {
  final List<ReviewLog> _items = [];

  @override
  Future<void> insert(ReviewLog log) async => _items.add(log);

  @override
  Future<void> update(ReviewLog log) async {
    final index = _items.indexWhere((l) => l.id == log.id);
    if (index >= 0) _items[index] = log;
  }

  @override
  Future<void> delete(String id) async =>
      _items.removeWhere((l) => l.id == id);

  @override
  Future<List<ReviewLog>> getByQuestionId(String questionId) async {
    final filtered =
        _items.where((l) => l.questionRecordId == questionId).toList();
    filtered.sort((a, b) => b.reviewedAt.compareTo(a.reviewedAt));
    return filtered;
  }

  @override
  Future<List<ReviewLog>> listAll() async => List.unmodifiable(_items);

  @override
  Future<void> clear() async => _items.clear();
}
