
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/common/widgets/stats_chart.dart';
import 'package:smart_wrong_notebook/src/data/services/question_analysis_coordinator.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/capture_entry_sheet.dart';
import 'package:smart_wrong_notebook/src/features/home/presentation/background_analysis_section.dart';
import 'package:smart_wrong_notebook/src/features/home/presentation/stats_extra_section.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/apple_action_sheet.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_surface.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/question_card.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/responsive_center.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questionsAsync = ref.watch(questionListProvider);
    final dueAsync = ref.watch(dueReviewProvider);
    final analysisTasksAsync = ref.watch(backgroundAnalysisTasksProvider);
    final logs =
        ref.watch(reviewLogListProvider).valueOrNull ?? const <ReviewLog>[];
    final bool aiEnabled = ref.watch(aiEnabledProvider);

    final DateTime now = DateTime.now();
    const List<String> weekdays = <String>['一', '二', '三', '四', '五', '六', '日'];
    final String dateLabel =
        '${now.month} 月 ${now.day} 日 · 周${weekdays[now.weekday - 1]}';

    // 今日已复习的题数（按题目去重）
    final Set<String> reviewedTodayIds = logs
        .where((ReviewLog l) =>
            l.reviewedAt.year == now.year &&
            l.reviewedAt.month == now.month &&
            l.reviewedAt.day == now.day)
        .map((ReviewLog l) => l.questionRecordId)
        .toSet();
    final int dueCount = dueAsync.valueOrNull?.length ?? 0;

    return SafeArea(
      child: ResponsiveCenter(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 108),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // 顶部标题
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'AI 错题本',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                          color: context.primaryText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: <Widget>[
                          Icon(CupertinoIcons.calendar,
                              size: 13, color: context.secondaryText),
                          const SizedBox(width: 5),
                          Text(
                            dateLabel,
                            style: TextStyle(
                              fontSize: 13,
                              color: context.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: context.brandGradient,
                    shape: BoxShape.circle,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: AppPalette.brand.withValues(alpha: 0.28),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(CupertinoIcons.book_fill,
                      size: 20, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 18),
            // 主操作卡：拍照录题 + 今日复习进度 + 快捷入口
            _HeroCard(
              dueCount: dueCount,
              dueLoaded: dueAsync.hasValue,
              todayDone: reviewedTodayIds.length,
              onCapture: () => _openCaptureSheet(context),
              onReview: () => context.push('/review'),
              onQuiz: () => context.push('/quiz'),
            ),
            if (aiEnabled)
              analysisTasksAsync.when(
                data: (tasks) {
                  if (tasks.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: AppSpace.lg),
                    child: BackgroundAnalysisSection(
                      tasks: tasks,
                      onOpenResult: (task) {
                        final result = task.resultQuestion;
                        if (result == null) return;
                        ref.read(currentQuestionProvider.notifier).state =
                            result;
                        context.push('/analysis/result');
                      },
                      onRetry: (task) {
                        _retryTask(context, ref, task);
                      },
                      onDelete: (task) => _deleteTask(context, ref, task),
                    ),
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              ),
            const SizedBox(height: AppSpace.xl),
            // 最近新增：先看到"我的错题"，再看统计
            Row(
              children: <Widget>[
                Expanded(
                  child: Text('最近新增',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () => context.go('/notebook'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Text('查看全部',
                          style: TextStyle(fontSize: 13)),
                      const SizedBox(width: 2),
                      Icon(CupertinoIcons.chevron_right,
                          size: 12, color: context.colors.primary),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            questionsAsync.when(
              data: (questions) => _RecentList(
                questions: questions.take(4).toList(),
                ref: ref,
                showAi: aiEnabled,
                onAdd: () => _openCaptureSheet(context),
              ),
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text('加载失败: $e'),
            ),
            const SizedBox(height: AppSpace.xl),
            Text('学习统计', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpace.md),
            RepaintBoundary(
              child: questionsAsync.when(
                data: (questions) => _buildStatsSection(context, ref, questions),
                loading: () => const _StatsGridSkeleton(),
                error: (e, _) => Text('加载失败: $e'),
              ),
            ),
            questionsAsync.when(
              data: (questions) => Padding(
                padding: const EdgeInsets.only(top: AppSpace.lg),
                child: StatsExtraSection(questions: questions, logs: logs),
              ),
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
          ],
          ),
        ),
      ),
    );
  }

  void _openCaptureSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const CaptureEntrySheet(),
    );
  }

  Future<void> _retryTask(
    BuildContext context,
    WidgetRef ref,
    QuestionAnalysisTaskSnapshot task,
  ) async {
    try {
      await ref
          .read(scanTaskLifecycleServiceProvider)
          .prepareRetry(task.sourceQuestion);
      ref.read(currentQuestionProvider.notifier).state = task.sourceQuestion;
      if (context.mounted) context.push('/analysis/loading');
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('重新排队失败：$error')),
      );
    }
  }

  Future<void> _deleteTask(
    BuildContext context,
    WidgetRef ref,
    QuestionAnalysisTaskSnapshot task,
  ) async {
    final bool confirmed = await showAppleConfirmDialog(
      context,
      title: '删除扫题任务',
      message: '确定删除这次扫题及其解析结果吗？此操作不可恢复。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref
          .read(scanTaskLifecycleServiceProvider)
          .discard(task.sourceQuestion);
      ref.invalidate(scanTaskCountProvider);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('删除失败：$error')),
      );
    }
  }

  Widget _buildStatsSection(
    BuildContext context,
    WidgetRef ref,
    List<QuestionRecord> questions,
  ) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final int total = questions.length;
    final int mastered =
        questions.where((q) => q.masteryLevel == MasteryLevel.mastered).length;
    final int pending = total - mastered;
    final DateTime now = DateTime.now();
    final int todayNew = questions.where((q) {
      final DateTime createdAt = q.createdAt;
      return createdAt.year == now.year &&
          createdAt.month == now.month &&
          createdAt.day == now.day;
    }).length;
    final int reviewedQuestions =
        questions.where((q) => q.reviewCount > 0).length;
    final int totalReviews =
        questions.fold<int>(0, (int sum, QuestionRecord q) => sum + q.reviewCount);
    final double progress = total == 0 ? 0.0 : mastered / total;
    final int percent = (progress * 100).round();

    return Column(
      children: <Widget>[
        StatsGrid(
          total: total,
          todayNew: todayNew,
          reviewedQuestions: reviewedQuestions,
          totalReviews: totalReviews,
          onTotalTap: () => _openNotebook(context, ref),
          onTodayNewTap: () => _openNotebook(
            context,
            ref,
            createdToday: true,
          ),
          onReviewedTap: () => _openNotebook(
            context,
            ref,
            reviewed: true,
          ),
          onReviewsTap: () => _openNotebook(context, ref),
        ),
        if (total > 0) ...<Widget>[
          const SizedBox(height: AppSpace.lg),
          AppCard(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              const Icon(CupertinoIcons.chart_bar_alt_fill,
                                  size: 15, color: AppPalette.brand),
                              const SizedBox(width: 6),
                              Text(
                                '掌握进度',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: context.secondaryText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '$mastered / $total 已掌握',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '$percent%',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.md),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: progress),
                    duration: AppMotion.normal,
                    curve: Curves.easeOutCubic,
                    builder: (_, double value, __) => LinearProgressIndicator(
                      value: value,
                      minHeight: 10,
                      backgroundColor: context.softFill,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    _LegendPill(
                      color: AppPalette.success,
                      label: '已掌握 $mastered',
                    ),
                    const SizedBox(width: 8),
                    _LegendPill(
                      color: AppPalette.warning,
                      label: '待复习 $pending',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  void _openNotebook(
    BuildContext context,
    WidgetRef ref, {
    MasteryLevel? masteryLevel,
    bool createdToday = false,
    bool reviewed = false,
  }) {
    ref.read(selectedSubjectFilterProvider.notifier).state = null;
    ref.read(selectedMasteryFilterProvider.notifier).state = masteryLevel;
    ref.read(selectedCreatedTodayFilterProvider.notifier).state = createdToday;
    ref.read(selectedReviewedFilterProvider.notifier).state = reviewed;
    ref.read(selectedKnowledgePointFilterProvider.notifier).state = null;
    ref.read(selectedTagsFilterProvider.notifier).state = const <String>[];
    ref.read(searchQueryProvider.notifier).state = '';
    ref.read(selectedFolderFilterProvider.notifier).state = null;
    ref.read(favoritesOnlyFilterProvider.notifier).state = false;
    ref.read(notebookSortProvider.notifier).state = NotebookSort.newest;
    context.go('/notebook');
  }
}

/// 首页主卡：拍照录题（主 CTA）+ 今日复习进度 + 每日复习 / 随机自测。
class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.dueCount,
    required this.dueLoaded,
    required this.todayDone,
    required this.onCapture,
    required this.onReview,
    required this.onQuiz,
  });

  final int dueCount;
  final bool dueLoaded;
  final int todayDone;
  final VoidCallback onCapture;
  final VoidCallback onReview;
  final VoidCallback onQuiz;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: context.brandGradient,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppPalette.brand.withValues(alpha: 0.30),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Stack(
          children: <Widget>[
            // 背景装饰圆，增加层次
            const Positioned(
              right: -46,
              top: -56,
              child: _GlowCircle(size: 170, opacity: 0.10),
            ),
            const Positioned(
              right: 56,
              bottom: -70,
              child: _GlowCircle(size: 140, opacity: 0.07),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '开始拍错题',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white70,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              '拍一下，自动识别整理',
                              style: TextStyle(
                                fontSize: 21,
                                letterSpacing: -0.2,
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14)),
                        ),
                        child: const Icon(CupertinoIcons.camera_fill,
                            color: Colors.white, size: 24),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: onCapture,
                    icon: const Icon(CupertinoIcons.camera, size: 20),
                    label: const Text('拍照录题'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppPalette.brandDeep,
                      minimumSize: const Size(double.infinity, 50),
                      textStyle: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                  ),
                  if (dueLoaded) ...<Widget>[
                    const SizedBox(height: 14),
                    _ReviewProgressStrip(
                      dueCount: dueCount,
                      todayDone: todayDone,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _HeroQuickAction(
                          icon: CupertinoIcons.refresh,
                          label: '每日复习',
                          badge: dueCount == 0 ? null : '$dueCount',
                          onTap: onReview,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _HeroQuickAction(
                          icon: CupertinoIcons.shuffle,
                          label: '随机自测',
                          onTap: onQuiz,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: opacity),
        shape: BoxShape.circle,
      ),
    );
  }
}

/// 今日复习进度：已复习 / (已复习 + 待复习)，让首页一眼看出"今天还差多少"。
class _ReviewProgressStrip extends StatelessWidget {
  const _ReviewProgressStrip({
    required this.dueCount,
    required this.todayDone,
  });

  final int dueCount;
  final int todayDone;

  @override
  Widget build(BuildContext context) {
    final int goal = dueCount + todayDone;
    if (goal == 0) {
      return Row(
        children: <Widget>[
          const Icon(CupertinoIcons.checkmark_seal_fill,
              size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            '今日待复习已清空，可以拍新题或随机自测',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.92),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }
    final double ratio = (todayDone / goal).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              '今日进度',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.82),
              ),
            ),
            const Spacer(),
            Text(
              '已复习 $todayDone / $goal 题',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: ratio),
            duration: AppMotion.normal,
            curve: Curves.easeOutCubic,
            builder: (_, double value, __) => LinearProgressIndicator(
              value: value,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.22),
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}

class _LegendPill extends StatelessWidget {
  const _LegendPill({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppPalette.tintOf(color, context.isDarkMode),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: context.isDarkMode ? color : color,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsGridSkeleton extends StatelessWidget {
  const _StatsGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: _StatCardSkeleton()),
            SizedBox(width: 12, height: 82),
            Expanded(child: _StatCardSkeleton()),
          ],
        ),
        SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(child: _StatCardSkeleton()),
            SizedBox(width: 12, height: 82),
            Expanded(child: _StatCardSkeleton()),
          ],
        ),
      ],
    );
  }
}

class _StatCardSkeleton extends StatelessWidget {
  const _StatCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 82,
      decoration: BoxDecoration(
        color: context.softFill,
        borderRadius: BorderRadius.circular(16),
      ),
    );
  }
}

class _RecentList extends StatelessWidget {
  const _RecentList({
    required this.questions,
    required this.ref,
    this.showAi = true,
    required this.onAdd,
  });

  final List<QuestionRecord> questions;
  final WidgetRef ref;
  final bool showAi;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    if (questions.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: <Widget>[
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppPalette.tintOf(AppPalette.brand, context.isDarkMode),
                shape: BoxShape.circle,
              ),
              child: const Icon(CupertinoIcons.camera,
                  size: 26, color: AppPalette.brand),
            ),
            const SizedBox(height: 14),
            Text(
              '还没有错题',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.primaryText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '拍下第一道错题，自动识别并按科目整理',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: context.secondaryText),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(CupertinoIcons.camera, size: 18),
              label: const Text('拍照添加'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(150, 44),
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      children: List<Widget>.generate(questions.length, (int index) {
        final QuestionRecord q = questions[index];
        return QuestionCard(
          key: ValueKey<String>(q.id),
          question: q,
          dense: true,
          showAiTags: showAi,
          onTap: () {
            ref.read(currentQuestionProvider.notifier).state = q;
            context.push('/notebook/question/${q.id}');
          },
        );
      }),
    );
  }
}

class _HeroQuickAction extends StatelessWidget {
  const _HeroQuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 17, color: Colors.white),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            if (badge != null) ...<Widget>[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badge!,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.brandDeep,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
