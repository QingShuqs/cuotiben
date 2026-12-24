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

/// 分类管理：科目 → 文件夹 → 子文件夹 的统一树状管理。
///
/// 科目仍然是题目自身的属性（AI 解析、统计、颜色图标都依赖它），
/// 文件夹则挂在科目下面，可以多层嵌套，例如：
/// 数学 / 第一讲 / 例题；408 / 计算机网络；408 / 数据结构。
class CategoryManagementScreen extends ConsumerStatefulWidget {
  const CategoryManagementScreen({super.key});

  @override
  ConsumerState<CategoryManagementScreen> createState() =>
      _CategoryManagementScreenState();
}

class _CategoryManagementScreenState
    extends ConsumerState<CategoryManagementScreen> {
  // ---------- 科目操作 ----------

  Future<void> _renameSubject(Subject subject) async {
    final String? newLabel = await showAppleInputDialog(
      context,
      title: SubjectRegistry.isBuiltin(subject.name)
          ? '重命名「${subject.label}」'
          : '重命名科目',
      initialValue: subject.label,
      hintText: '输入新名称',
      maxLength: 12,
    );
    if (newLabel == null || newLabel.isEmpty) return;
    await SubjectRegistry.rename(subject.name, newLabel);
    invalidateQuestionList(ref);
  }

  Future<void> _restoreDefaultName(Subject subject) async {
    await SubjectRegistry.rename(subject.name, '');
    invalidateQuestionList(ref);
  }

  Future<void> _addCustomSubject() async {
    final Subject? added = await createSubjectDialog(context, ref);
    if (added != null && mounted) {
      setState(() {});
    }
  }

  // ---------- 文件夹操作 ----------

  Future<void> _addFolder({String? parentId, required String subjectName}) async {
    await createFolderDialog(
      context,
      ref,
      parentId: parentId,
      subjectName: subjectName,
    );
  }

  Future<void> _renameFolder(QuestionFolder folder) async {
    final String? name = await showAppleInputDialog(
      context,
      title: '重命名文件夹',
      initialValue: folder.name,
      hintText: '文件夹名称',
    );
    if (name == null || name.isEmpty) return;
    await ref.read(folderRepositoryProvider).rename(folder.id, name);
    invalidateQuestionList(ref);
  }

  Future<void> _deleteFolder(
    QuestionFolder folder,
    List<QuestionFolder> all,
    List<QuestionRecord> questions,
  ) async {
    final Set<String> ids = folderSubtreeIds(all, folder.id);
    final int count = questions
        .where((QuestionRecord q) =>
            q.folderId != null && ids.contains(q.folderId))
        .length;
    final int subCount = ids.length - 1;
    final bool confirmed = await showAppleConfirmDialog(
      context,
      title: '删除文件夹',
      message: subCount > 0
          ? '删除「${folder.name}」会同时删除它的 $subCount 个子文件夹，里面的 $count 道题会回到「未分类」，题目本身不会删除。'
          : '删除「${folder.name}」后，里面的 $count 道题会回到「未分类」，不会被删除。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    await ref.read(folderRepositoryProvider).delete(folder.id);
    invalidateQuestionList(ref);
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final questionsAsync = ref.watch(questionListProvider);
    final List<QuestionFolder> folders =
        ref.watch(folderListProvider).valueOrNull ??
            const <QuestionFolder>[];
    final List<Subject> subjects = SubjectRegistry.all
        .where((Subject s) =>
            s.name != Subject.unknown.name && s.name != Subject.custom.name)
        .toList();
    final Set<String> hidden = SubjectRegistry.hiddenNames.toSet();
    final Set<String> subjectNames =
        subjects.map((Subject s) => s.name).toSet();
    final List<QuestionFolder> orphanFolders = folders
        .where((QuestionFolder f) =>
            f.parentId == null && !subjectNames.contains(f.subjectName))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('分类管理'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.chevron_left),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: <Widget>[
          IconButton(
            icon: const Icon(CupertinoIcons.add),
            tooltip: '新增科目',
            onPressed: _addCustomSubject,
          ),
        ],
      ),
      body: questionsAsync.when(
        data: (List<QuestionRecord> questions) {
          int folderCount(String folderId) {
            final Set<String> ids = folderSubtreeIds(folders, folderId);
            return questions
                .where((QuestionRecord q) =>
                    q.folderId != null && ids.contains(q.folderId))
                .length;
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Text(
                '按「科目 → 文件夹 → 子文件夹」分层管理，例如 数学 / 第一讲，408 / 计算机网络。删除文件夹不会删题。',
                style: TextStyle(
                    fontSize: 12, color: colorScheme.onSurfaceVariant, height: 1.5),
              ),
              const SizedBox(height: 12),
              ...subjects.map((Subject subject) {
                final bool isHidden = hidden.contains(subject.name);
                final int qCount =
                    questions.where((QuestionRecord q) => q.subject == subject).length;
                final List<QuestionFolder> topFolders = folderChildren(
                  folders,
                  null,
                  subjectName: subject.name,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Opacity(
                    opacity: isHidden ? 0.5 : 1,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Column(
                        children: <Widget>[
                          ListTile(
                            contentPadding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: subject.color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Icon(subject.icon,
                                  size: 18, color: subject.color),
                            ),
                            title: Text(
                              '${subject.label}${isHidden ? '（已隐藏）' : ''}',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurface),
                            ),
                            subtitle: Text(
                              '$qCount 题 · ${topFolders.length} 个文件夹'
                              '${SubjectRegistry.isBuiltin(subject.name) ? '' : ' · 自定义'}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.onSurfaceVariant),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                IconButton(
                                  icon: const Icon(CupertinoIcons.folder_badge_plus,
                                      size: 20),
                                  tooltip: '新建文件夹',
                                  onPressed: () => _addFolder(
                                      subjectName: subject.name),
                                ),
                                AppleMoreButton<String>(
                                  title: subject.label,
                                  actions: <AppleSheetAction<String>>[
                                    const AppleSheetAction<String>(
                                        label: '重命名科目', value: 'rename'),
                                    if (SubjectRegistry.isBuiltin(subject.name) &&
                                        subject.label !=
                                            Subject.builtins
                                                .firstWhere((Subject s) =>
                                                    s.name == subject.name)
                                                .label)
                                      const AppleSheetAction<String>(
                                          label: '恢复默认名称',
                                          value: 'restore'),
                                    if (SubjectRegistry.isBuiltin(subject.name) &&
                                        !isHidden)
                                      const AppleSheetAction<String>(
                                          label: '隐藏科目', value: 'hide'),
                                    if (SubjectRegistry.isBuiltin(subject.name) &&
                                        isHidden)
                                      const AppleSheetAction<String>(
                                          label: '恢复显示', value: 'show'),
                                    if (!SubjectRegistry.isBuiltin(subject.name))
                                      const AppleSheetAction<String>(
                                        label: '删除自定义科目',
                                        value: 'delete',
                                        isDestructive: true,
                                      ),
                                  ],
                                  onSelected: (String value) async {
                                    switch (value) {
                                      case 'rename':
                                        await _renameSubject(subject);
                                      case 'restore':
                                        await _restoreDefaultName(subject);
                                      case 'hide':
                                        await SubjectRegistry.setHidden(
                                            subject.name, true);
                                        invalidateQuestionList(ref);
                                      case 'show':
                                        await SubjectRegistry.setHidden(
                                            subject.name, false);
                                        invalidateQuestionList(ref);
                                      case 'delete':
                                        await SubjectRegistry.removeCustom(
                                            subject.name);
                                        invalidateQuestionList(ref);
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                          if (topFolders.isEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(56, 0, 16, 12),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '还没有文件夹，点右侧图标新建一个',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: colorScheme.onSurfaceVariant),
                                ),
                              ),
                            )
                          else
                            ..._buildFolderRows(
                              subject: subject,
                              folders: folders,
                              questions: questions,
                              parentId: null,
                              subjectName: subject.name,
                              depth: 0,
                              folderCount: folderCount,
                            ),
                          const SizedBox(height: 6),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              if (orphanFolders.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text('未指定科目的文件夹',
                    style: TextStyle(
                        fontSize: 12, color: colorScheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Column(
                    children: _buildFolderRows(
                      subject: Subject.unknown,
                      folders: folders,
                      questions: questions,
                      parentId: null,
                      subjectName: '',
                      depth: 0,
                      folderCount: folderCount,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败: $e')),
      ),
    );
  }

  List<Widget> _buildFolderRows({
    required Subject subject,
    required List<QuestionFolder> folders,
    required List<QuestionRecord> questions,
    required String? parentId,
    required String subjectName,
    required int depth,
    required int Function(String folderId) folderCount,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final List<QuestionFolder> children = folderChildren(
      folders,
      parentId,
      subjectName: parentId == null ? subjectName : null,
    );
    final List<Widget> rows = <Widget>[];
    for (final QuestionFolder folder in children) {
      final bool hasChildren = folderChildren(folders, folder.id).isNotEmpty;
      rows.add(
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.only(left: 24.0 + depth * 18, right: 4),
          leading: Icon(
            hasChildren ? CupertinoIcons.folder_fill : CupertinoIcons.folder,
            size: 20,
            color: subject == Subject.unknown
                ? colorScheme.onSurfaceVariant
                : subject.color,
          ),
          title: Text(folder.name, style: const TextStyle(fontSize: 14)),
          subtitle: Text('${folderCount(folder.id)} 题',
              style: TextStyle(
                  fontSize: 11, color: colorScheme.onSurfaceVariant)),
          trailing: AppleMoreButton<String>(
            title: folder.name,
            actions: const <AppleSheetAction<String>>[
              AppleSheetAction<String>(label: '新建子文件夹', value: 'add_child'),
              AppleSheetAction<String>(label: '重命名', value: 'rename'),
              AppleSheetAction<String>(
                label: '删除',
                value: 'delete',
                isDestructive: true,
              ),
            ],
            onSelected: (String value) {
              switch (value) {
                case 'add_child':
                  _addFolder(
                    parentId: folder.id,
                    subjectName: folder.subjectName,
                  );
                case 'rename':
                  _renameFolder(folder);
                case 'delete':
                  _deleteFolder(folder, folders, questions);
              }
            },
          ),
        ),
      );
      rows.addAll(_buildFolderRows(
        subject: subject,
        folders: folders,
        questions: questions,
        parentId: folder.id,
        subjectName: subjectName,
        depth: depth + 1,
        folderCount: folderCount,
      ));
    }
    return rows;
  }
}
