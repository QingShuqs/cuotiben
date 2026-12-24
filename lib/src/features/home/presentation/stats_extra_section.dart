import 'package:flutter/material.dart';
import 'package:smart_wrong_notebook/src/common/widgets/stats_chart.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';

/// 首页统计增强：掌握度分布、科目分布、近 7 天复习趋势 + 连续学习天数。
class StatsExtraSection extends StatelessWidget {
  const StatsExtraSection({
    super.key,
    required this.questions,
    required this.logs,
  });

  final List<QuestionRecord> questions;
  final List<ReviewLog> logs;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final int total = questions.length;
    if (total == 0) return const SizedBox.shrink();

    final int mastered =
        questions.where((QuestionRecord q) => q.masteryLevel == MasteryLevel.mastered).length;
    final int reviewing =
        questions.where((QuestionRecord q) => q.masteryLevel == MasteryLevel.reviewing).length;
    final int newQ = total - mastered - reviewing;

    // 科目分布
    final Map<String, int> subjectCounts = <String, int>{};
    for (final QuestionRecord q in questions) {
      subjectCounts[q.subject.label] = (subjectCounts[q.subject.label] ?? 0) + 1;
    }
    final List<MapEntry<String, int>> subjectEntries = subjectCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final int subjectMax = subjectEntries.isEmpty ? 1 : subjectEntries.first.value;

    // 近 7 天复习次数
    final DateTime today = DateTime.now();
    final DateTime todayDate = DateTime(today.year, today.month, today.day);
    final List<DateTime> days = List<DateTime>.generate(
      7,
      (int i) => todayDate.subtract(Duration(days: 6 - i)),
    );
    final Map<DateTime, int> dayCounts = <DateTime, int>{
      for (final DateTime d in days) d: 0,
    };
    for (final ReviewLog log in logs) {
      final DateTime d = DateTime(
          log.reviewedAt.year, log.reviewedAt.month, log.reviewedAt.day);
      if (dayCounts.containsKey(d)) {
        dayCounts[d] = dayCounts[d]! + 1;
      }
    }
    final int maxDay = dayCounts.values.fold<int>(0, (int a, int b) => a > b ? a : b);
    final int weekTotal = dayCounts.values.fold<int>(0, (int a, int b) => a + b);
    final int streak = _streakDays(logs, todayDate);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _hairline(context)),
            boxShadow: _panelShadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _sectionTitle(context, '掌握度分布'),
              const SizedBox(height: 8),
              StatsBarChart(
                total: total,
                mastered: mastered,
                reviewing: reviewing,
                newQ: newQ,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _hairline(context)),
            boxShadow: _panelShadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _sectionTitle(context, '科目分布'),
              const SizedBox(height: 12),
              ...subjectEntries.take(6).map((MapEntry<String, int> entry) {
                final double ratio = entry.value / subjectMax;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 56,
                        child: Text(
                          entry.key,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 8,
                            backgroundColor: colorScheme.surfaceContainerHighest,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 32,
                        child: Text(
                          '${entry.value}',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _hairline(context)),
            boxShadow: _panelShadow(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  _sectionTitle(context, '最近 7 天复习'),
                  const Spacer(),
                  Text(
                    '连续 $streak 天',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 90,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    for (final DateTime day in days)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: <Widget>[
                              Text(
                                dayCounts[day] == 0 ? '' : '${dayCounts[day]}',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Container(
                                height: maxDay == 0
                                    ? 4
                                    : 8 + 56 * (dayCounts[day]! / maxDay),
                                decoration: BoxDecoration(
                                  color: dayCounts[day] == 0
                                      ? colorScheme.surfaceContainerHighest
                                      : colorScheme.primary,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${day.month}/${day.day}',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '本周共复习 $weekTotal 次',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    );
  }

  static Color _hairline(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF232B45)
          : const Color(0xFFE7EAF2);

  static List<BoxShadow> _panelShadow(BuildContext context) => <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(
              alpha:
                  Theme.of(context).brightness == Brightness.dark ? 0.2 : 0.035),
          blurRadius: 14,
          offset: const Offset(0, 5),
        ),
      ];

  /// 连续学习天数：今天有记录从今天往前数；今天没有则从昨天往前数。
  int _streakDays(List<ReviewLog> logs, DateTime today) {
    if (logs.isEmpty) return 0;
    final Set<DateTime> days = logs
        .map((ReviewLog l) =>
            DateTime(l.reviewedAt.year, l.reviewedAt.month, l.reviewedAt.day))
        .toSet();
    DateTime cursor = today;
    if (!days.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!days.contains(cursor)) return 0;
    }
    int streak = 0;
    while (days.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }
}
