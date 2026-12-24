import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wrong_notebook/src/data/local/app_database.dart'
    hide ReviewLog;
import 'package:smart_wrong_notebook/src/data/repositories/drift_review_log_repository.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';

ReviewLog _log(String id, String questionId, DateTime at, ReviewResult result) {
  return ReviewLog(
    id: id,
    questionRecordId: questionId,
    reviewedAt: at,
    result: result,
  );
}

void main() {
  late AppDatabase database;
  late DriftReviewLogRepository repository;

  setUp(() {
    database = AppDatabase.memory();
    repository = DriftReviewLogRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('insert / getByQuestionId 按时间倒序返回', () async {
    await repository.insert(
        _log('log-1', 'q-1', DateTime(2026, 10, 1), ReviewResult.forgot));
    await repository.insert(
        _log('log-2', 'q-1', DateTime(2026, 10, 3), ReviewResult.familiar));
    await repository.insert(
        _log('log-3', 'q-2', DateTime(2026, 10, 2), ReviewResult.vague));

    final logs = await repository.getByQuestionId('q-1');
    expect(logs.map((l) => l.id), <String>['log-2', 'log-1']);
    expect(logs.first.result, ReviewResult.familiar);

    expect(await repository.listAll(), hasLength(3));
  });

  test('update 覆盖同一条记录，delete 按 id 删除', () async {
    await repository.insert(
        _log('log-1', 'q-1', DateTime(2026, 10, 1), ReviewResult.forgot));
    await repository.update(
        _log('log-1', 'q-1', DateTime(2026, 10, 1), ReviewResult.familiar));

    final logs = await repository.getByQuestionId('q-1');
    expect(logs, hasLength(1));
    expect(logs.single.result, ReviewResult.familiar);

    await repository.delete('log-1');
    expect(await repository.listAll(), isEmpty);
  });

  test('clear 清空全部记录', () async {
    await repository.insert(
        _log('log-1', 'q-1', DateTime(2026, 10, 1), ReviewResult.vague));
    await repository.insert(
        _log('log-2', 'q-2', DateTime(2026, 10, 2), ReviewResult.vague));

    await repository.clear();
    expect(await repository.listAll(), isEmpty);
  });

  test('migrateFrom 迁移旧数据并按 id 去重，可重复执行', () async {
    await repository.insert(
        _log('log-1', 'q-1', DateTime(2026, 10, 1), ReviewResult.vague));

    final legacy = <ReviewLog>[
      _log('log-1', 'q-1', DateTime(2026, 10, 1), ReviewResult.vague),
      _log('log-2', 'q-1', DateTime(2026, 10, 5), ReviewResult.familiar),
      _log('log-3', 'q-2', DateTime(2026, 10, 6), ReviewResult.forgot),
    ];

    final first = await repository.migrateFrom(legacy);
    expect(first, 2);

    final second = await repository.migrateFrom(legacy);
    expect(second, 0);

    final logs = await repository.getByQuestionId('q-1');
    expect(logs.map((l) => l.id), <String>['log-2', 'log-1']);
    expect(await repository.listAll(), hasLength(3));
  });
}
