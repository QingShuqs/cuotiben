import 'package:uuid/uuid.dart';

import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/review_log_repository.dart';
import 'package:smart_wrong_notebook/src/data/repositories/question_repository.dart';

/// 复习记录服务：负责新增/修改/删除复习记录，
/// 并把「复习次数 / 最近复习时间」同步回题目本身。
class ReviewLogService {
  ReviewLogService({
    required ReviewLogRepository logRepository,
    required QuestionRepository questionRepository,
  })  : _logs = logRepository,
        _questions = questionRepository;

  final ReviewLogRepository _logs;
  final QuestionRepository _questions;

  /// 记录一次复习
  Future<ReviewLog> record(String questionId, ReviewResult result) async {
    final log = ReviewLog(
      id: const Uuid().v4(),
      questionRecordId: questionId,
      reviewedAt: await _nextTimestamp(questionId),
      result: result,
    );
    await _logs.insert(log);
    await _syncQuestion(questionId);
    return log;
  }

  /// 取一个「严格晚于该题已有记录」的时间戳。
  ///
  /// `DateTime.now()` 在部分平台只有毫秒级精度，连续记录会得到相同时间；
  /// 而 `List.sort` 不保证稳定，时间戳并列时「最近一次复习」取到哪条是不确定的，
  /// 掌握状态就会随机跳动。这里强制递增 1ms 让顺序始终确定。
  Future<DateTime> _nextTimestamp(String questionId) async {
    final existing = await _logs.getByQuestionId(questionId);
    final now = DateTime.now();
    if (existing.isEmpty) return now;
    final latest = existing.first.reviewedAt;
    return now.isAfter(latest) ? now : latest.add(const Duration(milliseconds: 1));
  }

  /// 更正一条记录的复习结果（点错了）
  Future<void> updateResult(ReviewLog log, ReviewResult result) async {
    await _logs.update(log.copyWith(result: result));
    await _syncQuestion(log.questionRecordId);
  }

  /// 删除一条记录（误点后直接撤销）
  Future<void> remove(ReviewLog log) async {
    await _logs.delete(log.id);
    await _syncQuestion(log.questionRecordId);
  }

  Future<List<ReviewLog>> logsOf(String questionId) =>
      _logs.getByQuestionId(questionId);

  /// 用复习记录重算所有题目的掌握状态。
  ///
  /// 用于修复历史数据：早期版本不会把复习结果写回 `masteryLevel`，
  /// 于是出现「明明复习过，标签却一直显示待复习、首页进度一直是 0」。
  /// 只需在启动时跑一次，此后由 record/updateResult/remove 增量维护。
  Future<void> recalculateAllMasteryLevels() async {
    final questions = await _questions.listAll();
    final logs = await _logs.listAll();

    final latestByQuestion = <String, ReviewLog>{};
    for (final log in logs) {
      final current = latestByQuestion[log.questionRecordId];
      if (current == null || log.reviewedAt.isAfter(current.reviewedAt)) {
        latestByQuestion[log.questionRecordId] = log;
      }
    }

    for (final question in questions) {
      final latest = latestByQuestion[question.id];
      final expected = latest == null
          ? MasteryLevel.newQuestion
          : latest.result.masteryLevel;
      if (question.masteryLevel != expected) {
        await _questions.updateReviewStats(
          question.id,
          reviewCount: question.reviewCount,
          lastReviewedAt: question.lastReviewedAt,
          masteryLevel: expected,
        );
      }
    }
  }

  Future<void> _syncQuestion(String questionId) async {
    final logs = await _logs.getByQuestionId(questionId);
    final question = await _questions.getById(questionId);
    if (question == null) return;
    final latest =
        logs.isEmpty ? question.lastReviewedAt : logs.first.reviewedAt;
    // 只改三个字段：走 saveDraft 会把这道题的练习题整组删掉重插，没必要。
    await _questions.updateReviewStats(
      questionId,
      reviewCount: logs.length,
      lastReviewedAt: latest,
      // 掌握状态由最近一次复习结果派生，保证与复习记录永远一致。
      // 删光记录即回到「待复习」，口径与启动时的 recalculateAllMasteryLevels 对齐；
      // 否则首页统计 / 错题本列表（读库里的 masteryLevel）会和详情页（读复习记录）打架。
      masteryLevel: masteryLevelFromLogs(logs),
    );
  }
}
