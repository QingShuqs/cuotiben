import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/apple_action_sheet.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_surface.dart';

/// 选择结果：
/// - [folderId] 非空：选中某个文件夹，[subject] 为其所属科目；
/// - [folderId] 为空且 [subject] 为空：未分类；
/// - [folderId] 为空且 [subject] 非空：直接归到该科目（不放子文件夹）。
class FolderPickResult {
  const FolderPickResult(this.folderId, {this.subject});

  final String? folderId;
  final Subject? subject;
}

/// 新建文件夹（与新增科目同一套 iOS 风格弹窗）。
/// 传 [parentId] 表示建在该文件夹下；否则建在 [subjectName] 科目下。
/// 两者都不传时会先让用户选科目。
Future<QuestionFolder?> createFolderDialog(
  BuildContext context,
  WidgetRef ref, {
  String? parentId,
  String? subjectName,
}) async {
  String resolvedSubject = subjectName ?? '';
  if (parentId == null && resolvedSubject.isEmpty) {
    final String? picked = await showAppleActionSheet<String>(
      context,
      title: '在哪个科目下新建文件夹',
      actions: <AppleSheetAction<String>>[
        for (final Subject s in Subject.selectableValues)
          AppleSheetAction<String>(label: s.label, value: s.name),
      ],
    );
    if (picked == null || !context.mounted) return null;
    resolvedSubject = picked;
  }

  final String? name = await showAppleInputDialog(
    context,
    title: parentId == null ? '新建文件夹' : '新建子文件夹',
    hintText: '名称，例如：第一讲',
    confirmLabel: '创建',
  );
  if (name == null || name.isEmpty) return null;

  if (parentId == null && resolvedSubject.isEmpty) {
    throw StateError('请先选择所属科目');
  }

  final List<QuestionFolder> all =
      await ref.read(folderRepositoryProvider).listAll();
  final List<QuestionFolder> siblings = folderChildren(
    all,
    parentId,
    subjectName: parentId == null ? resolvedSubject : null,
  );
  final QuestionFolder folder = QuestionFolder(
    id: const Uuid().v4(),
    name: name,
    createdAt: DateTime.now(),
    sortOrder: siblings.length,
    parentId: parentId,
    subjectName: resolvedSubject,
  );
  await ref.read(folderRepositoryProvider).save(folder);
  invalidateQuestionList(ref);
  return folder;
}

/// 树状文件夹选择器：科目 → 文件夹 → 子文件夹。
Future<FolderPickResult?> showFolderPickerSheet(
  BuildContext context,
  WidgetRef ref, {
  String? currentFolderId,
  String title = '移动到文件夹',
}) {
  return showModalBottomSheet<FolderPickResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) => _FolderPickerSheet(
      title: title,
      currentFolderId: currentFolderId,
    ),
  );
}

class _FolderPickerSheet extends ConsumerStatefulWidget {
  const _FolderPickerSheet({required this.title, this.currentFolderId});

  final String title;
  final String? currentFolderId;

  @override
  ConsumerState<_FolderPickerSheet> createState() => _FolderPickerSheetState();
}

class _FolderPickerSheetState extends ConsumerState<_FolderPickerSheet> {
  final Set<String> _expanded = <String>{};
  bool _initialized = false;

  /// 当前高亮选中的目标：先点选、再按底部确认，避免误触一点就移动。
  FolderPickResult? _selected;

  bool _isSelected(FolderPickResult target) {
    final FolderPickResult? s = _selected;
    if (s == null) return false;
    return s.folderId == target.folderId &&
        s.subject?.name == target.subject?.name;
  }

  void _selectTarget(FolderPickResult target) {
    HapticFeedback.selectionClick();
    setState(() => _selected = target);
  }

  /// 按弹层用途生成确认动词：移动「X」到 / 保存到目录 / 选择抽题范围。
  String _confirmVerb() {
    if (widget.title.contains('移动')) return '移动到';
    if (widget.title.contains('保存')) return '保存到';
    return '选择';
  }

  String _selectedLabel(List<QuestionFolder> folders) {
    final FolderPickResult? s = _selected;
    if (s == null) return '';
    if (s.folderId != null) {
      for (final QuestionFolder f in folders) {
        if (f.id == s.folderId) return f.name;
      }
      return '文件夹';
    }
    if (s.subject != null) return s.subject!.label;
    return '未分类';
  }

  void _confirmSelection() {
    final FolderPickResult? s = _selected;
    if (s == null) return;
    HapticFeedback.lightImpact();
    Navigator.pop(context, s);
  }

  void _initExpanded(List<QuestionFolder> folders, List<QuestionRecord> qs) {
    if (_initialized) return;
    _initialized = true;
    final Set<String> withFolders =
        folders.map((QuestionFolder f) => f.subjectName).toSet();
    final Set<String> withQuestions =
        qs.map((QuestionRecord q) => q.subject.name).toSet();
    _expanded
      ..addAll(withFolders)
      ..addAll(withQuestions);
  }

  /// 长按科目/文件夹：只弹一个「新建（子）文件夹」入口，保持界面干净。
  Future<void> _createFromLongPress({
    String? parentId,
    required String subjectName,
    required Rect anchor,
  }) async {
    HapticFeedback.mediumImpact();
    final String? action = await showAppleMenu<String>(
      context,
      anchor: anchor,
      actions: <AppleSheetAction<String>>[
        AppleSheetAction<String>(
          label: parentId == null
              ? '在「${Subject.parse(subjectName).label}」下新建文件夹'
              : '新建子文件夹',
          value: 'add',
        ),
      ],
    );
    if (action != 'add' || !mounted) return;
    final QuestionFolder? created = await createFolderDialog(
      context,
      ref,
      parentId: parentId,
      subjectName: subjectName,
    );
    if (created != null && mounted) {
      Navigator.pop(
        context,
        FolderPickResult(
          created.id,
          subject: Subject.parse(created.subjectName),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<QuestionFolder> folders =
        ref.watch(folderListProvider).valueOrNull ??
            const <QuestionFolder>[];
    final List<QuestionRecord> questions =
        ref.watch(questionListProvider).valueOrNull ??
            const <QuestionRecord>[];
    _initExpanded(folders, questions);

    final List<Subject> subjects = Subject.selectableValues;
    final Set<String> knownNames = subjects.map((Subject s) => s.name).toSet();
    final List<QuestionFolder> orphanFolders = folders
        .where((QuestionFolder f) =>
            f.parentId == null && !knownNames.contains(f.subjectName))
        .toList();

    // 下面是「每次 setState 都会跑一遍」的热路径。原来把统计写成闭包、
    // 在每行里现算，一次点选就要对每个文件夹遍历全量题目；改成先算一次，
    // 各行只查表。点选响应因此不再随题目数量变慢。
    final Map<String, int> countByFolder = <String, int>{};
    for (final QuestionRecord q in questions) {
      final String? id = q.folderId;
      if (id != null && id.isNotEmpty) {
        countByFolder[id] = (countByFolder[id] ?? 0) + 1;
      }
    }
    final Map<String, int> countBySubject = <String, int>{};
    for (final QuestionRecord q in questions) {
      final String name = q.subject.name;
      countBySubject[name] = (countBySubject[name] ?? 0) + 1;
    }
    // 文件夹计数含所有子文件夹，所以要把子树 id 一次性摊平
    final Map<String, int> subtreeCount = <String, int>{};
    for (final QuestionFolder f in folders) {
      final Set<String> ids = folderSubtreeIds(folders, f.id);
      int sum = 0;
      for (final String id in ids) {
        sum += countByFolder[id] ?? 0;
      }
      subtreeCount[f.id] = sum;
    }

    int countInFolder(String folderId) => subtreeCount[folderId] ?? 0;
    int countOfSubject(Subject subject) => countBySubject[subject.name] ?? 0;

    final bool uncategorizedCurrent = widget.currentFolderId == null ||
        widget.currentFolderId == kUncategorizedFolder;
    final int uncategorizedCount = questions
        .where((QuestionRecord q) => (q.folderId ?? '').isEmpty)
        .length;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.78,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // 标题区：图标徽章 + 标题/提示，避免去掉按钮后顶部右侧空空的
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                child: Row(
                  children: <Widget>[
                    const AppIconBadge(
                      icon: CupertinoIcons.folder_fill,
                      color: AppPalette.brand,
                      size: 38,
                      iconSize: 18,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                              color: context.primaryText,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '先点选目标位置，再点底部确认；长按科目/文件夹可新建',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // 列表
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: <Widget>[
                    // 未分类
                    _PickerPanel(
                      children: <Widget>[
                        _PickerRow(
                          leading: const AppIconBadge(
                            icon: CupertinoIcons.tray,
                            color: Color(0xFF64748B),
                            size: 36,
                            iconSize: 17,
                          ),
                          title: '未分类',
                          subtitle: '还没放进文件夹的错题',
                          selected: _isSelected(const FolderPickResult(null)),
                          trailing: _RowCount(
                            count: uncategorizedCount,
                            selected:
                                _isSelected(const FolderPickResult(null)),
                            current: uncategorizedCurrent,
                          ),
                          onTap: () =>
                              _selectTarget(const FolderPickResult(null)),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.md),
                    // 科目 + 文件夹
                    ...subjects.map((Subject subject) {
                      final bool expanded = _expanded.contains(subject.name);
                      final List<QuestionFolder> top = folderChildren(
                        folders,
                        null,
                        subjectName: subject.name,
                      );
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.md),
                        child: _buildSubjectPanel(
                          context,
                          subject: subject,
                          expanded: expanded,
                          top: top,
                          folders: folders,
                          countOfSubject: countOfSubject,
                          countInFolder: countInFolder,
                        ),
                      );
                    }),
                    if (orphanFolders.isNotEmpty) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                        child: Text(
                          '未指定科目的文件夹',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.secondaryText,
                          ),
                        ),
                      ),
                      _PickerPanel(
                        children: _buildFolderRows(
                          context,
                          folders: folders,
                          parentId: null,
                          subjectName: '',
                          subject: Subject.unknown,
                          depth: 0,
                          countInFolder: countInFolder,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // 底部确认条：先选中目标，再点这里确认，避免一点就跳走
              Divider(height: 1, color: context.hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _selected == null ? null : _confirmSelection,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: Icon(
                      _selected == null
                          ? CupertinoIcons.hand_draw
                          : CupertinoIcons.checkmark_alt,
                      size: 19,
                    ),
                    label: Text(
                      _selected == null
                          ? '先点选一个位置，再确认'
                          : '确认${_confirmVerb()}「${_selectedLabel(folders)}」',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubjectPanel(
    BuildContext context, {
    required Subject subject,
    required bool expanded,
    required List<QuestionFolder> top,
    required List<QuestionFolder> folders,
    required int Function(Subject subject) countOfSubject,
    required int Function(String folderId) countInFolder,
  }) {
    final FolderPickResult subjectResult =
        FolderPickResult(null, subject: subject);
    final bool subjectSelected = _isSelected(subjectResult);
    return _PickerPanel(
      children: <Widget>[
        _PickerRow(
          onTap: () => _selectTarget(subjectResult),
          selected: subjectSelected,
          titleColor: subjectSelected ? context.colors.primary : null,
          onLongPress: (Rect anchor) => _createFromLongPress(
            subjectName: subject.name,
            anchor: anchor,
          ),
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (top.isNotEmpty)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() {
                    if (!_expanded.remove(subject.name)) {
                      _expanded.add(subject.name);
                    }
                  }),
                  child: SizedBox(
                    width: 28,
                    height: 40,
                    child: Icon(
                      expanded
                          ? CupertinoIcons.chevron_down
                          : CupertinoIcons.chevron_right,
                      size: 14,
                      color: context.secondaryText,
                    ),
                  ),
                )
              else
                const SizedBox(width: 6),
              AppIconBadge(
                icon: subject.icon,
                color: subject.color,
                size: 34,
                iconSize: 17,
              ),
            ],
          ),
          title: subject.label,
          titleSize: 15,
          titleWeight: FontWeight.w700,
          trailing: _RowCount(
            count: countOfSubject(subject),
            selected: subjectSelected,
            current: false,
          ),
        ),
        if (expanded)
          ..._buildFolderRows(
            context,
            folders: folders,
            parentId: null,
            subjectName: subject.name,
            subject: subject,
            depth: 0,
            countInFolder: countInFolder,
          ),
      ],
    );
  }

  List<Widget> _buildFolderRows(
    BuildContext context, {
    required List<QuestionFolder> folders,
    required String? parentId,
    required String subjectName,
    required Subject subject,
    required int depth,
    required int Function(String folderId) countInFolder,
  }) {
    final List<QuestionFolder> children = folderChildren(
      folders,
      parentId,
      subjectName: parentId == null ? subjectName : null,
    );
    final List<Widget> rows = <Widget>[];
    for (final QuestionFolder folder in children) {
      final FolderPickResult folderResult =
          FolderPickResult(folder.id, subject: subject);
      final bool selected = _isSelected(folderResult);
      final bool isCurrent = widget.currentFolderId == folder.id;
      final bool hasChildren =
          folderChildren(folders, folder.id).isNotEmpty;
      rows.add(
        _PickerRow(
          padding: EdgeInsets.only(
            left: 46.0 + depth * 18,
            right: 6,
            top: 0,
            bottom: 0,
          ),
          leading: Icon(
            hasChildren ? CupertinoIcons.folder_fill : CupertinoIcons.folder,
            size: 18,
            color: selected || isCurrent
                ? context.colors.primary
                : context.secondaryText,
          ),
          title: folder.name,
          titleSize: 14,
          titleColor: selected ? context.colors.primary : context.primaryText,
          selected: selected,
          onTap: () => _selectTarget(folderResult),
          onLongPress: (Rect anchor) => _createFromLongPress(
            parentId: folder.id,
            subjectName: folder.subjectName,
            anchor: anchor,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _RowCount(
                count: countInFolder(folder.id),
                selected: selected,
                current: isCurrent,
              ),
              IconButton(
                icon: const Icon(CupertinoIcons.add, size: 16),
                tooltip: '新建子文件夹',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34),
                color: context.secondaryText.withValues(alpha: 0.8),
                onPressed: () async {
                  final QuestionFolder? created = await createFolderDialog(
                    context,
                    ref,
                    parentId: folder.id,
                    subjectName: folder.subjectName,
                  );
                  if (created != null && context.mounted) {
                    Navigator.pop(
                      context,
                      FolderPickResult(
                        created.id,
                        subject: Subject.parse(created.subjectName),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      );
      rows.addAll(_buildFolderRows(
        context,
        folders: folders,
        parentId: folder.id,
        subjectName: subjectName,
        subject: subject,
        depth: depth + 1,
        countInFolder: countInFolder,
      ));
    }
    return rows;
  }
}

/// 分组底：浅灰紫圆角面板，把同一科目的行收在一起，减少"一片白"的散乱感。
class _PickerPanel extends StatelessWidget {
  const _PickerPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.softFill,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.selected = false,
    this.onTap,
    this.onLongPress,
    this.titleSize = 14,
    this.titleWeight = FontWeight.w600,
    this.titleColor,
    this.padding = const EdgeInsets.fromLTRB(12, 0, 10, 0),
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool selected;
  final VoidCallback? onTap;

  /// 长按回调，参数为整行的全局矩形（用来把菜单弹在行旁边）。
  final void Function(Rect anchor)? onLongPress;
  final double titleSize;
  final FontWeight titleWeight;
  final Color? titleColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final BorderRadius radius = BorderRadius.circular(14);
    return Builder(
      builder: (BuildContext rowContext) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Container(
            // 选中态用瞬时切换，不做颜色补间：
            // 单选是「点一下立刻生效」，渐变会让它在快速连点时
            // 出现半透明的中间态，看起来像闪一下。
            decoration: BoxDecoration(
              color: selected
                  ? (isDark ? const Color(0xFF1E2547) : Colors.white)
                  : Colors.transparent,
              borderRadius: radius,
              border: Border.all(
                color: selected
                    ? AppPalette.brand.withValues(alpha: isDark ? 0.5 : 0.22)
                    : Colors.transparent,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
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
                constraints: const BoxConstraints(minHeight: 50),
                padding: padding,
                child: Row(
                  children: <Widget>[
                    leading,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: titleSize,
                              fontWeight: titleWeight,
                              color: titleColor ?? context.primaryText,
                            ),
                          ),
                          if (subtitle != null) ...<Widget>[
                            const SizedBox(height: 1),
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.secondaryText,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (trailing != null) trailing!,
                  ],
                ),
              ),
            ),
          ),
          ),
        );
      },
    );
  }
}

class _CurrentTag extends StatelessWidget {
  const _CurrentTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppPalette.tintOf(AppPalette.brand, context.isDarkMode),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        '当前',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: context.isDarkMode
              ? const Color(0xFFC7D2FE)
              : AppPalette.brandDeep,
        ),
      ),
    );
  }
}

class _RowCount extends StatelessWidget {
  const _RowCount({
    required this.count,
    required this.selected,
    this.current = false,
  });

  final int count;
  final bool selected;
  final bool current;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          '$count 题',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: context.secondaryText,
          ),
        ),
        if (current) ...<Widget>[
          const SizedBox(width: 6),
          const _CurrentTag(),
        ],
        const SizedBox(width: 6),
        // 勾选圈不走 AnimatedSwitcher：缩放交叉淡入会产生
        // 「旧圈缩小 + 新圈放大」的重叠中间态，在快速切换时就是那下闪。
        Icon(
          selected
              ? CupertinoIcons.checkmark_circle_fill
              : CupertinoIcons.circle,
          size: 18,
          color: selected
              ? context.colors.primary
              : context.secondaryText.withValues(alpha: 0.35),
        ),
      ],
    );
  }
}
