import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wrong_notebook/src/data/repositories/question_repository.dart';
import 'package:smart_wrong_notebook/src/data/services/review_log_service.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/review_log_repository.dart';

QuestionRecord _question(String id) {
  return QuestionRecord.draft(
    id: id,
    imagePath: '/tmp/$id.jpg',
    subject: Subject.math,
    recognizedText: '题目 $id',
  ).copyWith(
    contentStatus: ContentStatus.ready,
    masteryLevel: MasteryLevel.newQuestion,
  );
}

ReviewLogService _service({
  required ReviewLogRepository logs,
  required QuestionRepository questions,
}) {
  return ReviewLogService(
    logRepository: logs,
    questionRepository: questions,
  );
}

void main() {
  late InMemoryReviewLogRepository logs;
  late InMemoryQuestionRepository questions;
  late ReviewLogService service;

  setUp(() {
    logs = InMemoryReviewLogRepository();
    questions = InMemoryQuestionRepository();
    service = _service(logs: logs, questions: questions);
  });

  group('record', () {
    test('记录一次复习会写入历史', () async {
      await questions.saveDraft(_question('q1'));

      final log = await service.record('q1', ReviewResult.familiar);

      expect(log.questionRecordId, 'q1');
      expect(log.result, ReviewResult.familiar);
      expect(log.id, isNotEmpty);
      expect((await service.logsOf('q1')).length, 1);
    });

    test('多次复习会累加次数并同步最近时间', () async {
      await questions.saveDraft(_question('q1'));

      await service.record('q1', ReviewResult.forgot);
      await service.record('q1', ReviewResult.familiar);

      final updated = await questions.getById('q1');
      expect(updated!.reviewCount, 2);
      expect(updated.lastReviewedAt, isNotNull);
    });

    test('不同题目的记录互不影响', () async {
      await questions.saveDraft(_question('q1'));
      await questions.saveDraft(_question('q2'));

      await service.record('q1', ReviewResult.vague);
      await service.record('q1', ReviewResult.vague);
      await service.record('q2', ReviewResult.familiar);

      expect((await service.logsOf('q1')).length, 2);
      expect((await service.logsOf('q2')).length, 1);
      expect((await questions.getById('q2'))!.reviewCount, 1);
    });
  });

  group('updateResult', () {
    test('更正结果可以改掉点错的档位', () async {
      await questions.saveDraft(_question('q1'));
      final log = await service.record('q1', ReviewResult.forgot);

      await service.updateResult(log, ReviewResult.familiar);

      final stored = await service.logsOf('q1');
      expect(stored.single.result, ReviewResult.familiar);
      expect(stored.single.id, log.id);
    });

    test('更正不会改变记录条数与时间', () async {
      await questions.saveDraft(_question('q1'));
      final log = await service.record('q1', ReviewResult.vague);
      final before = await questions.getById('q1');

      await service.updateResult(log, ReviewResult.forgot);

      final after = await questions.getById('q1');
      expect(after!.reviewCount, 1);
      expect(after.lastReviewedAt, before!.lastReviewedAt);
    });
  });

  group('remove', () {
    test('删除一条记录会回退复习次数', () async {
      await questions.saveDraft(_question('q1'));
      final first = await service.record('q1', ReviewResult.forgot);
      await service.record('q1', ReviewResult.familiar);

      await service.remove(first);

      expect((await service.logsOf('q1')).length, 1);
      expect((await questions.getById('q1'))!.reviewCount, 1);
    });

    test('删光后次数归零', () async {
      await questions.saveDraft(_question('q1'));
      final only = await service.record('q1', ReviewResult.vague);

      await service.remove(only);

      expect(await service.logsOf('q1'), isEmpty);
      expect((await questions.getById('q1'))!.reviewCount, 0);
    });
  });

  group('logsOf', () {
    test('按时间倒序返回', () async {
      await questions.saveDraft(_question('q1'));
      final old = ReviewLog(
        id: 'old',
        questionRecordId: 'q1',
        reviewedAt: DateTime(2026, 1, 1, 8),
        result: ReviewResult.vague,
      );
      final recent = ReviewLog(
        id: 'recent',
        questionRecordId: 'q1',
        reviewedAt: DateTime(2026, 1, 5, 8),
        result: ReviewResult.familiar,
      );
      await logs.insert(old);
      await logs.insert(recent);

      final result = await service.logsOf('q1');

      expect(result.map((l) => l.id).toList(), <String>['recent', 'old']);
    });
  });

  group('掌握状态由复习结果派生', () {
    test('熟悉→已掌握、模糊→复习中、忘记→待复习', () {
      expect(ReviewResult.familiar.masteryLevel, MasteryLevel.mastered);
      expect(ReviewResult.vague.masteryLevel, MasteryLevel.reviewing);
      expect(ReviewResult.forgot.masteryLevel, MasteryLevel.newQuestion);
    });

    test('记录复习后掌握状态同步回题目', () async {
      await questions.saveDraft(_question('q1'));
      await service.record('q1', ReviewResult.familiar);

      expect((await questions.getById('q1'))!.masteryLevel,
          MasteryLevel.mastered);
    });

    test('更正结果后掌握状态跟着变', () async {
      await questions.saveDraft(_question('q1'));
      final log = await service.record('q1', ReviewResult.familiar);

      await service.updateResult(log, ReviewResult.forgot);

      expect(
          (await questions.getById('q1'))!.masteryLevel, MasteryLevel.newQuestion);
    });

    test('最近一次复习决定状态（不是第一次）', () async {
      await questions.saveDraft(_question('q1'));
      await service.record('q1', ReviewResult.forgot);
      await service.record('q1', ReviewResult.vague);
      final last = await service.record('q1', ReviewResult.familiar);

      expect(
          (await questions.getById('q1'))!.masteryLevel, MasteryLevel.mastered);
      expect(last.result, ReviewResult.familiar);
    });

    test('删掉一条后状态回退到剩余最近一次', () async {
      await questions.saveDraft(_question('q1'));
      await service.record('q1', ReviewResult.forgot);
      final second = await service.record('q1', ReviewResult.vague);

      await service.remove(second);

      expect(
          (await questions.getById('q1'))!.masteryLevel, MasteryLevel.newQuestion);
    });

    test('删光全部记录后回到待复习', () async {
      await questions.saveDraft(_question('q1'));
      final only = await service.record('q1', ReviewResult.familiar);
      expect((await questions.getById('q1'))!.masteryLevel,
          MasteryLevel.mastered);

      await service.remove(only);

      final updated = (await questions.getById('q1'))!;
      expect(updated.masteryLevel, MasteryLevel.newQuestion,
          reason: '复习记录是掌握状态的唯一来源，删光就该回到待复习，'
              '否则首页统计会和详情页打架');
      expect(updated.reviewCount, 0);
    });

    test('recalculateAllMasteryLevels 修复历史遗留的不一致状态', () async {
      // 模拟历史数据：复习过了，但 masteryLevel 还停在旧值
      final stale = _question('q1').copyWith(masteryLevel: MasteryLevel.reviewing);
      await questions.saveDraft(stale);
      await questions.saveDraft(_question('q2')); // 从未复习过
      await logs.insert(ReviewLog(
        id: 'old-1',
        questionRecordId: 'q1',
        reviewedAt: DateTime(2026, 1, 1),
        result: ReviewResult.forgot,
      ));
      await logs.insert(ReviewLog(
        id: 'old-2',
        questionRecordId: 'q1',
        reviewedAt: DateTime(2026, 1, 9),
        result: ReviewResult.familiar,
      ));

      await service.recalculateAllMasteryLevels();

      expect((await questions.getById('q1'))!.masteryLevel,
          MasteryLevel.mastered,
          reason: '最近一次是「熟悉」，应重算为已掌握');
      expect((await questions.getById('q2'))!.masteryLevel,
          MasteryLevel.newQuestion,
          reason: '无复习记录应为待复习');
    });
  });

  group('ReviewResult', () {
    test('parse 支持枚举名与中文标签', () {
      expect(ReviewResult.parse('familiar'), ReviewResult.familiar);
      expect(ReviewResult.parse('熟悉'), ReviewResult.familiar);
      expect(ReviewResult.parse('模糊'), ReviewResult.vague);
      expect(ReviewResult.parse('忘记'), ReviewResult.forgot);
    });

    test('parse 遇到脏数据回落到模糊', () {
      expect(ReviewResult.parse(null), ReviewResult.vague);
      expect(ReviewResult.parse('reviewing'), ReviewResult.vague);
      expect(ReviewResult.parse('mastered'), ReviewResult.vague);
    });

    test('JSON 往返保持结果', () {
      final log = ReviewLog(
        id: 'x',
        questionRecordId: 'q1',
        reviewedAt: DateTime(2026, 3, 4, 5, 6),
        result: ReviewResult.forgot,
      );

      final restored = ReviewLog.fromJson(log.toJson());

      expect(restored.id, log.id);
      expect(restored.result, log.result);
      expect(restored.reviewedAt, log.reviewedAt);
    });
  });
}
