import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/data/remote/ai/ai_analysis_service.dart';
import 'package:smart_wrong_notebook/src/data/services/pdf_export_service.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/pdf_export_dialog.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/responsive_center.dart';
import 'package:smart_wrong_notebook/src/domain/models/ai_conversation_message.dart';
import 'package:smart_wrong_notebook/src/domain/models/ai_task_spec.dart';
import 'package:smart_wrong_notebook/src/domain/models/analysis_result.dart';
import 'package:smart_wrong_notebook/src/domain/models/analysis_job.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/folder_picker_sheet.dart';
import 'package:smart_wrong_notebook/src/domain/services/exercise_round_service.dart';
import 'package:smart_wrong_notebook/src/shared/navigation/app_back.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/apple_action_sheet.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/image_zoom_viewer.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/math_content_view.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/multiline_editor_sheet.dart';

final _exerciseGenerationJobProvider =
    StreamProvider.autoDispose.family<AnalysisJob?, String>((ref, questionId) {
  final repository = ref.watch(analysisJobRepositoryProvider);
  if (repository == null) return Stream<AnalysisJob?>.value(null);
  return repository.watchByParentQuestionId(questionId).map((jobs) {
    final exerciseJobs = jobs
        .where((job) => job.taskSpec.type == AiTaskType.exerciseGeneration)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return exerciseJobs.isEmpty ? null : exerciseJobs.first;
  });
});

class QuestionDetailScreen extends ConsumerStatefulWidget {
  const QuestionDetailScreen({super.key});

  @override
  ConsumerState<QuestionDetailScreen> createState() =>
      _QuestionDetailScreenState();
}

class _QuestionDetailScreenState extends ConsumerState<QuestionDetailScreen> {
  /// 复习记录变更后强制重建，让顶部的掌握状态标签立刻跟上。
  void _refreshAfterReviewChange() {
    if (mounted) setState(() {});
  }

  bool _analyzing = false;

  /// 对已保存的错题直接发起解析：沿用当前题图/文字，不必重新拍照。
  /// 复用编排器（运行时会话里是队列版），完成后落库并刷新本页。
  Future<void> _analyzeExisting() async {
    final current = ref.read(currentQuestionProvider);
    if (current == null || _analyzing) return;
    setState(() => _analyzing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated =
          await ref.read(questionAnalysisCoordinatorProvider).analyze(current);
      if (!mounted) return;
      await ref.read(questionRepositoryProvider).update(updated);
      if (!mounted) return;
      ref.read(currentQuestionProvider.notifier).state = updated;
      invalidateQuestionList(ref);
      setState(() => _analyzing = false);
      messenger.showSnackBar(const SnackBar(content: Text('解析完成')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _analyzing = false);
      messenger.showSnackBar(SnackBar(content: Text('解析失败：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(currentQuestionProvider);

    if (current == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('错题详情')),
        body: const Center(child: Text('未找到该错题')),
      );
    }

    final bool aiEnabled = ref.watch(aiEnabledProvider);
    final result = aiEnabled ? current.analysisResult : null;
    // 掌握状态直接由复习记录派生，避免读 masteryLevel 快照导致的滞后
    // （记完复习后 currentQuestionProvider 不会自动刷新）。
    // 记录还没读出来时先用库里的快照兜底，否则已掌握的题会闪一下「待复习」。
    final reviewLogs =
        ref.watch(questionReviewLogsProvider(current.id)).valueOrNull;
    final masteryLevel = reviewLogs == null
        ? current.masteryLevel
        : masteryLevelFromLogs(reviewLogs);
    final masteryColor = _masteryColor(context, masteryLevel);
    final batchGroups = ref.watch(questionBatchGroupsProvider).valueOrNull;
    final batchGroup = batchGroups?[questionBatchRootId(current)];
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('错题详情'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.chevron_left),
          onPressed: () => appGoBack(context, fallback: '/notebook'),
        ),
        actions: <Widget>[
          IconButton(
            icon: Icon(
              current.isFavorite ? CupertinoIcons.star_fill : CupertinoIcons.star,
              color: current.isFavorite ? const Color(0xFFF59E0B) : null,
            ),
            tooltip: current.isFavorite ? '取消收藏' : '收藏',
            onPressed: () => _toggleFavorite(context, ref, current),
          ),
          IconButton(
            icon: const Icon(CupertinoIcons.pencil),
            tooltip: '编辑题目',
            onPressed: () => _editQuestion(context, ref, current),
          ),
          AppleMoreButton<String>(
            title: '题目操作',
            actions: <AppleSheetAction<String>>[
              const AppleSheetAction<String>(label: '移动到文件夹', value: 'move'),
              if (aiEnabled)
                const AppleSheetAction<String>(
                    label: '补图解析（换题图）', value: 'reattach'),
              const AppleSheetAction<String>(label: '导出为 PDF', value: 'export'),
              const AppleSheetAction<String>(
                label: '删除',
                value: 'delete',
                isDestructive: true,
              ),
            ],
            onSelected: (String action) {
              if (action == 'delete') _confirmDelete(context, ref, current);
              if (action == 'export') _exportSingle(context, ref, current);
              if (action == 'move') _moveToFolder(context, ref, current);
              if (action == 'reattach' && aiEnabled) {
                _pickImageForReanalyze(context, ref, current);
              }
            },
          ),
        ],
      ),
      body: ResponsiveCenter(
        child: ListView(
        padding: const EdgeInsets.all(24),
        children: <Widget>[
          // 统一标签分类框：科目 | AI识别 | 状态
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // 第一行：科目（点击可修改） + AI识别 + 状态
                Row(
                  children: <Widget>[
                    GestureDetector(
                      onTap: () => _changeSubject(context, ref, current),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: <Widget>[
                          _TagChip(
                            label: current.subject.name == Subject.unknown.name
                                ? '设置科目'
                                : current.subject.label,
                            bgColor: const Color(0xFFEEF2FF),
                            textColor: const Color(0xFF4F46E5),
                          ),
                          Positioned(
                            right: -2,
                            top: -2,
                            child: Icon(
                              CupertinoIcons.pencil_circle_fill,
                              size: 13,
                              color: colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (aiEnabled && result?.subject != null) ...<Widget>[
                      const SizedBox(width: 8),
                      const _TagChip(
                        label: 'AI识别',
                        bgColor: Color(0xFFF0FDF4),
                        textColor: Color(0xFF16A34A),
                      ),
                    ],
                    const SizedBox(width: 8),
                    _TagChip(
                      label: _masteryLabel(masteryLevel),
                      bgColor: masteryColor.withValues(alpha: 0.1),
                      textColor: masteryColor,
                    ),
                    if (_batchLabel(current) != null) ...<Widget>[
                      const SizedBox(width: 8),
                      _TagChip(
                        label: _batchLabel(current)!,
                        bgColor: const Color(0xFFF8FAFC),
                        textColor: const Color(0xFF64748B),
                      ),
                    ],
                  ],
                ),
                // 统一「标签」：AI 标签与自定义标签不再区分，均可重命名/删除
                const SizedBox(height: 10),
                Text('标签',
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 4),
                if (_allTagsOf(current).isNotEmpty) ...<Widget>[
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: _allTagsOf(current)
                        .map((tag) => _TagChip(
                              label: tag,
                              bgColor: const Color(0xFFEEF2FF),
                              textColor: const Color(0xFF4F46E5),
                              onTap: () => _editTag(context, ref, current, tag),
                              onDeleted: () =>
                                  _removeTag(context, ref, current, tag),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                ],
                // 添加标签按钮
                GestureDetector(
                  onTap: () => _showAddTagDialog(context, ref, current),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant
                              .withValues(alpha: 0.5),
                          style: BorderStyle.solid),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(CupertinoIcons.plus,
                            size: 14,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Text('添加标签',
                            style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (batchGroup != null) ...<Widget>[
            const SizedBox(height: 12),
            _BatchSiblingCard(
              current: current,
              group: batchGroup,
              onSelect: (question) {
                ref.read(currentQuestionProvider.notifier).state = question;
                context.pushReplacement('/notebook/question/${question.id}');
              },
            ),
          ],
          // 题目（题目出处 / 卷面题号，列表与详情都用它来认题）
          const SizedBox(height: 16),
          _QuestionTitleCard(
            note: current.sourceNote,
            onTap: () => _editQuestion(context, ref, current),
          ),
          // 原题（常显：题面/答案两块内容中的「题面」区）
          const SizedBox(height: 12),
          _InfoCard(
            icon: CupertinoIcons.photo,
            iconColor: const Color(0xFF6366F1),
            bg: const Color(0xFFEEF2FF),
            border: const Color(0xFFC7D2FE),
            title: '题面',
            titleColor: const Color(0xFF4338CA),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // 图片预览（点击查看原图）
                if (current.imagePath.isNotEmpty)
                  GestureDetector(
                    onTap: () => _showFullImage(context, current.imagePath),
                    child: Container(
                      height: 220,
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Stack(
                        children: <Widget>[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(current.imagePath),
                              width: double.infinity,
                              height: 220,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(CupertinoIcons.photo,
                                        size: 30,
                                        color: colorScheme.onSurfaceVariant),
                                    const SizedBox(height: 4),
                                    Text('图片加载失败',
                                        style: TextStyle(
                                            color:
                                                colorScheme.onSurfaceVariant,
                                            fontSize: 11)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.58),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(CupertinoIcons.zoom_in,
                                      size: 12, color: Colors.white),
                                  SizedBox(width: 3),
                                  Text('查看原图',
                                      style: TextStyle(
                                          fontSize: 10, color: Colors.white)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (current.imagePath.isNotEmpty) const SizedBox(height: 10),
                if (current.imagePath.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '暂无题面图片',
                      style: TextStyle(
                          fontSize: 13,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                // 不再展示文字识别结果：题面直接看图
              ],
            ),
          ),
          // 标准答案（常显：题面/答案两块内容中的「答案」区）
          const SizedBox(height: 16),
          _AnswerCard(current: current),
          if (aiEnabled && result == null) ...<Widget>[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Column(
                children: <Widget>[
                  Icon(CupertinoIcons.sparkles,
                      size: 40,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withValues(alpha: 0.5)),
                  const SizedBox(height: 12),
                  const Text('暂无 AI 解析结果', style: TextStyle(fontSize: 15)),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _analyzing ? null : _analyzeExisting,
                      icon: _analyzing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(CupertinoIcons.sparkles, size: 18),
                      label: Text(_analyzing ? '解析中...' : '开始解析'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _pickImageForReanalyze(context, ref, current),
                    icon: const Icon(CupertinoIcons.camera),
                    label: const Text('拍照补图解析'),
                  ),
                ],
              ),
            ),
          ],
          if (result != null) ...<Widget>[
            // 解析结果（不展示“解析依据”两图——题面和答案图已在各卡片中）
            // Answer
            _InfoCard(
              icon: result.visualAssumptionStatus ==
                      VisualAssumptionStatus.needsReview
                  ? CupertinoIcons.exclamationmark_triangle
                  : CupertinoIcons.checkmark_circle,
              iconColor: result.visualAssumptionStatus ==
                      VisualAssumptionStatus.needsReview
                  ? const Color(0xFFEA580C)
                  : const Color(0xFF16A34A),
              bg: result.visualAssumptionStatus ==
                      VisualAssumptionStatus.needsReview
                  ? const Color(0xFFFFF7ED)
                  : const Color(0xFFF0FDF4),
              border: result.visualAssumptionStatus ==
                      VisualAssumptionStatus.needsReview
                  ? const Color(0xFFFED7AA)
                  : const Color(0xFFBBF7D0),
              title: result.visualAssumptionStatus ==
                      VisualAssumptionStatus.needsReview
                  ? '可能解法'
                  : '正确答案',
              titleColor: result.visualAssumptionStatus ==
                      VisualAssumptionStatus.needsReview
                  ? const Color(0xFF9A3412)
                  : const Color(0xFF166534),
              trailing: _AnalysisModuleMenu(
                moduleLabel: '正确答案',
                onEdit: () => _editAnalysisText(
                  context,
                  ref,
                  current,
                  title: '正确答案',
                  initial: result.finalAnswer,
                  onSaved: (v) =>
                      result.copyWith(finalAnswer: v),
                ),
                onDelete: () => _clearAnalysisModule(
                  context,
                  ref,
                  current,
                  moduleLabel: '正确答案',
                  onCleared: () => result.copyWith(finalAnswer: ''),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  MathContentView(
                    result.finalAnswer,
                    style: TextStyle(
                        fontSize: 14,
                        color: isDark
                            ? colorScheme.onSurface
                            : const Color(0xFF15803D),
                        fontWeight: FontWeight.w600),
                  ),
                  if (_consistencyNotice(result) != null) ...<Widget>[
                    const SizedBox(height: 10),
                    _ConsistencyNotice(
                      notice: _consistencyNotice(result)!,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Steps
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text('解题步骤',
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600)),
                ),
                _AnalysisModuleMenu(
                  moduleLabel: '解题步骤',
                  onEdit: () =>
                      _editAnalysisSteps(context, ref, current, result.steps),
                  onDelete: () => _clearAnalysisModule(
                    context,
                    ref,
                    current,
                    moduleLabel: '解题步骤',
                    onCleared: () => result.copyWith(steps: const <String>[]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (result.steps.isEmpty)
              _EmptyModuleHint(onAdd: () => _editAnalysisSteps(context, ref, current, result.steps))
            else
              ...result.steps.asMap().entries.map((e) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? colorScheme.surface
                          : const Color(0xFFFAFAFF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? colorScheme.outlineVariant
                            : const Color(0xFFE0E7FF),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: isDark
                                ? colorScheme.primary.withValues(alpha: 0.14)
                                : const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                              child: Text('${e.key + 1}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? colorScheme.primary
                                          : const Color(0xFF4F46E5)))),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                            child: MathContentView(e.value,
                                style: TextStyle(
                                    fontSize: 14,
                                    color: colorScheme.onSurface,
                                    height: 1.5))),
                      ],
                    ),
                  )),

            // Mistake reason
            _InfoCard(
              icon: CupertinoIcons.exclamationmark_triangle,
              iconColor: const Color(0xFFEA580C),
              bg: const Color(0xFFFFF7ED),
              border: const Color(0xFFFED7AA),
              title: '易错点',
              titleColor: const Color(0xFF9A3412),
              trailing: _AnalysisModuleMenu(
                moduleLabel: '易错点',
                onEdit: () => _editAnalysisText(
                  context,
                  ref,
                  current,
                  title: '易错点',
                  initial: result.mistakeReason,
                  onSaved: (v) => result.copyWith(mistakeReason: v),
                ),
                onDelete: () => _clearAnalysisModule(
                  context,
                  ref,
                  current,
                  moduleLabel: '易错点',
                  onCleared: () => result.copyWith(mistakeReason: ''),
                ),
              ),
              child: MathContentView(
                result.mistakeReason,
                style: TextStyle(
                    fontSize: 14,
                    color: isDark
                        ? colorScheme.onSurface
                        : const Color(0xFFC2410C),
                    height: 1.5),
              ),
            ),
            const SizedBox(height: 10),
            // Study advice
            _InfoCard(
              icon: CupertinoIcons.lightbulb,
              iconColor: const Color(0xFFD97706),
              bg: const Color(0xFFFFFBEB),
              border: const Color(0xFFFDE68A),
              title: '学习建议',
              titleColor: const Color(0xFF92400E),
              trailing: _AnalysisModuleMenu(
                moduleLabel: '学习建议',
                onEdit: () => _editAnalysisText(
                  context,
                  ref,
                  current,
                  title: '学习建议',
                  initial: result.studyAdvice,
                  onSaved: (v) => result.copyWith(studyAdvice: v),
                ),
                onDelete: () => _clearAnalysisModule(
                  context,
                  ref,
                  current,
                  moduleLabel: '学习建议',
                  onCleared: () => result.copyWith(studyAdvice: ''),
                ),
              ),
              child: MathContentView(
                result.studyAdvice,
                style: TextStyle(
                    fontSize: 14,
                    color: isDark
                        ? colorScheme.onSurface
                        : const Color(0xFFB45309),
                    height: 1.5),
              ),
            ),
            // Knowledge points
            if (result.knowledgePoints.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text('知识点',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    icon: const Icon(CupertinoIcons.pencil, size: 18),
                    tooltip: '编辑知识点',
                    onPressed: () => _editKnowledgePoints(
                        context, ref, current, result.knowledgePoints),
                  ),
                  IconButton(
                    icon: const Icon(CupertinoIcons.trash, size: 18),
                    tooltip: '清空知识点',
                    onPressed: () => _clearAnalysisModule(
                      context,
                      ref,
                      current,
                      moduleLabel: '知识点',
                      onCleared: () =>
                          result.copyWith(knowledgePoints: const <String>[]),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: result.knowledgePoints
                    .map((p) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: isDark
                                ? colorScheme.surface
                                : const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isDark
                                  ? colorScheme.outlineVariant
                                  : const Color(0xFFC7D2FE),
                            ),
                          ),
                          child: MathContentView(
                            p,
                            style: TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                color: isDark
                                    ? colorScheme.onSurface
                                    : const Color(0xFF4F46E5)),
                          ),
                        ))
                    .toList(),
              ),
            ],
            const SizedBox(height: 24),
            _AskAiCard(current: current),
            const SizedBox(height: 16),
            _PracticeSummaryCard(current: current),
          ],
          // 复习记录（常显：手动记录复习次数，与 AI 解析无关）
          const SizedBox(height: 16),
          _ReviewLogCard(
            current: current,
            onChanged: _refreshAfterReviewChange,
          ),
        ],
        ),
      ),
    );
  }

  /// 修改题目所属科目（含未确认科目与自定义科目）
  Future<void> _changeSubject(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question,
  ) async {
    final selected = await showModalBottomSheet<Subject>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text('选择科目',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 8),
              for (final subject in <Subject>[
                Subject.unknown,
                ...SubjectRegistry.selectables,
              ])
                ListTile(
                  leading: Icon(subject.icon, color: subject.color),
                  title: Text(subject.label),
                  trailing: question.subject == subject
                      ? Icon(CupertinoIcons.checkmark_alt,
                          color: Theme.of(ctx).colorScheme.primary)
                      : null,
                  onTap: () => Navigator.pop(ctx, subject),
                ),
              ListTile(
                leading: Icon(CupertinoIcons.gear,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant),
                title: const Text('管理科目…'),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/settings/categories');
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || selected == question.subject) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = question.copyWith(subject: selected);
      await ref.read(questionRepositoryProvider).update(updated);
      ref.read(currentQuestionProvider.notifier).state = updated;
      invalidateQuestionList(ref);
      messenger.showSnackBar(
        SnackBar(content: Text('科目已更新为「${selected.label}」')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('更新失败: $e')));
    }
  }

  Future<void> _toggleFavorite(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question,
  ) async {
    final next = !question.isFavorite;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(questionRepositoryProvider).setFavorite(question.id, next);
      ref.read(currentQuestionProvider.notifier).state =
          question.copyWith(isFavorite: next);
      invalidateQuestionList(ref);
      messenger.showSnackBar(
        SnackBar(content: Text(next ? '已收藏' : '已取消收藏')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('操作失败: $e')));
    }
  }

  Future<void> _moveToFolder(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showFolderPickerSheet(
      context,
      ref,
      currentFolderId: question.folderId,
    );
    if (result == null) return;
    try {
      final Subject? nextSubject = result.subject;
      await ref
          .read(questionRepositoryProvider)
          .setFolder(question.id, result.folderId, subject: nextSubject);
      ref.read(currentQuestionProvider.notifier).state = question.copyWith(
        folderId: result.folderId,
        clearFolderId: result.folderId == null,
        subject: nextSubject,
      );
      invalidateQuestionList(ref);
      final String label;
      if (result.folderId != null) {
        label = '已移动到文件夹';
      } else if (nextSubject != null) {
        label = '已归到「${nextSubject.label}」';
      } else {
        label = '已移回未分类';
      }
      messenger.showSnackBar(SnackBar(content: Text(label)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('移动失败: $e')));
    }
  }

  /// 给已保存的错题补图/换图，进入增强处理页后可选择是否 AI 解析
  Future<void> _pickImageForReanalyze(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question,
  ) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(CupertinoIcons.camera),
              title: const Text('拍照'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.photo),
              title: const Text('从相册选择'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 90,
      );
      if (file == null || !context.mounted) return;
      final storage = ref.read(imageStorageServiceProvider);
      final savedPath = await storage.saveImage(File(file.path));
      if (!context.mounted) return;
      ref.read(currentQuestionProvider.notifier).state = question;
      context.push(
        '/capture/crop?for=reattach'
        '&questionId=${Uri.encodeComponent(question.id)}'
        '&src=${Uri.encodeComponent(savedPath)}',
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('获取图片失败: $e')));
    }
  }

  /// 导出单道错题 PDF
  Future<void> _exportSingle(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final options = await showPdfExportOptionsDialog(context,
          questionCount: 1);
      if (options == null || !context.mounted) return;
      final service = PdfExportService();
      final path = await service.exportQuestions(
        [question],
        answerImages: options.content == PdfContentMode.questionOnly
            ? const <String, String>{}
            : ref.read(answerImagesProvider),
        style: options.style,
        content: options.content,
        answerSpace: options.answerSpace,
        answerLayout: options.answerLayout,
      );
      final String shareText = question.sourceNote.trim().isNotEmpty
          ? question.sourceNote.trim()
          : '错题 PDF';
      await Share.shareXFiles(
        [XFile(path)],
        subject: '错题PDF',
        text: shareText.length > 30 ? '${shareText.substring(0, 30)}…' : shareText,
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('导出失败: $e')));
    }
  }

  _ConsistencyNoticeData? _consistencyNotice(AnalysisResult result) {
    switch (result.consistencyStatus) {
      case AnalysisConsistencyStatus.repaired:
        if (result.visualAssumptionStatus ==
            VisualAssumptionStatus.needsReview) {
          return _ConsistencyNoticeData(
            text: result.consistencyNote.isNotEmpty
                ? result.consistencyNote
                : 'AI 已复核答案；图中关键标注含义仍需核对',
            icon: CupertinoIcons.exclamationmark_triangle,
            color: const Color(0xFFEA580C),
            background: const Color(0xFFFFF7ED),
          );
        }
        return const _ConsistencyNoticeData(
          text: 'AI 已复核并修正答案',
          icon: CupertinoIcons.checkmark_shield,
          color: Color(0xFF16A34A),
          background: Color(0xFFEFFDF5),
        );
      case AnalysisConsistencyStatus.needsReview:
        if (result.visualAssumptionStatus ==
            VisualAssumptionStatus.needsReview) {
          return _ConsistencyNoticeData(
            text: result.consistencyNote.isNotEmpty
                ? result.consistencyNote
                : '图中关键标注含义需核对，当前为可能解法',
            icon: CupertinoIcons.exclamationmark_triangle,
            color: const Color(0xFFEA580C),
            background: const Color(0xFFFFF7ED),
          );
        }
        return const _ConsistencyNoticeData(
          text: '答案与步骤可能不一致，请核对',
          icon: CupertinoIcons.exclamationmark_triangle,
          color: Color(0xFFEA580C),
          background: Color(0xFFFFF7ED),
        );
      case AnalysisConsistencyStatus.unchecked:
      case AnalysisConsistencyStatus.consistent:
      case AnalysisConsistencyStatus.unverifiable:
        return null;
    }
  }

  String _masteryLabel(MasteryLevel level) {
    switch (level) {
      case MasteryLevel.newQuestion:
        return '待复习';
      case MasteryLevel.reviewing:
        return '待复习';
      case MasteryLevel.mastered:
        return '已掌握';
    }
  }

  Color _masteryColor(BuildContext context, MasteryLevel level) {
    final colorScheme = Theme.of(context).colorScheme;
    switch (level) {
      case MasteryLevel.newQuestion:
        return colorScheme.onSurfaceVariant;
      case MasteryLevel.reviewing:
        return const Color(0xFFD97706);
      case MasteryLevel.mastered:
        return const Color(0xFF16A34A);
    }
  }

  String? _batchLabel(QuestionRecord question) {
    if (question.parentQuestionId == null && question.rootQuestionId == null) {
      return null;
    }
    final order = question.splitOrder;
    return order == null ? '拍照批次' : '拍照批次 · 第 $order 题';
  }

  /// 单模块保存：把 AI 结果的某一段替换成人工修改后的内容。
  Future<void> _saveAnalysisResult(
    WidgetRef ref,
    QuestionRecord question,
    AnalysisResult next,
  ) async {
    final updated = question.copyWith(analysisResult: next);
    await ref.read(questionRepositoryProvider).update(updated);
    if (!mounted) return;
    ref.read(currentQuestionProvider.notifier).state = updated;
    invalidateQuestionList(ref);
  }

  /// 编辑单个文字模块（正确答案 / 易错点 / 学习建议）。
  /// 内容通常有多行，用小弹窗改不动，统一走大半屏编辑器。
  Future<void> _editAnalysisText(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question, {
    required String title,
    required String initial,
    String? helper,
    bool showLineCount = false,
    required AnalysisResult Function(String value) onSaved,
  }) async {
    final String? value = await showMultilineEditorSheet(
      context,
      title: title,
      initialValue: initial,
      helper: helper,
      showLineCount: showLineCount,
    );
    if (value == null) return;
    if (value == initial.trim()) return;
    if (!mounted) return;
    await _saveAnalysisResult(ref, question, onSaved(value));
  }

  /// 编辑解题步骤：一行一步，空行自动忽略。
  Future<void> _editAnalysisSteps(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question,
    List<String> steps,
  ) {
    return _editAnalysisText(
      context,
      ref,
      question,
      title: '解题步骤',
      initial: steps.join('\n'),
      helper: '一行一步，空行自动忽略',
      showLineCount: true,
      onSaved: (value) => question.analysisResult!.copyWith(
        steps: _splitLines(value),
      ),
    );
  }

  Future<void> _editKnowledgePoints(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question,
    List<String> points,
  ) {
    return _editAnalysisText(
      context,
      ref,
      question,
      title: '知识点',
      initial: points.join('\n'),
      helper: '一行一个知识点',
      onSaved: (value) => question.analysisResult!.copyWith(
        knowledgePoints: _splitLines(value),
      ),
    );
  }

  List<String> _splitLines(String value) => value
      .split(RegExp(r'[\r\n]+'))
      .map((String line) => line.trim())
      .where((String line) => line.isNotEmpty)
      .toList();

  /// 删除（清空）单个 AI 模块，其余模块保持不动。
  Future<void> _clearAnalysisModule(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question, {
    required String moduleLabel,
    required AnalysisResult Function() onCleared,
  }) async {
    final bool confirmed = await showAppleConfirmDialog(
      context,
      title: '删除$moduleLabel',
      message: '只清空这一块内容，其他解析不受影响。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    await _saveAnalysisResult(ref, question, onCleared());
  }

  Future<void> _editQuestion(
      BuildContext context, WidgetRef ref, QuestionRecord question) async {
    final String? note = await showMultilineEditorSheet(
      context,
      title: '题目',
      initialValue: question.sourceNote,
      hintText: '如 A1.1、模拟卷三第 8 题',
      minLines: 2,
      maxLines: 4,
    );
    if (note == null) return;
    if (!mounted || note == question.sourceNote.trim()) return;
    final updated = question.copyWith(sourceNote: note);
    await ref.read(questionRepositoryProvider).update(updated);
    if (!mounted) return;
    ref.read(currentQuestionProvider.notifier).state = updated;
    invalidateQuestionList(ref);
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, QuestionRecord question) async {
    final bool ok = await showAppleConfirmDialog(
      context,
      title: '删除错题',
      message: '删除后无法恢复，确定要删除这道错题吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await ref.read(questionRepositoryProvider).delete(question.id);
    invalidateQuestionList(ref);
    if (context.mounted) context.go('/notebook');
  }

  /// 合并后的全部标签（AI 标签 + 自定义标签，去重保序）。
  List<String> _allTagsOf(QuestionRecord question) {
    final Set<String> seen = <String>{};
    return <String>[
      ...question.aiTags,
      ...question.customTags,
    ].map((String t) => t.trim()).where((String t) {
      return t.isNotEmpty && seen.add(t);
    }).toList();
  }

  /// 删除标签：不再区分 AI 标签 / 自定义标签，统一从两个列表里移除。
  Future<void> _removeTag(
    BuildContext context,
    WidgetRef ref,
    QuestionRecord question,
    String tag,
  ) async {
    final bool confirmed = await showAppleConfirmDialog(
      context,
      title: '删除标签',
      message: '确定删除标签「$tag」吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed) return;

    final updated = question.copyWith(
      aiTags: question.aiTags.where((t) => t != tag).toList(),
      customTags: question.customTags.where((t) => t != tag).toList(),
    );
    await ref.read(questionRepositoryProvider).update(updated);
    ref.read(currentQuestionProvider.notifier).state = updated;
    invalidateQuestionList(ref);
  }

  /// 修改标签名称（AI 标签与自定义标签统一处理）。
  void _editTag(BuildContext context, WidgetRef ref, QuestionRecord question,
      String oldTag) {
    final controller = TextEditingController(text: oldTag);
    showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('修改标签'),
        content: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: CupertinoTextField(
            controller: controller,
            autofocus: true,
            placeholder: '输入标签名称',
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            style: const TextStyle(fontSize: 14),
            decoration: BoxDecoration(
              color: CupertinoColors.systemBackground.resolveFrom(ctx),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: CupertinoColors.separator.resolveFrom(ctx),
                width: 0.5,
              ),
            ),
          ),
        ),
        actions: <Widget>[
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () async {
              final String next = controller.text.trim();
              if (next.isEmpty || next == oldTag) {
                Navigator.pop(ctx);
                return;
              }
              if (_allTagsOf(question).contains(next)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('标签已存在')),
                );
                return;
              }
              Navigator.pop(ctx);
              List<String> replaceAll(List<String> src) {
                final List<String> out = <String>[];
                for (final String t in src) {
                  final String v = t == oldTag ? next : t;
                  if (!out.contains(v)) out.add(v);
                }
                return out;
              }

              final updated = question.copyWith(
                aiTags: replaceAll(question.aiTags),
                customTags: replaceAll(question.customTags),
              );
              await ref.read(questionRepositoryProvider).update(updated);
              if (!mounted) return;
              ref.read(currentQuestionProvider.notifier).state = updated;
              invalidateQuestionList(ref);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _showAddTagDialog(
      BuildContext context, WidgetRef ref, QuestionRecord question) {
    final controller = TextEditingController();
    showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('添加标签'),
        content: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CupertinoTextField(
                controller: controller,
                autofocus: true,
                placeholder: '输入标签名称',
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                style: const TextStyle(fontSize: 14),
                decoration: BoxDecoration(
                  color: CupertinoColors.systemBackground.resolveFrom(ctx),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: CupertinoColors.separator.resolveFrom(ctx),
                    width: 0.5,
                  ),
                ),
              ),
              if (_allTagsOf(question).isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text('已有标签',
                    style: TextStyle(
                        fontSize: 11,
                        color: CupertinoColors.secondaryLabel
                            .resolveFrom(ctx))),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: _allTagsOf(question)
                      .map((t) => _dialogTagChip(t, Colors.indigo))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () async {
              final tag = controller.text.trim();
              if (tag.isEmpty) return;

              // 检查是否已存在（去重）
              final allTags = _allTagsOf(question);
              if (allTags.contains(tag)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('标签已存在')),
                );
                return;
              }

              Navigator.pop(ctx);
              final newTags = [...question.customTags, tag];
              final updated = question.copyWith(customTags: newTags);
              await ref.read(questionRepositoryProvider).update(updated);
              if (!mounted) return;
              ref.read(currentQuestionProvider.notifier).state = updated;
              invalidateQuestionList(ref);
            },
            child: const Text('添加'),
          ),
        ],
      ),
    );
  }

  Widget _dialogTagChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label, style: TextStyle(fontSize: 12, color: color)),
    );
  }

  void _showFullImage(BuildContext context, String imagePath) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            title: const Text('原图'),
          ),
          body: Center(
            child: InteractiveViewer(
              child: Image.file(File(imagePath)),
            ),
          ),
        ),
      ),
    );
  }
}

class _AskAiCard extends ConsumerStatefulWidget {
  const _AskAiCard({required this.current});

  final QuestionRecord current;

  @override
  ConsumerState<_AskAiCard> createState() => _AskAiCardState();
}

class _AskAiMessage {
  const _AskAiMessage({
    required this.role,
    required this.content,
    required this.createdAt,
  });

  final String role;
  final String content;
  final DateTime createdAt;
}

class _AskAiCardState extends ConsumerState<_AskAiCard> {
  final TextEditingController _controller = TextEditingController();
  final List<_AskAiMessage> _messages = <_AskAiMessage>[];
  bool _isExpanded = false;
  bool _isSending = false;
  bool _isLoadingHistory = true;
  int _historyLoadToken = 0;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void didUpdateWidget(covariant _AskAiCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.current.id != widget.current.id) {
      _loadHistory();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final token = ++_historyLoadToken;
    setState(() {
      _isLoadingHistory = true;
      _messages.clear();
    });

    try {
      final stored = await ref
          .read(aiConversationRepositoryProvider)
          .getByQuestionId(widget.current.id);
      if (!mounted || token != _historyLoadToken) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(stored.map((message) => _AskAiMessage(
                role: message.role == AiConversationRole.assistant
                    ? 'assistant'
                    : 'user',
                content: message.content,
                createdAt: message.createdAt,
              )));
        _isLoadingHistory = false;
      });
    } catch (e) {
      if (!mounted || token != _historyLoadToken) return;
      setState(() => _isLoadingHistory = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('读取 AI 答疑历史失败：$e')),
      );
    }
  }

  Future<void> _sendQuestion() async {
    final question = _controller.text.trim();
    if (question.isEmpty || _isSending) return;
    final askedAt = DateTime.now();
    final userMessage = _AskAiMessage(
      role: 'user',
      content: question,
      createdAt: askedAt,
    );

    setState(() {
      _isSending = true;
      _messages.add(userMessage);
      _controller.clear();
    });

    try {
      final answer = await ref
          .read(aiLearningTaskCoordinatorProvider)
          .answerQuestionFollowUp(
            question: widget.current,
            userQuestion: question,
            history: _messages
                .take(_messages.length - 1)
                .map((message) => AiFollowUpMessage(
                      role: message.role == 'assistant' ? 'assistant' : 'user',
                      content: message.content,
                    ))
                .toList(),
          );
      if (!mounted) return;
      final answeredAt = DateTime.now();
      final assistantMessage = _AskAiMessage(
        role: 'assistant',
        content: answer,
        createdAt: answeredAt,
      );

      await ref.read(aiConversationRepositoryProvider).insertAll(
        <AiConversationMessage>[
          _toStoredMessage(userMessage, suffix: 'u'),
          _toStoredMessage(assistantMessage, suffix: 'a'),
        ],
      );
      if (!mounted) return;
      setState(() {
        _messages.add(assistantMessage);
        _isSending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('AI 答疑失败：$e')),
      );
    }
  }

  AiConversationMessage _toStoredMessage(
    _AskAiMessage message, {
    required String suffix,
  }) {
    return AiConversationMessage(
      id: '${widget.current.id}-${message.createdAt.microsecondsSinceEpoch}-$suffix',
      questionId: widget.current.id,
      role: message.role == 'assistant'
          ? AiConversationRole.assistant
          : AiConversationRole.user,
      content: message.content,
      createdAt: message.createdAt,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const accent = Color(0xFF0F766E);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.18 : 0.1),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(CupertinoIcons.chat_bubble_2,
                    size: 16, color: accent),
              ),
              const SizedBox(width: 10),
              Text('AI 答疑',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface)),
              const Spacer(),
              Text(_messages.isEmpty ? '可追问' : '${_messages.length ~/ 2} 轮',
                  style: TextStyle(
                      fontSize: 12, color: colorScheme.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '追问会自动带上题目与解析。',
            style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                setState(() => _isExpanded = !_isExpanded);
              },
              icon: const Icon(CupertinoIcons.chat_bubble_text),
              label: Text(_isExpanded ? '收起追问' : '追问这道题'),
            ),
          ),
          if (_isExpanded) ...<Widget>[
            const SizedBox(height: 14),
            if (_isLoadingHistory) ...<Widget>[
              Row(
                children: <Widget>[
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '正在读取历史追问...',
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (_messages.isNotEmpty) ...<Widget>[
              ..._messages.map((message) => _AskAiMessageBubble(
                    message: message,
                  )),
              const SizedBox(height: 4),
            ],
            TextField(
              controller: _controller,
              minLines: 3,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                hintText: '哪里没看懂？可以继续追问哦～',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isSending ? null : _sendQuestion,
                icon: _isSending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(CupertinoIcons.paperplane_fill),
                label: Text(_isSending ? '正在回答...' : '发送追问'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AskAiMessageBubble extends StatelessWidget {
  const _AskAiMessageBubble({required this.message});

  final _AskAiMessage message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isUser
        ? colorScheme.primary.withValues(alpha: isDark ? 0.18 : 0.1)
        : isDark
            ? colorScheme.surface
            : const Color(0xFFF8FAFC);
    final borderColor = isUser
        ? colorScheme.primary.withValues(alpha: 0.22)
        : colorScheme.outlineVariant;
    final align = isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start;

    return Column(
      crossAxisAlignment: align,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 2, right: 2, bottom: 4),
          child: Text(
            isUser ? '你' : 'AI 解答',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color:
                  isUser ? colorScheme.primary : colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          constraints: BoxConstraints(
            maxWidth: isUser ? 360 : double.infinity,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: isUser
              ? Text(
                  message.content,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: colorScheme.onSurface,
                  ),
                )
              : _AskAiAnswerView(content: message.content),
        ),
      ],
    );
  }
}

class _AskAiAnswerView extends StatelessWidget {
  const _AskAiAnswerView({required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final blocks = _splitAnswerBlocks(_normalizeAnswerContent(content));

    if (blocks.isEmpty) {
      return Text(
        '',
        style: TextStyle(
          fontSize: 14,
          height: 1.55,
          color: colorScheme.onSurface,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks.asMap().entries.map((entry) {
        final block = entry.value;
        final isFormula = _isDisplayFormulaBlock(block);
        final child = isFormula
            ? Container(
                width: double.infinity,
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: MathContentView(
                  _displayFormulaForMathView(block),
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.45,
                    color: colorScheme.onSurface,
                  ),
                ),
              )
            : _AskAiTextBlock(block: block);

        if (entry.key == blocks.length - 1) return child;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: child,
        );
      }).toList(),
    );
  }

  static List<String> _splitAnswerBlocks(String text) {
    final normalized = text.trim();
    if (normalized.isEmpty) return const <String>[];
    return normalized
        .split(RegExp(r'\n\s*\n'))
        .map((block) => block.trim())
        .where((block) => block.isNotEmpty)
        .toList();
  }

  static bool _isDisplayFormulaBlock(String block) {
    final trimmed = block.trim();
    if (RegExp(r'^\\\[[\s\S]*\\\]$').hasMatch(trimmed) ||
        RegExp(r'^\$\$[\s\S]*\$\$$').hasMatch(trimmed)) {
      return true;
    }
    if (RegExp(r'^\\\([\s\S]*\\\)$').hasMatch(trimmed) ||
        RegExp(r'^\$[^\$]+\$$').hasMatch(trimmed)) {
      return RegExp(r'[=+\-*/^]|\\frac|\\sqrt|\\times|\\begin')
          .hasMatch(trimmed);
    }
    if (trimmed.length > 80 || trimmed.contains(RegExp(r'[\u4e00-\u9fa5]'))) {
      return false;
    }
    return RegExp(r'[=<>]|\\frac|\\sqrt|\\begin|\^').hasMatch(trimmed) &&
        RegExp(r'^[A-Za-z0-9\\{}\[\]().,，:：;；+\-*/=<>_^|\s]+$')
            .hasMatch(trimmed);
  }

  static String _displayFormulaForMathView(String block) {
    final trimmed = block.trim();
    if (RegExp(r'^\\\[[\s\S]*\\\]$').hasMatch(trimmed) ||
        RegExp(r'^\$\$[\s\S]*\$\$$').hasMatch(trimmed)) {
      return trimmed;
    }
    if (RegExp(r'^\\\([\s\S]*\\\)$').hasMatch(trimmed)) {
      return '\\[${trimmed.substring(2, trimmed.length - 2).trim()}\\]';
    }
    if (RegExp(r'^\$[^\$]+\$$').hasMatch(trimmed)) {
      return '\\[${trimmed.substring(1, trimmed.length - 1).trim()}\\]';
    }
    return '\\[$trimmed\\]';
  }

  static String _normalizeAnswerContent(String value) {
    var text = value.replaceAll('\r\n', '\n').trim();
    text = text.replaceAllMapped(
      RegExp(r'\\\[\s*([\s\S]*?)\s*\\\]'),
      (match) => '\n\n\\[${match.group(1)!.trim()}\\]\n\n',
    );
    text = text.replaceAllMapped(
      RegExp(r'\$\$\s*([\s\S]*?)\s*\$\$'),
      (match) => '\n\n\$\$${match.group(1)!.trim()}\$\$\n\n',
    );
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return text;
  }
}

class _AskAiTextBlock extends StatelessWidget {
  const _AskAiTextBlock({required this.block});

  final String block;

  @override
  Widget build(BuildContext context) {
    final normalized = block.trim();
    if (_isBulletBlock(normalized)) {
      return _AskAiBulletList(block: normalized);
    }

    final colorScheme = Theme.of(context).colorScheme;
    final heading = _headingText(normalized);
    if (heading != null) {
      return _AskAiInlineText(
        heading,
        style: TextStyle(
          fontSize: 14,
          height: 1.45,
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurface,
        ),
      );
    }

    return _AskAiInlineText(
      normalized.replaceAll(RegExp(r'\s*\n\s*'), ' '),
      style: TextStyle(
        fontSize: 14,
        height: 1.62,
        color: colorScheme.onSurface,
      ),
    );
  }

  static bool _isBulletBlock(String value) {
    final lines = value
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return false;
    return lines
        .every((line) => RegExp(r'^([-*•]\s+|\d+[.)、]\s+)').hasMatch(line));
  }

  static String? _headingText(String value) {
    final markdownHeading = RegExp(r'^\s{0,3}#{1,4}\s+(.+)$').firstMatch(value);
    if (markdownHeading != null) return markdownHeading.group(1)!.trim();
    if (!value.contains('\n') && value.length <= 18 && value.endsWith('：')) {
      return value;
    }
    return null;
  }
}

class _AskAiBulletList extends StatelessWidget {
  const _AskAiBulletList({required this.block});

  final String block;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final lines = block
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.map((line) {
        final text =
            line.replaceFirst(RegExp(r'^([-*•]\s+|\d+[.)、]\s+)'), '').trim();
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.75),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _AskAiInlineText(
                  text,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.55,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _AskAiInlineText extends StatelessWidget {
  const _AskAiInlineText(
    this.text, {
    required this.style,
  });

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: _inlineSpans(text, style)),
      style: style,
    );
  }

  static List<InlineSpan> _inlineSpans(String value, TextStyle style) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'\\\(([\s\S]*?)\\\)|(?<!\\)\$([^\$]+)\$');
    var cursor = 0;
    for (final match in pattern.allMatches(value)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: value.substring(cursor, match.start)));
      }
      final formula = match.group(1) ?? match.group(2) ?? '';
      spans.add(TextSpan(
        text: _inlineFormulaToReadable(formula),
        style: style.copyWith(fontWeight: FontWeight.w500),
      ));
      cursor = match.end;
    }
    if (cursor < value.length) {
      spans.add(TextSpan(text: value.substring(cursor)));
    }
    return spans;
  }

  static String _inlineFormulaToReadable(String value) {
    var text = value.trim();
    text = text
        .replaceAll(r'\left', '')
        .replaceAll(r'\right', '')
        .replaceAll(r'\,', ' ')
        .replaceAll(r'\;', ' ')
        .replaceAll(r'\quad', ' ')
        .replaceAll(r'\qquad', ' ')
        .replaceAllMapped(
          RegExp(r'\\mathrm\{([^}]*)\}'),
          (match) => match.group(1)!,
        )
        .replaceAllMapped(
          RegExp(r'\\text\{([^}]*)\}'),
          (match) => match.group(1)!,
        )
        .replaceAllMapped(
          RegExp(r'\\frac\{([^}]*)\}\{([^}]*)\}'),
          (match) => '${match.group(1)!}/${match.group(2)!}',
        )
        .replaceAllMapped(
          RegExp(r'\\sqrt\{([^}]*)\}'),
          (match) => '√${match.group(1)!}',
        )
        .replaceAll(r'\times', '×')
        .replaceAll(r'\cdot', '·')
        .replaceAll(r'\div', '÷')
        .replaceAll(r'\pm', '±')
        .replaceAll(r'\mp', '∓')
        .replaceAll(r'\leq', '≤')
        .replaceAll(r'\geq', '≥')
        .replaceAll(r'\neq', '≠')
        .replaceAll(r'\approx', '≈')
        .replaceAll(r'\angle', '∠')
        .replaceAll(r'\triangle', '△')
        .replaceAll(r'\circ', '°')
        .replaceAll(r'\pi', 'π')
        .replaceAll(r'\Delta', 'Δ')
        .replaceAll(r'\alpha', 'α')
        .replaceAll(r'\beta', 'β')
        .replaceAll(r'\gamma', 'γ')
        .replaceAll(r'\theta', 'θ');
    text = text.replaceAllMapped(
      RegExp(r'\^\{?([0-9+\-]+)\}?'),
      (match) => _superscript(match.group(1)!),
    );
    text = text.replaceAllMapped(
      RegExp(r'_\{?([0-9+\-]+)\}?'),
      (match) => _subscript(match.group(1)!),
    );
    return text
        .replaceAll('{', '')
        .replaceAll('}', '')
        .replaceAll(r'\ ', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _superscript(String value) {
    const map = <String, String>{
      '0': '⁰',
      '1': '¹',
      '2': '²',
      '3': '³',
      '4': '⁴',
      '5': '⁵',
      '6': '⁶',
      '7': '⁷',
      '8': '⁸',
      '9': '⁹',
      '+': '⁺',
      '-': '⁻',
    };
    return value.split('').map((char) => map[char] ?? char).join();
  }

  static String _subscript(String value) {
    const map = <String, String>{
      '0': '₀',
      '1': '₁',
      '2': '₂',
      '3': '₃',
      '4': '₄',
      '5': '₅',
      '6': '₆',
      '7': '₇',
      '8': '₈',
      '9': '₉',
      '+': '₊',
      '-': '₋',
    };
    return value.split('').map((char) => map[char] ?? char).join();
  }
}

/// 「复习记录」卡片：手动记录每次复习的结果（熟悉/模糊/忘记），
/// 记录进入该题的复习历史，可修改或删除（防点错）。
class _ReviewLogCard extends ConsumerStatefulWidget {
  const _ReviewLogCard({required this.current, this.onChanged});

  final QuestionRecord current;

  /// 复习记录变更后通知外层重建（顶部状态标签依赖最新的掌握状态）。
  final VoidCallback? onChanged;

  @override
  ConsumerState<_ReviewLogCard> createState() => _ReviewLogCardState();
}

class _ReviewLogCardState extends ConsumerState<_ReviewLogCard> {
  bool _busy = false;

  /// 复习记录变更后统一刷新：题目快照 → 复习记录 → 列表 → 外层重建。
  ///
  /// 掌握状态由复习记录派生，但记录重新加载的那一小段时间会用题目快照兜底，
  /// 所以快照也得刷成最新的，否则顶部标签会闪一下旧状态。
  Future<void> _afterChange() async {
    if (!mounted) return;
    final updated =
        await ref.read(questionRepositoryProvider).getById(widget.current.id);
    if (!mounted) return;
    if (updated != null) {
      ref.read(currentQuestionProvider.notifier).state = updated;
    }
    ref.invalidate(questionReviewLogsProvider(widget.current.id));
    invalidateQuestionList(ref);
    widget.onChanged?.call();
  }

  Future<void> _record() async {
    final result = await _pickResult(title: '这次复习的结果');
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(reviewLogServiceProvider)
          .record(widget.current.id, result);
      await _afterChange();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已记录：${result.label}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('记录失败: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editLog(ReviewLog log) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(
                '${_formatLogTime(log.reviewedAt)} 的记录',
                style: Theme.of(ctx)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 4),
            for (final r in ReviewResult.values)
              ListTile(
                leading: Icon(CupertinoIcons.circle_fill,
                    size: 12, color: r.color),
                title: Text(
                  r.label,
                  style: TextStyle(
                    color: r == log.result
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                    fontWeight:
                        r == log.result ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
                trailing: r == log.result
                    ? Icon(CupertinoIcons.checkmark_alt,
                        color: Theme.of(ctx).colorScheme.primary)
                    : null,
                onTap: () => Navigator.pop(ctx, 'set:${r.name}'),
              ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(CupertinoIcons.trash, color: Colors.red),
              title: const Text('删除这条记录',
                  style: TextStyle(color: Colors.red)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final service = ref.read(reviewLogServiceProvider);
      if (action == 'delete') {
        await service.remove(log);
      } else {
        final result =
            ReviewResult.values.firstWhere((r) => r.name == action.split(':')[1]);
        await service.updateResult(log, result);
      }
      await _afterChange();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(action == 'delete' ? '已删除该记录' : '已更正结果')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('操作失败: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<ReviewResult?> _pickResult({required String title}) async {
    return showModalBottomSheet<ReviewResult>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Text(
                title,
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: ReviewResult.values.map((r) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: _ResultButton(
                        result: r,
                        onTap: () => Navigator.pop(ctx, r),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  String _formatLogTime(DateTime time) {
    final now = DateTime.now();
    final sameDay = now.year == time.year &&
        now.month == time.month &&
        now.day == time.day;
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    if (sameDay) return '今天 $hh:$mm';
    return '${time.month}月${time.day}日 $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final logsAsync =
        ref.watch(questionReviewLogsProvider(widget.current.id));

    return _InfoCard(
      icon: CupertinoIcons.arrow_2_circlepath,
      iconColor: const Color(0xFF0EA5E9),
      bg: const Color(0xFFF0F9FF),
      border: const Color(0xFFBAE6FD),
      title: '复习记录',
      titleColor: const Color(0xFF0369A1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          logsAsync.when(
            data: (logs) {
              final latest = logs.isEmpty ? null : logs.first.reviewedAt;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    logs.isEmpty
                        ? '还没有复习记录'
                        : '已复习 ${logs.length} 次 · 最近 ${_formatLogTime(latest!)}',
                    style: TextStyle(
                        fontSize: 12, color: colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _record,
                      icon: const Icon(CupertinoIcons.add),
                      label: const Text('记录一次复习'),
                    ),
                  ),
                  if (logs.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    for (final log in logs.take(10))
                      InkWell(
                        onTap: _busy ? null : () => _editLog(log),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 8),
                          child: Row(
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color:
                                      log.result.color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  log.result.label,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: log.result.color,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _formatLogTime(log.reviewedAt),
                                style: TextStyle(
                                    fontSize: 12,
                                    color: colorScheme.onSurfaceVariant),
                              ),
                              const Spacer(),
                              Icon(CupertinoIcons.pencil,
                                  size: 14,
                                  color: colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.6)),
                            ],
                          ),
                        ),
                      ),
                    if (logs.length > 10)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '仅显示最近 10 条，点击任意一条可更正/删除',
                          style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant),
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '点击任意一条可更正结果或删除',
                          style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ],
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                  child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))),
            ),
            error: (e, _) => Text('加载失败: $e',
                style: TextStyle(fontSize: 12, color: colorScheme.error)),
          ),
        ],
      ),
    );
  }
}

class _ResultButton extends StatelessWidget {
  const _ResultButton({required this.result, required this.onTap});

  final ReviewResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: result.color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: result.color.withValues(alpha: 0.4)),
        ),
        child: Column(
          children: <Widget>[
            Icon(
              switch (result) {
                ReviewResult.familiar => CupertinoIcons.checkmark_circle,
                ReviewResult.vague => CupertinoIcons.question_circle,
                ReviewResult.forgot => CupertinoIcons.xmark_circle,
              },
              color: result.color,
              size: 26,
            ),
            const SizedBox(height: 6),
            Text(
              result.label,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: result.color),
            ),
          ],
        ),
      ),
    );
  }
}

class _PracticeSummaryCard extends ConsumerStatefulWidget {
  const _PracticeSummaryCard({required this.current});

  final QuestionRecord current;

  @override
  ConsumerState<_PracticeSummaryCard> createState() =>
      _PracticeSummaryCardState();
}

class _PracticeSummaryCardState extends ConsumerState<_PracticeSummaryCard> {
  bool _isGenerating = false;
  String? _statusMessage;
  bool _statusIsError = false;
  String? _lastSyncedCompletedExerciseJobId;

  Future<void> _generateAndStartPractice({bool forceNew = false}) async {
    if (_isGenerating) return;

    final current = widget.current;
    if (current.savedExercises.isNotEmpty && !forceNew) {
      _startPractice(current);
      return;
    }

    setState(() {
      _isGenerating = true;
      _statusMessage = '正在生成练习题，请稍等...';
      _statusIsError = false;
    });
    try {
      final exercises = await ref
          .read(aiLearningTaskCoordinatorProvider)
          .generateExercisesForQuestion(current, forceNew: forceNew);
      if (!mounted) return;

      if (exercises.isEmpty ||
          (forceNew && exercises.length <= current.savedExercises.length)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('暂未生成可用练习，请稍后重试')),
        );
        setState(() {
          _isGenerating = false;
          _statusMessage = '这次没有生成可用练习，可以稍后重试。';
          _statusIsError = true;
        });
        return;
      }

      final latest =
          await ref.read(questionRepositoryProvider).getById(current.id);
      final updated = (latest ?? current).copyWith(savedExercises: exercises);
      await ref.read(questionRepositoryProvider).update(updated);
      if (!mounted) return;

      ref.read(currentQuestionProvider.notifier).state = updated;
      invalidateQuestionList(ref);
      final latestGeneratedRound = latestExerciseRound(exercises);
      final generatedCount = latestGeneratedRound.isEmpty
          ? exercises.length
          : latestGeneratedRound.length;
      setState(() {
        _isGenerating = false;
        _statusMessage = '已生成 $generatedCount 道练习题，可以开始练习。';
        _statusIsError = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('举一反三已生成，可以开始练习')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isGenerating = false;
        _statusMessage = '生成失败，请检查网络或稍后重试。';
        _statusIsError = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('举一反三生成失败：$e')),
      );
    }
  }

  void _startPractice(QuestionRecord current) {
    ref.read(currentPracticeContextProvider.notifier).state = PracticeContext(
      source: PracticeContextSource.notebook,
      returnRoute: '/notebook/question/${current.id}',
    );
    ref.read(currentQuestionProvider.notifier).state = current;
    context.push('/exercise/practice');
  }

  Future<void> _syncCompletedExerciseJob(AnalysisJob job) async {
    if (_lastSyncedCompletedExerciseJobId == job.id) return;
    _lastSyncedCompletedExerciseJobId = job.id;

    final latest =
        await ref.read(questionRepositoryProvider).getById(widget.current.id);
    if (!mounted || latest == null || latest.savedExercises.isEmpty) return;

    ref.read(currentQuestionProvider.notifier).state = latest;
    invalidateQuestionList(ref);
    setState(() {
      _isGenerating = false;
      _statusMessage = '已生成 ${latest.savedExercises.length} 道练习题，可以开始练习。';
      _statusIsError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.current;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasExercises = current.savedExercises.isNotEmpty;
    final latestRound = latestExerciseRound(current.savedExercises);
    final latestRoundCompleted =
        isLatestExerciseRoundCompleted(current.savedExercises);
    final generationJob =
        ref.watch(_exerciseGenerationJobProvider(current.id)).valueOrNull;
    ref.listen<AsyncValue<AnalysisJob?>>(
      _exerciseGenerationJobProvider(current.id),
      (_, next) {
        final job = next.valueOrNull;
        if (job?.status == AnalysisJobStatus.completed) {
          unawaited(_syncCompletedExerciseJob(job!));
        }
      },
    );
    final isQueued = generationJob?.status == AnalysisJobStatus.queued;
    final isRunning = generationJob?.status == AnalysisJobStatus.running;
    final hasActiveGenerationJob = isQueued || isRunning;
    final isSubmitting = _isGenerating && generationJob == null;
    final isGenerating = isSubmitting || hasActiveGenerationJob;
    final jobStatusMessage = _exerciseGenerationStatusMessage(
      generationJob,
      hasExercises: hasExercises,
    );
    final effectiveStatusMessage = hasActiveGenerationJob
        ? jobStatusMessage
        : (_statusMessage ?? jobStatusMessage);
    final effectiveStatusIsError = (!hasActiveGenerationJob &&
            _statusIsError) ||
        generationJob?.status == AnalysisJobStatus.failed ||
        (generationJob?.status == AnalysisJobStatus.completed &&
            !hasExercises &&
            (generationJob?.resultJson?.contains('"exercises":[]') ?? false));
    final inlineStatusIsLoading = isSubmitting || isRunning;
    final answeredCount = latestRound.where((e) => e.isCorrect != null).length;
    final totalCount = latestRound.isNotEmpty
        ? latestRound.length
        : current.savedExercises.length;
    const accent = Color(0xFF6366F1);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(CupertinoIcons.arrow_2_circlepath,
                    size: 16, color: accent),
              ),
              const SizedBox(width: 10),
              Text('举一反三',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface)),
              const Spacer(),
              Text(
                hasExercises
                    ? '$answeredCount/$totalCount 已答'
                    : isQueued
                        ? '排队中'
                        : isGenerating
                            ? '生成中'
                            : generationJob?.status == AnalysisJobStatus.failed
                                ? '生成失败'
                                : '未生成',
                style: TextStyle(
                    fontSize: 12, color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            hasExercises
                ? latestRoundCompleted
                    ? '本轮练习已完成，可以再生成一组新的举一反三。'
                    : '已基于这道错题生成 $totalCount 道练习，继续完成剩余题目。'
                : '根据这道错题的题目、知识点和解析生成练习；宁可少生成，也不展示低质量练习。',
            style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: colorScheme.onSurfaceVariant),
          ),
          if (hasExercises) ...<Widget>[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _PracticeStatusChip(
                  icon: CupertinoIcons.square_list,
                  label: '$totalCount 题',
                  color: accent,
                ),
                _PracticeStatusChip(
                  icon: CupertinoIcons.check_mark_circled,
                  label: '$answeredCount 已答',
                  color: answeredCount == totalCount
                      ? const Color(0xFF059669)
                      : colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ],
          if (effectiveStatusMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            _PracticeInlineStatus(
              message: effectiveStatusMessage,
              isError: effectiveStatusIsError,
              isLoading: inlineStatusIsLoading,
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: isGenerating
                  ? null
                  : hasExercises
                      ? latestRoundCompleted
                          ? () => _generateAndStartPractice(forceNew: true)
                          : () => _startPractice(current)
                      : _generateAndStartPractice,
              icon: isQueued
                  ? const Icon(CupertinoIcons.clock)
                  : isGenerating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(hasExercises
                          ? CupertinoIcons.play_fill
                          : CupertinoIcons.add_circled),
              label: Text(isGenerating
                  ? isQueued
                      ? '排队中...'
                      : isSubmitting
                          ? '提交中...'
                          : '正在生成...'
                  : hasExercises
                      ? latestRoundCompleted
                          ? '再生成一组'
                          : '继续练习'
                      : '生成举一反三'),
            ),
          ),
          if (!hasExercises && !isGenerating) ...<Widget>[
            const SizedBox(height: 8),
            Center(
              child: Text(
                '生成练习不会影响原题解析。',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String? _exerciseGenerationStatusMessage(
    AnalysisJob? job, {
    required bool hasExercises,
  }) {
    if (job == null) return null;
    return switch (job.status) {
      AnalysisJobStatus.queued => '已加入 AI 队列，会在前面的任务完成后继续；你可以先返回首页继续使用。',
      AnalysisJobStatus.running => '正在生成练习题，请稍等...',
      AnalysisJobStatus.completed => hasExercises ? null : '这次没有生成可用练习，可以稍后重试。',
      AnalysisJobStatus.failed => '生成失败，请检查网络或稍后重试。',
      AnalysisJobStatus.cancelled => '生成任务已取消，可以重新生成。',
    };
  }
}

class _PracticeStatusChip extends StatelessWidget {
  const _PracticeStatusChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _PracticeInlineStatus extends StatelessWidget {
  const _PracticeInlineStatus({
    required this.message,
    required this.isError,
    required this.isLoading,
  });

  final String message;
  final bool isError;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = isError ? colorScheme.error : const Color(0xFF6366F1);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (isLoading)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: color,
              ),
            )
          else
            Icon(
              isError
                  ? CupertinoIcons.exclamationmark_triangle
                  : CupertinoIcons.check_mark_circled,
              size: 15,
              color: color,
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: isError ? colorScheme.error : colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 已删除的 AI 模块占位：点一下可以重新补写。
class _EmptyModuleHint extends StatelessWidget {
  const _EmptyModuleHint({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onAdd,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: Theme.of(context)
                  .colorScheme
                  .onSurfaceVariant
                  .withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(CupertinoIcons.plus,
                size: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Text('已清空，点此补写',
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

/// 单个 AI 解析模块的「更多」菜单：可单独编辑或删除这一块。
class _AnalysisModuleMenu extends StatelessWidget {
  const _AnalysisModuleMenu({
    required this.moduleLabel,
    required this.onEdit,
    required this.onDelete,
  });

  final String moduleLabel;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return AppleMoreButton<String>(
      title: moduleLabel,
      icon: CupertinoIcons.ellipsis,
      size: 18,
      actions: <AppleSheetAction<String>>[
        AppleSheetAction<String>(label: '编辑$moduleLabel', value: 'edit'),
        AppleSheetAction<String>(
          label: '删除$moduleLabel',
          value: 'delete',
          isDestructive: true,
        ),
      ],
      onSelected: (String action) {
        if (action == 'edit') onEdit();
        if (action == 'delete') onDelete();
      },
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.iconColor,
    required this.bg,
    required this.border,
    required this.title,
    required this.titleColor,
    this.child,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final Color bg;
  final Color border;
  final String title;
  final Color titleColor;
  final Widget? child;

  /// 标题行右侧的附加内容（如「更多」溢出菜单）
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surface : bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? iconColor.withValues(alpha: 0.28) : border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color:
                      isDark ? iconColor.withValues(alpha: 0.16) : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: iconColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? colorScheme.onSurface : titleColor)),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 10),
          if (child != null) child! else const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _ConsistencyNoticeData {
  const _ConsistencyNoticeData({
    required this.text,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String text;
  final IconData icon;
  final Color color;
  final Color background;
}

class _ConsistencyNotice extends StatelessWidget {
  const _ConsistencyNotice({required this.notice});

  final _ConsistencyNoticeData notice;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color:
            isDark ? notice.color.withValues(alpha: 0.14) : notice.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: notice.color.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(notice.icon, size: 15, color: notice.color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              notice.text,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: isDark
                    ? Theme.of(context).colorScheme.onSurface
                    : notice.color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchSiblingCard extends StatelessWidget {
  const _BatchSiblingCard(
      {required this.current, required this.group, required this.onSelect});

  final QuestionRecord current;
  final QuestionBatchGroup group;
  final void Function(QuestionRecord question) onSelect;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(CupertinoIcons.square_grid_2x2,
                  size: 16, color: colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text('同批题目',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant)),
              const SizedBox(width: 6),
              Text('${group.questions.length} 题',
                  style: TextStyle(
                      fontSize: 12, color: colorScheme.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: group.questions.map((question) {
              final selected = question.id == current.id;
              return GestureDetector(
                onTap: selected ? null : () => onSelect(question),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: selected ? colorScheme.primary : colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: selected
                            ? colorScheme.primary
                            : colorScheme.outlineVariant),
                  ),
                  child: Text(
                    _siblingLabel(question),
                    style: TextStyle(
                        fontSize: 12,
                        color: selected
                            ? colorScheme.onPrimary
                            : colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  String _siblingLabel(QuestionRecord question) {
    final order = question.splitOrder;
    return order == null ? '同批题' : '第 $order 题';
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.label,
    required this.bgColor,
    required this.textColor,
    this.onDeleted,
    this.onTap,
  });

  final String label;
  final Color bgColor;
  final Color textColor;

  /// 传入后会在标签右侧显示一个删除按钮，用于纠正打错的标签。
  final VoidCallback? onDeleted;

  /// 点击标签本体（如：修改标签名称）
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = context.isDarkMode;
    final fg = isDark ? colorScheme.onSurface : textColor;

    final Widget chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? textColor.withValues(alpha: 0.14) : bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark
              ? textColor.withValues(alpha: 0.24)
              : colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MathContentView(
            label,
            mode: MathContentViewMode.compact,
            style: TextStyle(
                fontSize: 12, color: fg, fontWeight: FontWeight.w500),
          ),
          if (onDeleted != null) ...<Widget>[
            const SizedBox(width: 2),
            GestureDetector(
              onTap: onDeleted,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Icon(CupertinoIcons.xmark, size: 11, color: fg),
              ),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return chip;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: chip,
    );
  }
}

/// 详情页顶部的「题目」栏位：只放人工填写的题目出处（如 A1.1），
/// 这里是错题本里认题的第一标识，点一下就能改。
class _QuestionTitleCard extends StatelessWidget {
  const _QuestionTitleCard({required this.note, required this.onTap});

  final String note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = context.isDarkMode;
    final String text = note.trim();
    final bool hasNote = text.isNotEmpty;

    final Widget content = Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: isDark
                  ? colorScheme.primary.withValues(alpha: 0.16)
                  : const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(CupertinoIcons.bookmark_fill,
                size: 15,
                color: isDark ? colorScheme.primary : const Color(0xFF4F46E5)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '题目',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: context.secondaryText),
                ),
                const SizedBox(height: 3),
                hasNote
                    ? Text(
                        text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: context.primaryText,
                        ),
                      )
                    : Text(
                        '点此填写，如 A1.1、模拟卷三第 8 题',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: context.secondaryText,
                        ),
                      ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(hasNote ? CupertinoIcons.pencil : CupertinoIcons.add,
              size: 16, color: context.secondaryText),
        ],
      ),
    );
    if (onTap == null) return content;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: content,
    );
  }
}

class _AnswerCard extends ConsumerStatefulWidget {
  const _AnswerCard({required this.current});

  final QuestionRecord current;

  @override
  ConsumerState<_AnswerCard> createState() => _AnswerCardState();
}

class _AnswerCardState extends ConsumerState<_AnswerCard> {
  bool _revealed = false;

  QuestionRecord get current => widget.current;

  Future<void> _pick(ImageSource source) async {
    // 已经有答案图时，这一步其实是「更换」——旧的会被覆盖掉，
    // 所以先确认一次，避免手滑点到大按钮就把答案冲没了。
    if (ref.read(answerImagesProvider)[current.id] != null) {
      final bool replace = await _confirmReplace();
      if (!replace || !mounted) return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: source,
        imageQuality: 90,
      );
      if (file == null || !mounted) return;
      // 先保存到应用目录，再裁剪，然后进入增强/去手写处理
      final storage = ref.read(imageStorageServiceProvider);
      final savedPath = await storage.saveImage(File(file.path));
      if (!mounted) return;
      context.push(
        '/capture/crop?for=answer'
        '&questionId=${Uri.encodeComponent(current.id)}'
        '&src=${Uri.encodeComponent(savedPath)}',
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('获取图片失败: $e')));
    }
  }

  /// 更换答案图前的二次确认（旧图不保留）
  Future<bool> _confirmReplace() {
    return showAppleConfirmDialog(
      context,
      title: '更换答案图？',
      message: '当前的答案图会被替换掉，原来的不会保留。',
      confirmLabel: '更换',
    );
  }

  /// 删除答案图前的二次确认
  Future<void> _confirmDelete() async {
    final bool confirmed = await showAppleConfirmDialog(
      context,
      title: '删除答案图？',
      message: '删除后需要重新拍照录入，无法撤销。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _revealed = false);
    await ref
        .read(answerImagesProvider.notifier)
        .removeAnswerImage(current.id);
  }

  void _showAnswerFullImage(BuildContext context, String imagePath) {
    showImageZoomViewer(context, imagePath, title: '标准答案');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final answerPath = ref.watch(answerImagesProvider)[widget.current.id];

    return _InfoCard(
      icon: CupertinoIcons.pencil_circle,
      iconColor: const Color(0xFF4F46E5),
      bg: const Color(0xFFEEF2FF),
      border: const Color(0xFFC7D2FE),
      title: '标准答案',
      titleColor: const Color(0xFF4338CA),
      // 删除是破坏性操作，收进右上角菜单，避免紧挨着「相册」被误点
      trailing: answerPath == null
          ? null
          : AppleMoreButton<String>(
              title: '标准答案',
              icon: CupertinoIcons.ellipsis,
              actions: const <AppleSheetAction<String>>[
                AppleSheetAction<String>(
                  label: '删除答案',
                  value: 'delete',
                  isDestructive: true,
                ),
              ],
              onSelected: (_) => _confirmDelete(),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (answerPath != null)
            GestureDetector(
              onTap: () {
                if (!_revealed) {
                  setState(() => _revealed = true);
                } else {
                  _showAnswerFullImage(context, answerPath);
                }
              },
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(
                        sigmaX: _revealed ? 0 : 14,
                        sigmaY: _revealed ? 0 : 14,
                      ),
                      child: Image.file(
                        File(answerPath),
                        width: double.infinity,
                        height: 180,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Text(
                          '答案图加载失败',
                          style:
                              TextStyle(color: colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ),
                  if (!_revealed)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(CupertinoIcons.eye,
                              size: 16, color: Colors.white),
                          SizedBox(width: 6),
                          Text('点击查看答案',
                              style: TextStyle(
                                  fontSize: 13, color: Colors.white)),
                        ],
                      ),
                    ),
                ],
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  '还没有标准答案，拍照录入',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              OutlinedButton.icon(
                icon: const Icon(CupertinoIcons.camera, size: 16),
                label: Text(answerPath == null ? '拍照添加' : '重拍'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => _pick(ImageSource.camera),
              ),
              OutlinedButton.icon(
                icon: const Icon(CupertinoIcons.photo, size: 16),
                label: const Text('相册'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => _pick(ImageSource.gallery),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
