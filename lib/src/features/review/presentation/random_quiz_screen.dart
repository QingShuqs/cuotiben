import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/review/presentation/widgets/quiz_progress_header.dart';
import 'package:smart_wrong_notebook/src/features/review/presentation/widgets/quiz_question_card.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/folder_picker_sheet.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_surface.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/responsive_center.dart';

/// 随机抽题自测：从错题里随机抽 N 道，先自己看题，再点开模糊的答案对照。
class RandomQuizScreen extends ConsumerStatefulWidget {
  const RandomQuizScreen({super.key});

  @override
  ConsumerState<RandomQuizScreen> createState() => _RandomQuizScreenState();
}

class _RandomQuizScreenState extends ConsumerState<RandomQuizScreen> {
  static const List<int> _countOptions = <int>[5, 10, 20, 0]; // 0 表示全部

  int _count = 10;
  bool _onlyUnmastered = false;
  List<QuestionRecord>? _picked;
  int _index = 0;
  bool _revealed = false;

  /// 抽题范围：null = 全部错题；FolderPickResult(null) = 未分类；
  /// 否则为某个科目或某个文件夹（含子文件夹）。
  FolderPickResult? _scope;

  bool _inScope(QuestionRecord q, List<QuestionFolder> folders) {
    final FolderPickResult? scope = _scope;
    if (scope == null) return true;
    if (scope.folderId != null) {
      final Set<String> ids = folderSubtreeIds(folders, scope.folderId!);
      return q.folderId != null && ids.contains(q.folderId);
    }
    if (scope.subject != null) return q.subject == scope.subject;
    return (q.folderId ?? '').isEmpty;
  }

  String _scopeLabel(List<QuestionFolder> folders) {
    final FolderPickResult? scope = _scope;
    if (scope == null) return '全部错题';
    if (scope.folderId != null) {
      final chain = folderAncestors(folders, scope.folderId!);
      if (chain.isEmpty) return '已选文件夹';
      final String prefix = chain.first.subjectName.isEmpty
          ? ''
          : '${Subject.parse(chain.first.subjectName).label} / ';
      return '$prefix${chain.map((f) => f.name).join(' / ')}';
    }
    if (scope.subject != null) return scope.subject!.label;
    return '未分类';
  }

  Future<void> _pickScope() async {
    final FolderPickResult? result = await showFolderPickerSheet(
      context,
      ref,
      title: '选择抽题范围',
      currentFolderId: _scope == null
          ? '__none__'
          : (_scope!.folderId ??
              (_scope!.subject == null ? kUncategorizedFolder : '__none__')),
    );
    if (result == null || !mounted) return;
    setState(() => _scope = result);
  }

  /// 返回上一页；若是直接打开的（栈里没有上一页）就回首页，避免退到黑屏。
  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _start(List<QuestionRecord> all) {
    final List<QuestionFolder> folders =
        ref.read(folderListProvider).valueOrNull ??
            const <QuestionFolder>[];
    final List<QuestionRecord> pool = all
        .where((QuestionRecord q) =>
            q.contentStatus == ContentStatus.ready &&
            (!_onlyUnmastered || q.masteryLevel != MasteryLevel.mastered) &&
            _inScope(q, folders))
        .toList();
    if (pool.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('这个范围里没有可抽的题目，换个目录或先去添加错题吧')),
      );
      return;
    }
    final List<QuestionRecord> shuffled = List<QuestionRecord>.of(pool)
      ..shuffle(Random());
    final int n = _count == 0 ? shuffled.length : min(_count, shuffled.length);
    setState(() {
      _picked = shuffled.take(n).toList();
      _index = 0;
      _revealed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final questionsAsync = ref.watch(questionListProvider);
    final answerImages = ref.watch(answerImagesProvider);

    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('随机自测'),
          leading: IconButton(
            icon: const Icon(CupertinoIcons.chevron_left),
            onPressed: () => _back(context),
          ),
        ),
        body: questionsAsync.when(
          data: (List<QuestionRecord> all) {
            final List<QuestionRecord>? picked = _picked;
            if (picked == null) return _buildSetup(context, all);
            if (_index >= picked.length) return _buildSummary(context);
            final QuestionRecord q = picked[_index];
            return ResponsiveCenter(
              maxWidth: 880,
              child: Column(
                children: <Widget>[
                  QuizProgressHeader(
                    index: _index,
                    total: picked.length,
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
                        key: ValueKey<String>('quiz-${q.id}'),
                        question: q,
                        answerImagePath: answerImages[q.id],
                        revealed: _revealed,
                        onReveal: () => setState(() => _revealed = true),
                      ),
                    ),
                  ),
                  _buildBottomBar(picked.length),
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

  Widget _buildSetup(BuildContext context, List<QuestionRecord> all) {
    final List<QuestionFolder> folders =
        ref.watch(folderListProvider).valueOrNull ??
            const <QuestionFolder>[];
    final int available = all
        .where((QuestionRecord q) =>
            q.contentStatus == ContentStatus.ready &&
            (!_onlyUnmastered || q.masteryLevel != MasteryLevel.mastered) &&
            _inScope(q, folders))
        .length;
    final bool isDark = context.isDarkMode;

    return ResponsiveCenter(
      maxWidth: 760,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        children: <Widget>[
          const AppSectionTitle('抽题范围'),
          const SizedBox(height: AppSpace.md),
          AppCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            shadow: true,
            onTap: _pickScope,
            child: Row(
              children: <Widget>[
                AppIconBadge(
                  icon: _scope == null
                      ? CupertinoIcons.tray_fill
                      : CupertinoIcons.folder_fill,
                  color: _scope == null
                      ? context.secondaryText
                      : AppPalette.brand,
                  size: 38,
                  iconSize: 18,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _scopeLabel(folders),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: context.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '点按切换科目或文件夹',
                        style: TextStyle(
                            fontSize: 11, color: context.secondaryText),
                      ),
                    ],
                  ),
                ),
                if (_scope != null)
                  TextButton(
                    onPressed: () => setState(() => _scope = null),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('全部', style: TextStyle(fontSize: 13)),
                  ),
                Icon(CupertinoIcons.chevron_right,
                    size: 18,
                    color: context.secondaryText.withValues(alpha: 0.55)),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xl),
          const AppSectionTitle('抽多少道题？'),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _countOptions.map((int option) {
              final bool selected = _count == option;
              return ChoiceChip(
                label: Text(option == 0 ? '全部' : '$option 题'),
                selected: selected,
                onSelected: (_) => setState(() => _count = option),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpace.xl),
          AppCard(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            shadow: true,
            onTap: () => setState(() => _onlyUnmastered = !_onlyUnmastered),
            child: Row(
              children: <Widget>[
                const AppIconBadge(
                  icon: CupertinoIcons.flag_fill,
                  color: AppPalette.warning,
                  size: 38,
                  iconSize: 18,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '只抽还没掌握的题',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '跳过已掌握的题，专攻薄弱项',
                        style: TextStyle(
                            fontSize: 12, color: context.secondaryText),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _onlyUnmastered,
                  onChanged: (bool value) =>
                      setState(() => _onlyUnmastered = value),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppPalette.tintOf(AppPalette.brand, isDark),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: <Widget>[
                Icon(CupertinoIcons.info_circle_fill,
                    size: 17,
                    color: isDark
                        ? const Color(0xFFA5B4FC)
                        : AppPalette.brand),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '当前范围（${_scopeLabel(folders)}）可抽 $available 道题',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFFC7D2FE)
                          : AppPalette.brandDeep,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xl),
          FilledButton.icon(
            onPressed: available == 0 ? null : () => _start(all),
            icon: const Icon(CupertinoIcons.play_fill, size: 17),
            label: const Text('开始自测'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(int total) {
    final bool isLast = _index >= total - 1;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: Row(
          children: <Widget>[
            if (_index > 0) ...<Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _index--;
                    _revealed = false;
                  }),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                  ),
                  child: const Text('上一题'),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: () {
                  if (!_revealed) {
                    setState(() => _revealed = true);
                  } else if (isLast) {
                    setState(() => _index = total);
                  } else {
                    setState(() {
                      _index++;
                      _revealed = false;
                    });
                  }
                },
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(!_revealed ? '显示答案' : (isLast ? '完成' : '下一题')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary(BuildContext context) {
    final int total = _picked?.length ?? 0;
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
                        AppPalette.brand, context.isDarkMode),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(CupertinoIcons.checkmark_seal_fill,
                      size: 36, color: AppPalette.brand),
                ),
                const SizedBox(height: AppSpace.lg),
                Text(
                  '自测完成 · 共 $total 题',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: context.primaryText,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  '错题看多了就记住了',
                  style: TextStyle(fontSize: 13, color: context.secondaryText),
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
                        onPressed: () => setState(() {
                          _picked = null;
                          _index = 0;
                          _revealed = false;
                        }),
                        child: const Text('再来一组'),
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
}
