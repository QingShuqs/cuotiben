import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';
import 'package:smart_wrong_notebook/src/features/review/presentation/widgets/quiz_progress_header.dart';
import 'package:smart_wrong_notebook/src/features/review/presentation/widgets/quiz_question_card.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_surface.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/responsive_center.dart';

/// 每日复习队列：按「遗忘 > 模糊 > 新题」的顺序逐题过，看完答案记一条复习。
class ReviewQueueScreen extends ConsumerStatefulWidget {
  const ReviewQueueScreen({super.key});

  @override
  ConsumerState<ReviewQueueScreen> createState() => _ReviewQueueScreenState();
}

class _ReviewQueueScreenState extends ConsumerState<ReviewQueueScreen> {
  List<QuestionRecord>? _queue;
  int _index = 0;
  bool _revealed = false;
  bool _busy = false;
  int _forgot = 0;
  int _vague = 0;
  int _familiar = 0;

  /// 返回上一页；若是直接打开的（栈里没有上一页）就回首页，避免退到黑屏。
  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _restart() {
    setState(() {
      _queue = null;
      _index = 0;
      _revealed = false;
      _forgot = 0;
      _vague = 0;
      _familiar = 0;
    });
  }

  Future<void> _record(ReviewResult result) async {
    if (_busy || _queue == null) return;
    final QuestionRecord q = _queue![_index];
    setState(() => _busy = true);
    try {
      await ref.read(reviewLogServiceProvider).record(q.id, result);
      if (!mounted) return;
      invalidateQuestionList(ref);
      setState(() {
        if (result == ReviewResult.forgot) {
          _forgot++;
        } else if (result == ReviewResult.vague) {
          _vague++;
        } else {
          _familiar++;
        }
        _index++;
        _revealed = false;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('记录失败：$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dueAsync = ref.watch(dueReviewProvider);
    final answerImages = ref.watch(answerImagesProvider);

    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('每日复习'),
          leading: IconButton(
            icon: const Icon(CupertinoIcons.chevron_left),
            onPressed: () => _back(context),
          ),
        ),
        body: dueAsync.when(
          data: (List<QuestionRecord> due) {
            _queue ??= List<QuestionRecord>.of(due);
            final List<QuestionRecord> queue = _queue!;
            if (queue.isEmpty) return _buildEmpty(context);
            if (_index >= queue.length) return _buildSummary(context);
            final QuestionRecord q = queue[_index];
            return ResponsiveCenter(
              maxWidth: 880,
              child: Column(
                children: <Widget>[
                  QuizProgressHeader(
                    index: _index,
                    total: queue.length,
                    subjectLabel: q.subject.label,
                    subjectColor: q.subject.color,
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: AppMotion.normal,
                      switchInCurve: AppMotion.curve,
                      switchOutCurve: AppMotion.curve,
                      transitionBuilder:
                          (Widget child, Animation<double> animation) {
                        final Animation<Offset> offset = Tween<Offset>(
                          begin: const Offset(0.04, 0),
                          end: Offset.zero,
                        ).animate(animation);
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                              position: offset, child: child),
                        );
                      },
                      child: QuizQuestionCard(
                        key: ValueKey<String>('review-${q.id}'),
                        question: q,
                        answerImagePath: answerImages[q.id],
                        revealed: _revealed,
                        onReveal: () => setState(() => _revealed = true),
                      ),
                    ),
                  ),
                  _buildBottomBar(context),
                ],
              ),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('加载失败：$e')),
        ),
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    if (!_revealed) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => setState(() => _revealed = true),
              icon: const Icon(CupertinoIcons.eye, size: 18),
              label: const Text('显示答案'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: Row(
          children: <Widget>[
            Expanded(
              child: _resultButton(
                context,
                '忘记',
                AppPalette.danger,
                () => _record(ReviewResult.forgot),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _resultButton(
                context,
                '模糊',
                AppPalette.warning,
                () => _record(ReviewResult.vague),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _resultButton(
                context,
                '熟练',
                AppPalette.success,
                () => _record(ReviewResult.familiar),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resultButton(
      BuildContext context, String label, Color color, VoidCallback onTap) {
    final bool isDark = context.isDarkMode;
    final Color fg =
        isDark ? Color.lerp(color, Colors.white, 0.35) ?? color : color;
    return FilledButton(
      onPressed: _busy ? null : onTap,
      style: FilledButton.styleFrom(
        backgroundColor: color.withValues(alpha: isDark ? 0.20 : 0.10),
        foregroundColor: fg,
        disabledBackgroundColor:
            color.withValues(alpha: isDark ? 0.10 : 0.05),
        elevation: 0,
        minimumSize: const Size(0, 50),
        side: BorderSide(color: color.withValues(alpha: isDark ? 0.40 : 0.25)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Text(label),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            shadow: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: AppPalette.tintOf(
                        AppPalette.success, context.isDarkMode),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(CupertinoIcons.checkmark_seal_fill,
                      size: 36, color: AppPalette.success),
                ),
                const SizedBox(height: AppSpace.lg),
                Text(
                  '今天没有待复习的错题',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: context.primaryText,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  '新题和还没掌握的题会出现在这里',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: context.secondaryText),
                ),
                const SizedBox(height: AppSpace.xl),
                OutlinedButton(
                  onPressed: () => _back(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(140, 46),
                  ),
                  child: const Text('返回'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummary(BuildContext context) {
    final int total = _forgot + _vague + _familiar;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            shadow: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: AppPalette.tintOf(
                        AppPalette.brand, context.isDarkMode),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(CupertinoIcons.checkmark_seal_fill,
                      size: 36, color: AppPalette.brand),
                ),
                const SizedBox(height: AppSpace.lg),
                Text(
                  '本次复习完成 $total 题',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: context.primaryText,
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _summaryChip('忘记', _forgot, AppPalette.danger),
                    const SizedBox(width: 8),
                    _summaryChip('模糊', _vague, AppPalette.warning),
                    const SizedBox(width: 8),
                    _summaryChip('熟练', _familiar, AppPalette.success),
                  ],
                ),
                const SizedBox(height: AppSpace.xl),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _back(context),
                        child: const Text('返回'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _restart,
                        child: const Text('再来一轮'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _summaryChip(String label, int count, Color color) {
    final bool isDark = context.isDarkMode;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        '$label $count',
        style: TextStyle(
          fontSize: 13,
          color: isDark ? Color.lerp(color, Colors.white, 0.3) : color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
