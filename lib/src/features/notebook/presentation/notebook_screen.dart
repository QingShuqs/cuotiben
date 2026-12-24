
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/data/services/pdf_export_service.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/capture_entry_sheet.dart';
import 'package:smart_wrong_notebook/src/features/notebook/presentation/widgets/folder_tree_panel.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/folder_picker_sheet.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/apple_action_sheet.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_surface.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/question_card.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/pdf_export_dialog.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/responsive_center.dart';

class NotebookScreen extends ConsumerStatefulWidget {
  const NotebookScreen({super.key});

  @override
  ConsumerState<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends ConsumerState<NotebookScreen> {
  final _searchController = TextEditingController();
  final PdfExportService _pdfExportService = PdfExportService();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  bool _selecting = false;
  final Set<String> _selectedIds = <String>{};
  bool _exporting = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCaptureSheet() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const CaptureEntrySheet(),
    );
  }

  void _exportSelected() {
    final questions =
        ref.read(filteredQuestionListProvider).valueOrNull ??
            const <QuestionRecord>[];
    final selected =
        questions.where((q) => _selectedIds.contains(q.id)).toList();
    _exportPdf(selected);
  }

  void _exitSelection() {
    setState(() {
      _selecting = false;
      _selectedIds.clear();
    });
  }

  Future<void> _exportPdf(List<QuestionRecord> questions) async {
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先选择要导出的错题')),
      );
      return;
    }
    // 仅导出已完成解析的题目
    final ready = questions
        .where((q) => q.contentStatus == ContentStatus.ready)
        .toList();
    if (ready.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('所选错题尚未解析完成，无法导出')),
      );
      return;
    }
    if (!mounted) return;
    final options = await showPdfExportOptionsDialog(
      context,
      questionCount: ready.length,
    );
    if (options == null || !mounted) return;

    final skipped = questions.length - ready.length;
    setState(() => _exporting = true);
    try {
      final answerImages = ref.read(answerImagesProvider);
      final path = await _pdfExportService.exportQuestions(
        ready,
        answerImages: options.content == PdfContentMode.questionOnly
            ? const <String, String>{}
            : answerImages,
        style: options.style,
        content: options.content,
        answerSpace: options.answerSpace,
        answerLayout: options.answerLayout,
      );
      if (!mounted) return;
      _exitSelection();
      if (skipped > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已跳过 $skipped 道未解析完成的错题')),
        );
      }
      await Share.shareXFiles(
        [XFile(path)],
        subject: '错题本PDF',
        text: '导出的 ${ready.length} 道错题',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _folderFilterLabel(
    List<QuestionFolder> folders,
    String? selectedFolder,
  ) {
    if (selectedFolder == null) return '📁 文件夹';
    if (selectedFolder == kUncategorizedFolder) return '📁 未分类';
    final chain = folderAncestors(folders, selectedFolder);
    if (chain.isEmpty) return '📁 文件夹';
    final String subjectPrefix = chain.first.subjectName.isEmpty
        ? ''
        : '${Subject.parse(chain.first.subjectName).label} / ';
    return '📁 $subjectPrefix${chain.map((f) => f.name).join(' / ')}';
  }

  String _moveLabel(FolderPickResult result) {
    if (result.folderId != null) return '已移动到文件夹';
    if (result.subject != null) return '已归到「${result.subject!.label}」';
    return '已移回未分类';
  }

  Future<void> _toggleFavorite(QuestionRecord q) async {
    try {
      await ref.read(questionRepositoryProvider).setFavorite(q.id, !q.isFavorite);
      invalidateQuestionList(ref);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('操作失败: $e')),
      );
    }
  }

  Future<void> _moveQuestionToFolder(QuestionRecord q) async {
    final result = await showFolderPickerSheet(
      context,
      ref,
      currentFolderId: q.folderId,
    );
    if (result == null || !mounted) return;
    await ref
        .read(questionRepositoryProvider)
        .setFolder(q.id, result.folderId, subject: result.subject);
    invalidateQuestionList(ref);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_moveLabel(result))),
    );
  }

  Future<void> _moveSelectedToFolder() async {
    final ids = _selectedIds.toList();
    if (ids.isEmpty) return;
    final result = await showFolderPickerSheet(
      context,
      ref,
      title: '移动 ${ids.length} 题到文件夹',
    );
    if (result == null || !mounted) return;
    await ref
        .read(questionRepositoryProvider)
        .setFolderBatch(ids, result.folderId, subject: result.subject);
    invalidateQuestionList(ref);
    if (!mounted) return;
    _exitSelection();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_moveLabel(result))),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, dynamic question) async {
    final bool ok = await showAppleConfirmDialog(
      context,
      title: '删除错题',
      message: '删除后无法恢复，确定要删除这道错题吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(questionRepositoryProvider).delete(question.id);
    invalidateQuestionList(ref);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final questionsAsync = ref.watch(filteredQuestionListProvider);
    final selectedSubject = ref.watch(selectedSubjectFilterProvider);
    final selectedMastery = ref.watch(selectedMasteryFilterProvider);
    final selectedCreatedToday = ref.watch(selectedCreatedTodayFilterProvider);
    final selectedReviewed = ref.watch(selectedReviewedFilterProvider);
    final selectedKnowledgePoint =
        ref.watch(selectedKnowledgePointFilterProvider);
    final answerImages = ref.watch(answerImagesProvider);
    final folders =
        ref.watch(folderListProvider).valueOrNull ?? const <QuestionFolder>[];
    final selectedFolder = ref.watch(selectedFolderFilterProvider);
    final favoritesOnly = ref.watch(favoritesOnlyFilterProvider);
    final sort = ref.watch(notebookSortProvider);
    final treeCollapsed = ref.watch(notebookTreeCollapsedProvider);
    final bool aiEnabled = ref.watch(aiEnabledProvider);

    Future<void> pickSort(BuildContext buttonContext) async {
      final RenderBox? box =
          buttonContext.findRenderObject() as RenderBox?;
      final Rect? anchor =
          box == null ? null : box.localToGlobal(Offset.zero) & box.size;
      final NotebookSort? picked = await showAppleMenu<NotebookSort>(
        context,
        title: '排序方式',
        anchor: anchor,
        actions: <AppleSheetAction<NotebookSort>>[
          for (final NotebookSort s in NotebookSort.values)
            AppleSheetAction<NotebookSort>(
              label: s.label,
              value: s,
              isSelected: s == sort,
            ),
        ],
      );
      if (picked != null) {
        ref.read(notebookSortProvider.notifier).state = picked;
      }
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 700;
        return Scaffold(
          key: _scaffoldKey,
          drawer: wide
              ? null
              : Drawer(
                  child: SafeArea(
                    child: FolderTreePanel(
                      onNodeSelected: () =>
                          _scaffoldKey.currentState?.closeDrawer(),
                    ),
                  ),
                ),
          appBar: AppBar(
            title: _selecting
                ? Text('已选 ${_selectedIds.length} 题')
                : const Text('错题本'),
            leading: _selecting
                ? IconButton(
                    icon: const Icon(CupertinoIcons.xmark),
                    onPressed: _exitSelection,
                  )
                : (wide
                    ? null
                    : IconButton(
                        icon: const Icon(CupertinoIcons.sidebar_left),
                        tooltip: '目录',
                        onPressed: () =>
                            _scaffoldKey.currentState?.openDrawer(),
                      )),
        actions: [
          if (_selecting) ...<Widget>[
            IconButton(
              icon: const Icon(CupertinoIcons.checkmark_circle),
              tooltip: '全选',
              onPressed: () {
                final questions =
                    ref.read(filteredQuestionListProvider).valueOrNull ??
                        const <QuestionRecord>[];
                setState(() {
                  if (_selectedIds.length == questions.length) {
                    _selectedIds.clear();
                  } else {
                    _selectedIds
                      ..clear()
                      ..addAll(questions.map((q) => q.id));
                  }
                });
              },
            ),
          ] else ...<Widget>[
            IconButton(
              icon: const Icon(CupertinoIcons.checkmark_circle),
              tooltip: '选择错题',
              onPressed: () => setState(() => _selecting = true),
            ),
            IconButton(
              icon: const Icon(CupertinoIcons.camera),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                useRootNavigator: true,
                builder: (_) => const CaptureEntrySheet(),
              ),
              tooltip: '添加错题',
            ),
            AppleMoreButton<String>(
              title: '错题本',
              actions: const <AppleSheetAction<String>>[
                AppleSheetAction<String>(
                  label: '导出错题本 PDF（当前筛选）',
                  value: 'export_all',
                ),
              ],
              onSelected: (String action) {
                if (action == 'export_all') {
                  final questions =
                      ref.read(filteredQuestionListProvider).valueOrNull ??
                          const <QuestionRecord>[];
                  _exportPdf(questions);
                }
              },
            ),
          ],
        ],
      ),
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (wide) ...<Widget>[
                if (treeCollapsed)
                  SizedBox(
                    width: 48,
                    child: Column(
                      children: <Widget>[
                        const SizedBox(height: 8),
                        IconButton(
                          icon: const Icon(CupertinoIcons.sidebar_left,
                              size: 22),
                          tooltip: '展开目录',
                          onPressed: () => ref
                              .read(notebookTreeCollapsedProvider.notifier)
                              .state = false,
                        ),
                      ],
                    ),
                  )
                else
                  SizedBox(
                    width: 236,
                    child: FolderTreePanel(
                      onCollapse: () => ref
                          .read(notebookTreeCollapsedProvider.notifier)
                          .state = true,
                    ),
                  ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: colorScheme.outlineVariant,
                ),
              ],
              Expanded(
                child: Column(
                  children: <Widget>[
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: '搜索错题',
                      prefixIcon: const Icon(CupertinoIcons.search, size: 20),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(CupertinoIcons.xmark_circle,
                                  size: 18),
                              onPressed: () {
                                _searchController.clear();
                                ref.read(searchQueryProvider.notifier).state =
                                    '';
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      filled: true,
                      fillColor: colorScheme.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            BorderSide(color: colorScheme.outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            BorderSide(color: colorScheme.outlineVariant),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                            color: Theme.of(context).colorScheme.primary,
                            width: 1.5),
                      ),
                    ),
                    onChanged: (v) {
                      ref.read(searchQueryProvider.notifier).state = v;
                      setState(() {});
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Builder(
                  builder: (BuildContext buttonContext) => InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => pickSort(buttonContext),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(CupertinoIcons.sort_down,
                              size: 16, color: colorScheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            sort.label,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(CupertinoIcons.chevron_down,
                              size: 12, color: colorScheme.onSurfaceVariant),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 当前生效的筛选条件（科目/文件夹/收藏由左侧目录树控制）
          if (selectedSubject != null ||
              selectedFolder != null ||
              favoritesOnly ||
              selectedCreatedToday ||
              selectedMastery != null ||
              selectedReviewed ||
              selectedKnowledgePoint != null)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: <Widget>[
                  if (selectedSubject != null) ...<Widget>[
                    _Chip(
                      label: '${selectedSubject.label} ✕',
                      selected: true,
                      onTap: () {
                        ref.read(selectedSubjectFilterProvider.notifier).state =
                            null;
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (selectedFolder != null) ...<Widget>[
                    _Chip(
                      label: '${_folderFilterLabel(folders, selectedFolder)} ✕',
                      selected: true,
                      onTap: () {
                        ref.read(selectedFolderFilterProvider.notifier).state =
                            null;
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (favoritesOnly) ...<Widget>[
                    _Chip(
                      label: '⭐ 收藏 ✕',
                      selected: true,
                      onTap: () {
                        ref.read(favoritesOnlyFilterProvider.notifier).state =
                            false;
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (selectedCreatedToday) ...<Widget>[
                    _Chip(
                      label: '今日新增 ✕',
                      selected: true,
                      onTap: () {
                        ref
                            .read(selectedCreatedTodayFilterProvider.notifier)
                            .state = false;
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (selectedMastery != null) ...<Widget>[
                    _Chip(
                      label: '${_masteryFilterLabel(selectedMastery)} ✕',
                      selected: true,
                      onTap: () {
                        ref.read(selectedMasteryFilterProvider.notifier).state =
                            null;
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (selectedReviewed) ...<Widget>[
                    _Chip(
                      label: '已复习过 ✕',
                      selected: true,
                      onTap: () {
                        ref.read(selectedReviewedFilterProvider.notifier).state =
                            false;
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (aiEnabled && selectedKnowledgePoint != null) ...<Widget>[
                    _Chip(
                      label: '📚 $selectedKnowledgePoint ✕',
                      selected: true,
                      onTap: () {
                        ref
                            .read(selectedKnowledgePointFilterProvider.notifier)
                            .state = null;
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 8),
          // List
          Expanded(
            child: questionsAsync.when(
              data: (questions) {
                if (questions.isEmpty) {
                  return AppEmptyState(
                    icon: CupertinoIcons.question,
                    title: '暂无错题',
                    message: '把做错的题拍下来，按科目归档，随时回看复盘',
                    action: FilledButton.icon(
                      onPressed: _openCaptureSheet,
                      icon: const Icon(CupertinoIcons.add_circled, size: 18),
                      label: const Text('拍照添加'),
                    ),
                  );
                }
                return Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 2, 24, 6),
                      child: Row(
                        children: <Widget>[
                          Text(
                            '共 ${questions.length} 题',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          Icon(CupertinoIcons.hand_draw,
                              size: 12,
                              color: colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.7)),
                          const SizedBox(width: 4),
                          Text(
                            '长按可多选',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () async {
                          ref.invalidate(questionListProvider);
                        },
                        child: ResponsiveCenter(
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(24, 4, 24, 108),
                            itemCount: questions.length,
                            itemBuilder: (context, index) {
                              final q = questions[index];
                              final selected = _selectedIds.contains(q.id);
                              return RepaintBoundary(
                                child: Dismissible(
                                  key: ValueKey<String>(q.id),
                                  direction: _selecting
                                      ? DismissDirection.none
                                      : DismissDirection.endToStart,
                                  confirmDismiss: (_) async {
                                    _confirmDelete(context, ref, q);
                                    return false;
                                  },
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 20),
                                    margin: const EdgeInsets.only(bottom: 12),
                                    decoration: BoxDecoration(
                                      color: context.isDarkMode
                                          ? Colors.red.withValues(alpha: 0.14)
                                          : Colors.red.shade50,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: const Icon(CupertinoIcons.trash,
                                        color: Colors.red),
                                  ),
                                  child: QuestionCard(
                                    question: q,
                                    selecting: _selecting,
                                    selected: selected,
                                    hasAnswer: answerImages.containsKey(q.id),
                                    reviewCount:
                                        q.reviewCount as int? ?? 0,
                                    batchLabel: _batchLabel(q),
                                    showAiTags: aiEnabled,
                                    onTap: () {
                                      if (_selecting) {
                                        setState(() {
                                          if (selected) {
                                            _selectedIds.remove(q.id);
                                          } else {
                                            _selectedIds.add(q.id);
                                          }
                                        });
                                        return;
                                      }
                                      ref
                                          .read(
                                              currentQuestionProvider.notifier)
                                          .state = q;
                                      context
                                          .push('/notebook/question/${q.id}');
                                    },
                                    onLongPress: () {
                                      if (!_selecting) {
                                        setState(() {
                                          _selecting = true;
                                          _selectedIds.add(q.id);
                                        });
                                      }
                                    },
                                    onTagTap: (kp) {
                                      ref
                                          .read(
                                              selectedKnowledgePointFilterProvider
                                                  .notifier)
                                          .state = kp;
                                    },
                                    trailing: _selecting
                                        ? Icon(
                                            CupertinoIcons.chevron_right,
                                            color: context.secondaryText
                                                .withValues(alpha: 0.65),
                                            size: 22,
                                          )
                                        : Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              IconButton(
                                                icon: Icon(
                                                  q.isFavorite == true
                                                      ? CupertinoIcons.star_fill
                                                      : CupertinoIcons.star,
                                                  size: 20,
                                                  color: q.isFavorite == true
                                                      ? AppPalette.star
                                                      : context.secondaryText,
                                                ),
                                                tooltip: q.isFavorite == true
                                                    ? '取消收藏'
                                                    : '收藏',
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                        minWidth: 42,
                                                        minHeight: 42),
                                                onPressed: () =>
                                                    _toggleFavorite(q),
                                              ),
                                              IconButton(
                                                icon: Icon(
                                                    CupertinoIcons.folder,
                                                    size: 20,
                                                    color: context
                                                        .secondaryText),
                                                tooltip: '移动到文件夹',
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                        minWidth: 42,
                                                        minHeight: 42),
                                                onPressed: () =>
                                                    _moveQuestionToFolder(q),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('加载失败: $e')),
            ),
          ),
          // 多选模式下的底部操作条：拇指可达，带文字标签
          if (_selecting)
            _SelectionActionBar(
              count: _selectedIds.length,
              exporting: _exporting,
              onMove: _selectedIds.isEmpty ? null : _moveSelectedToFolder,
              onExport: (_exporting || _selectedIds.isEmpty)
                  ? null
                  : _exportSelected,
            ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

String _masteryFilterLabel(MasteryLevel level) {
  return switch (level) {
    MasteryLevel.newQuestion => '新题',
    MasteryLevel.reviewing => '复习中',
    MasteryLevel.mastered => '已掌握',
  };
}

class _SelectionActionBar extends StatelessWidget {
  const _SelectionActionBar({
    required this.count,
    required this.exporting,
    required this.onMove,
    required this.onExport,
  });

  final int count;
  final bool exporting;
  final VoidCallback? onMove;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Container(
      // 悬浮胶囊导航占了底部空间：操作条抬高，别被盖住
      margin: const EdgeInsets.only(bottom: 84),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: context.hairline)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black
                .withValues(alpha: context.isDarkMode ? 0.30 : 0.06),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onMove,
                  icon: const Icon(CupertinoIcons.folder, size: 17),
                  label: const Text('移动到文件夹'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onExport,
                  icon: exporting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(CupertinoIcons.share, size: 17),
                  label: Text(exporting
                      ? '导出中...'
                      : (count > 0 ? '导出 PDF ($count)' : '导出 PDF')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = context.isDarkMode;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppPalette.tintOf(AppPalette.brand, isDark)
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: selected
              ? Border.all(
                  color: AppPalette.brand.withValues(alpha: isDark ? 0.45 : 0.28))
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected
                ? (isDark ? const Color(0xFFC7D2FE) : AppPalette.brandDeep)
                : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// 「来自同一拍照批次」这类补充说明，没有批次关系时返回 null。
String? _batchLabel(QuestionRecord question) {
  if (question.parentQuestionId == null && question.rootQuestionId == null) {
    return null;
  }
  final int? order = question.splitOrder;
  return order == null ? '来自同一拍照批次' : '来自同一拍照批次 · 第 $order 题';
}
