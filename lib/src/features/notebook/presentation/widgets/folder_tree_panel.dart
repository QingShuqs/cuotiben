import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/category_dialogs.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/folder_picker_sheet.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/apple_action_sheet.dart';

/// 错题本左侧目录树：全部 / 收藏 / 未分类 + 科目 → 文件夹 → 子文件夹。
///
/// 顶部唯一的「+」用来添加科目；长按科目或文件夹可新建子文件夹、
/// 移动整个文件夹、重命名或删除。
class FolderTreePanel extends ConsumerStatefulWidget {
  const FolderTreePanel({super.key, this.onNodeSelected, this.onCollapse});

  /// 选中节点后的回调（窄屏抽屉里用来关闭抽屉）。
  final VoidCallback? onNodeSelected;

  /// 宽屏侧栏的「收起目录」回调；为空时不显示收起按钮。
  final VoidCallback? onCollapse;

  @override
  ConsumerState<FolderTreePanel> createState() => _FolderTreePanelState();
}

class _FolderTreePanelState extends ConsumerState<FolderTreePanel> {
  final Set<String> _expandedSubjects = <String>{};
  final Set<String> _expandedFolders = <String>{};
  bool _initialized = false;

  void _initExpanded(List<Subject> subjects, List<QuestionFolder> folders) {
    if (_initialized) return;
    _initialized = true;
    for (final QuestionFolder f in folders) {
      _expandedFolders.add(f.id);
    }
    for (final Subject s in subjects) {
      final bool hasFolders = folders.any((f) => f.subjectName == s.name);
      if (hasFolders) _expandedSubjects.add(s.name);
    }
  }

  void _select({
    String? subjectName,
    String? folderId,
    bool favoritesOnly = false,
  }) {
    ref.read(selectedSubjectFilterProvider.notifier).state =
        subjectName == null ? null : Subject.parse(subjectName);
    ref.read(selectedFolderFilterProvider.notifier).state = folderId;
    ref.read(favoritesOnlyFilterProvider.notifier).state = favoritesOnly;
    widget.onNodeSelected?.call();
  }

  Future<void> _addSubject() async {
    final Subject? added = await createSubjectDialog(context, ref);
    if (added != null && mounted) {
      setState(() => _expandedSubjects.add(added.name));
    }
  }

  Future<void> _addFolder({String? parentId, required String subjectName}) async {
    final QuestionFolder? created = await createFolderDialog(
      context,
      ref,
      parentId: parentId,
      subjectName: subjectName,
    );
    if (created != null && mounted) {
      setState(() {
        _expandedSubjects.add(subjectName);
        if (parentId != null) _expandedFolders.add(parentId);
      });
    }
  }

  Future<void> _renameFolder(QuestionFolder folder) async {
    final String? name = await showAppleInputDialog(
      context,
      title: '重命名文件夹',
      initialValue: folder.name,
    );
    if (name == null || name.isEmpty) return;
    await ref.read(folderRepositoryProvider).rename(folder.id, name);
    invalidateQuestionList(ref);
  }

  Future<void> _deleteFolder(QuestionFolder folder) async {
    final List<QuestionFolder> folders =
        ref.read(folderListProvider).valueOrNull ?? const <QuestionFolder>[];
    final List<QuestionRecord> questions =
        ref.read(questionListProvider).valueOrNull ?? const <QuestionRecord>[];
    final Set<String> ids = folderSubtreeIds(folders, folder.id);
    final int count = questions
        .where((QuestionRecord q) =>
            q.folderId != null && ids.contains(q.folderId))
        .length;
    final bool confirmed = await showAppleConfirmDialog(
      context,
      title: '删除文件夹',
      message: ids.length > 1
          ? '删除「${folder.name}」会同时删除它的 ${ids.length - 1} 个子文件夹，里面的 $count 道题会回到「未分类」，题目本身不会删除。'
          : '删除「${folder.name}」后，里面的 $count 道题会回到「未分类」，不会被删除。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    await ref.read(folderRepositoryProvider).delete(folder.id);
    invalidateQuestionList(ref);
  }

  /// 移动整个文件夹（连同子文件夹和里面的题目）到另一个科目或文件夹下。
  Future<void> _moveFolder(QuestionFolder folder) async {
    final FolderPickResult? result = await showFolderPickerSheet(
      context,
      ref,
      title: '移动「${folder.name}」到',
      currentFolderId: '__none__',
    );
    if (result == null || !mounted) return;
    final List<QuestionFolder> folders =
        ref.read(folderListProvider).valueOrNull ?? const <QuestionFolder>[];
    final Set<String> subtree = folderSubtreeIds(folders, folder.id);
    if (result.folderId == null && result.subject == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请选择目标科目或文件夹')),
      );
      return;
    }
    if (result.folderId != null && subtree.contains(result.folderId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('不能移动到它自己或子文件夹里')),
      );
      return;
    }
    final String subjectName = result.subject?.name ?? folder.subjectName;
    await ref.read(folderRepositoryProvider).move(
          folder.id,
          parentId: result.folderId,
          subjectName: subjectName,
        );
    invalidateQuestionList(ref);
    if (!mounted) return;
    setState(() {
      _expandedSubjects.add(subjectName);
      if (result.folderId != null) _expandedFolders.add(result.folderId!);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已移动「${folder.name}」')),
    );
  }

  Future<void> _showSubjectMenu(Subject subject, Rect anchor) async {
    final String? action = await showAppleMenu<String>(
      context,
      title: subject.label,
      anchor: anchor,
      actions: const <AppleSheetAction<String>>[
        AppleSheetAction<String>(label: '新建文件夹', value: 'add_folder'),
        AppleSheetAction<String>(label: '重命名科目', value: 'rename'),
      ],
    );
    if (action == null || !mounted) return;
    if (action == 'add_folder') {
      await _addFolder(subjectName: subject.name);
    } else if (action == 'rename') {
      final String? newLabel = await showAppleInputDialog(
        context,
        title: '重命名科目',
        initialValue: subject.label,
        maxLength: 12,
      );
      if (newLabel == null || newLabel.isEmpty) return;
      await SubjectRegistry.rename(subject.name, newLabel);
      invalidateQuestionList(ref);
    }
  }

  Future<void> _showFolderMenu(QuestionFolder folder, Rect anchor) async {
    final String? action = await showAppleMenu<String>(
      context,
      title: folder.name,
      anchor: anchor,
      actions: const <AppleSheetAction<String>>[
        AppleSheetAction<String>(label: '新建子文件夹', value: 'add_child'),
        AppleSheetAction<String>(label: '移动文件夹…', value: 'move'),
        AppleSheetAction<String>(label: '重命名', value: 'rename'),
        AppleSheetAction<String>(
          label: '删除',
          value: 'delete',
          isDestructive: true,
        ),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'add_child':
        await _addFolder(parentId: folder.id, subjectName: folder.subjectName);
      case 'move':
        await _moveFolder(folder);
      case 'rename':
        await _renameFolder(folder);
      case 'delete':
        await _deleteFolder(folder);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final List<QuestionRecord> questions =
        ref.watch(questionListProvider).valueOrNull ??
            const <QuestionRecord>[];
    final List<QuestionFolder> folders =
        ref.watch(folderListProvider).valueOrNull ??
            const <QuestionFolder>[];
    final Subject? selectedSubject = ref.watch(selectedSubjectFilterProvider);
    final String? selectedFolder = ref.watch(selectedFolderFilterProvider);
    final bool favoritesOnly = ref.watch(favoritesOnlyFilterProvider);

    final List<Subject> subjects = Subject.selectableValues;
    _initExpanded(subjects, folders);

    int countInFolder(String folderId) {
      final Set<String> ids = folderSubtreeIds(folders, folderId);
      return questions
          .where((QuestionRecord q) =>
              q.folderId != null && ids.contains(q.folderId))
          .length;
    }

    final Set<String> knownSubjectNames =
        subjects.map((Subject s) => s.name).toSet();
    final List<QuestionFolder> orphanFolders = folders
        .where((QuestionFolder f) =>
            f.parentId == null && !knownSubjectNames.contains(f.subjectName))
        .toList();

    final bool allSelected = selectedSubject == null &&
        selectedFolder == null &&
        !favoritesOnly;

    return Material(
      // 侧栏沿用页面底色，不再是一整块突兀的白色，和上下栏融为一体
      color: Colors.transparent,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          6,
          8,
          6,
          widget.onNodeSelected != null ? 104 : 10,
        ),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 2, 2),
            child: Row(
              children: <Widget>[
                Text(
                  '目录',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(CupertinoIcons.add, size: 18),
                  tooltip: '添加科目',
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 40, minHeight: 40),
                  onPressed: _addSubject,
                ),
                if (widget.onCollapse != null)
                  IconButton(
                    icon: const Icon(CupertinoIcons.sidebar_left, size: 18),
                    tooltip: '收起目录',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 40, minHeight: 40),
                    onPressed: widget.onCollapse,
                  )
                else
                  const SizedBox(width: 6),
              ],
            ),
          ),
          _TreeRow(
            icon: CupertinoIcons.tray_full,
            label: '全部错题',
            count: questions.length,
            selected: allSelected,
            onTap: () => _select(),
          ),
          _TreeRow(
            icon: CupertinoIcons.star_fill,
            iconColor: const Color(0xFFF59E0B),
            label: '收藏',
            count: questions.where((QuestionRecord q) => q.isFavorite).length,
            selected: favoritesOnly,
            onTap: () => _select(favoritesOnly: true),
          ),
          _TreeRow(
            icon: CupertinoIcons.tray,
            label: '未分类',
            count: questions
                .where((QuestionRecord q) => (q.folderId ?? '').isEmpty)
                .length,
            selected: selectedFolder == kUncategorizedFolder,
            onTap: () => _select(folderId: kUncategorizedFolder),
          ),
          Divider(height: 12, color: colorScheme.outlineVariant),
          ...subjects.map((Subject subject) {
            final bool expanded = _expandedSubjects.contains(subject.name);
            final List<QuestionFolder> topFolders = folderChildren(
              folders,
              null,
              subjectName: subject.name,
            );
            final int count = questions
                .where((QuestionRecord q) => q.subject == subject)
                .length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _TreeRow(
                  icon: subject.icon,
                  iconColor: subject.color,
                  label: subject.label,
                  count: count,
                  selected: selectedSubject == subject && selectedFolder == null,
                  expandable: topFolders.isNotEmpty,
                  expanded: expanded,
                  onToggle: () {
                    setState(() {
                      if (!_expandedSubjects.remove(subject.name)) {
                        _expandedSubjects.add(subject.name);
                      }
                    });
                  },
                  onLongPress: (Rect anchor) =>
                      _showSubjectMenu(subject, anchor),
                  onTap: () => _select(subjectName: subject.name),
                ),
                if (expanded)
                  ..._buildFolderRows(
                    context,
                    folders: folders,
                    parentId: null,
                    subjectName: subject.name,
                    depth: 1,
                    selectedFolder: selectedFolder,
                    countInFolder: countInFolder,
                  ),
              ],
            );
          }),
          if (orphanFolders.isNotEmpty) ...<Widget>[
            Divider(height: 12, color: colorScheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                '未指定科目',
                style: TextStyle(
                    fontSize: 11, color: colorScheme.onSurfaceVariant),
              ),
            ),
            ..._buildFolderRows(
              context,
              folders: folders,
              parentId: null,
              subjectName: '',
              depth: 1,
              selectedFolder: selectedFolder,
              countInFolder: countInFolder,
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildFolderRows(
    BuildContext context, {
    required List<QuestionFolder> folders,
    required String? parentId,
    required String subjectName,
    required int depth,
    required String? selectedFolder,
    required int Function(String folderId) countInFolder,
  }) {
    final List<QuestionFolder> children = folderChildren(
      folders,
      parentId,
      subjectName: parentId == null ? subjectName : null,
    );
    final List<Widget> rows = <Widget>[];
    for (final QuestionFolder folder in children) {
      final List<QuestionFolder> sub = folderChildren(folders, folder.id);
      final bool expanded = _expandedFolders.contains(folder.id);
      rows.add(
        _TreeRow(
          icon: sub.isEmpty ? CupertinoIcons.folder : CupertinoIcons.folder_fill,
          label: folder.name,
          count: countInFolder(folder.id),
          indent: depth,
          selected: selectedFolder == folder.id,
          expandable: sub.isNotEmpty,
          expanded: expanded,
          onToggle: () {
            setState(() {
              if (!_expandedFolders.remove(folder.id)) {
                _expandedFolders.add(folder.id);
              }
            });
          },
          onLongPress: (Rect anchor) => _showFolderMenu(folder, anchor),
          onTap: () => _select(folderId: folder.id),
        ),
      );
      if (expanded) {
        rows.addAll(_buildFolderRows(
          context,
          folders: folders,
          parentId: folder.id,
          subjectName: subjectName,
          depth: depth + 1,
          selectedFolder: selectedFolder,
          countInFolder: countInFolder,
        ));
      }
    }
    return rows;
  }
}

class _TreeRow extends StatelessWidget {
  const _TreeRow({
    required this.icon,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.iconColor,
    this.indent = 0,
    this.expandable = false,
    this.expanded = false,
    this.onToggle,
    this.onLongPress,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final Color? iconColor;
  final int indent;
  final bool expandable;
  final bool expanded;
  final VoidCallback? onToggle;

  /// 长按回调，参数为该行的全局位置（用来把菜单弹在行旁边）。
  final void Function(Rect anchor)? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final Color fg = selected ? colorScheme.primary : colorScheme.onSurface;
    final BorderRadius radius = BorderRadius.circular(10);
    return Builder(
      builder: (BuildContext rowContext) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Material(
            color: selected
                ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                : Colors.transparent,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress == null
                  ? null
                  : () {
                      final RenderBox? box =
                          rowContext.findRenderObject() as RenderBox?;
                      final Rect anchor = box == null
                          ? Rect.zero
                          : box.localToGlobal(Offset.zero) & box.size;
                      onLongPress!(anchor);
                    },
              child: Container(
                padding: EdgeInsets.only(
                  left: 4.0 + indent * 14,
                  right: 10,
                  top: 8,
                  bottom: 8,
                ),
                child: Row(
              children: <Widget>[
                if (expandable)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onToggle,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        expanded
                            ? CupertinoIcons.chevron_down
                            : CupertinoIcons.chevron_right,
                        size: 14,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 22),
                Icon(icon,
                    size: 16,
                    color: iconColor ??
                        (selected
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: fg,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    color: selected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
