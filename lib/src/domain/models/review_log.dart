import 'package:flutter/material.dart';

import 'mastery_level.dart';

/// 单次复习的结果
enum ReviewResult {
  familiar('熟悉', Color(0xFF16A34A)),
  vague('模糊', Color(0xFFD97706)),
  forgot('忘记', Color(0xFFDC2626));

  const ReviewResult(this.label, this.color);

  final String label;
  final Color color;

  /// 该结果对应的掌握状态。
  ///
  /// 复习记录是掌握状态的唯一来源：最近一次复习定状态，
  /// 避免「已复习但标签仍显示待复习」这类两套状态打架的问题。
  MasteryLevel get masteryLevel => switch (this) {
        ReviewResult.familiar => MasteryLevel.mastered,
        ReviewResult.vague => MasteryLevel.reviewing,
        ReviewResult.forgot => MasteryLevel.newQuestion,
      };

  /// 容错解析（兼容旧数据：枚举名、中文标签、旧系统的任意字符串）
  static ReviewResult parse(dynamic raw) {
    final text = raw?.toString() ?? '';
    for (final r in ReviewResult.values) {
      if (r.name == text || r.label == text) return r;
    }
    return ReviewResult.vague;
  }
}

/// 由复习记录推导掌握状态：最近一次复习的结果说了算。
///
/// **前提**：[logs] 必须已按 `reviewedAt` 倒序（最近一次在前），
/// 仓储层的 `getByQuestionId` 已保证这一点。
/// 没有任何复习记录时视为待复习。
MasteryLevel masteryLevelFromLogs(List<ReviewLog> logs) =>
    logs.isEmpty ? MasteryLevel.newQuestion : logs.first.result.masteryLevel;

/// 一条复习记录：某题在某个时间点复习了一次，结果如何
class ReviewLog {
  const ReviewLog({
    required this.id,
    required this.questionRecordId,
    required this.reviewedAt,
    required this.result,
  });

  final String id;
  final String questionRecordId;
  final DateTime reviewedAt;
  final ReviewResult result;

  ReviewLog copyWith({
    DateTime? reviewedAt,
    ReviewResult? result,
  }) {
    return ReviewLog(
      id: id,
      questionRecordId: questionRecordId,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      result: result ?? this.result,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'questionRecordId': questionRecordId,
        'reviewedAt': reviewedAt.toIso8601String(),
        'result': result.name,
      };

  static ReviewLog fromJson(Map<String, dynamic> json) {
    return ReviewLog(
      id: json['id'] as String,
      questionRecordId: json['questionRecordId'] as String,
      reviewedAt: DateTime.tryParse(json['reviewedAt'] as String? ?? '') ??
          DateTime.now(),
      result: ReviewResult.parse(json['result']),
    );
  }
}
