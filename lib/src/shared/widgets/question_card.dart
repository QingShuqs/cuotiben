import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/math_content_view.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/question_tag_chip.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/question_thumbnail.dart';

/// 错题卡片：首页「最近新增」与错题本列表共用这一份。
///
/// 之前两处各写一套，字号、标签底纹、状态胶囊都不一致；统一到这里后
/// 只有 [dense] 区分场景——首页位置紧凑用 dense，错题本用标准尺寸。
class QuestionCard extends StatelessWidget {
  const QuestionCard({
    super.key,
    required this.question,
    required this.onTap,
    this.dense = false,
    this.showAiTags = true,
    this.trailing,
    this.onTagTap,
    this.selected = false,
    this.selecting = false,
    this.onLongPress,
    this.hasAnswer = false,
    this.reviewCount = 0,
    this.batchLabel,
  });

  final QuestionRecord question;
  final VoidCallback onTap;

  /// 首页那种更紧凑的一行式卡片（缩略图矮、不显示状态胶囊）。
  final bool dense;
  final bool showAiTags;
  final Widget? trailing;
  final void Function(String tag)? onTagTap;
  final bool selected;
  final bool selecting;
  final VoidCallback? onLongPress;

  /// 已有答案图（显示小铅笔角标）。
  final bool hasAnswer;

  /// 已复习次数，>0 才显示。
  final int reviewCount;

  /// 「来自同一拍照批次」这类补充说明，仅标准尺寸显示。
  final String? batchLabel;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final List<String> allTags = <String>{
      if (showAiTags) ...question.aiTags,
      ...question.customTags,
    }.where((String t) => t.trim().isNotEmpty).toList();

    final String sourceNote = question.sourceNote.trim();
    // 有出处用出处，没有就退回题面文字，避免老题标题变成空白
    final String rawText = question.correctedText.trim();
    final String title =
        sourceNote.isNotEmpty ? sourceNote : (rawText.isNotEmpty ? rawText : '题目');
    final bool titleIsPlaceholder = sourceNote.isEmpty && rawText.isEmpty;

    return Semantics(
      button: true,
      label: '错题: $title，科目: ${question.subject.label}',
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        behavior: HitTestBehavior.opaque,
        child: Container(
          margin: EdgeInsets.only(bottom: dense ? 10 : 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                : colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? colorScheme.primary
                  : (isDark
                      ? const Color(0xFF232B45)
                      : const Color(0xFFE7EAF2)),
              width: selected ? 1.4 : 1,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.035),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (selecting) ...<Widget>[
                Icon(
                  selected
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.circle,
                  size: 22,
                  color: selected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
              ],
              if (question.imagePath.trim().isNotEmpty &&
                  File(question.imagePath).existsSync())
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  // 完整展示整道题：按题图比例给宽度，不裁切不放大
                  child: QuestionThumbnail(
                    imagePath: question.imagePath,
                    height: dense ? 66 : 92,
                    maxWidth: dense ? 110 : 150,
                    borderRadius: 11,
                    background: isDark
                        ? colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.45)
                        : Colors.white,
                    fallback: Icon(question.subject.icon,
                        size: 20, color: question.subject.color),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Container(
                    width: dense ? 46 : 48,
                    height: dense ? 46 : 48,
                    decoration: BoxDecoration(
                      color: AppPalette.tintOf(question.subject.color, isDark),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(question.subject.icon,
                        size: 20, color: question.subject.color),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    MathContentView(
                      title,
                      contentFormat: question.contentFormat,
                      mode: MathContentViewMode.compact,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: titleIsPlaceholder
                            ? context.secondaryText
                            : context.primaryText,
                      ),
                    ),
                    const SizedBox(height: 5),
                    // 第二行：科目 · 日期 [状态胶囊] [标签]
                    Row(
                      children: <Widget>[
                        Text(
                          question.subject.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: question.subject.color,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text('·',
                              style: TextStyle(
                                  fontSize: 12, color: context.secondaryText)),
                        ),
                        Text(
                          formatQuestionDate(question.createdAt),
                          style: TextStyle(
                              fontSize: 12, color: context.secondaryText),
                        ),
                        if (!dense) ...<Widget>[
                          const SizedBox(width: 8),
                          _MasteryPill(level: question.masteryLevel),
                        ],
                        if (!dense && hasAnswer) ...<Widget>[
                          const SizedBox(width: 6),
                          Icon(CupertinoIcons.pencil_circle,
                              size: 14, color: context.secondaryText),
                        ],
                        if (!dense && reviewCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Icon(CupertinoIcons.arrow_2_circlepath,
                              size: 13, color: context.secondaryText),
                          const SizedBox(width: 2),
                          Text('$reviewCount',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: context.secondaryText)),
                        ],
                        if (allTags.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 8),
                          Flexible(
                            child: QuestionTagChip(
                              label: allTags.first,
                              // 上限别掐得太紧，否则「定义域归一化到第一象限」
                              // 这类常见标签会被截成「定义域归一化到…」
                              maxWidth: dense ? 150 : 170,
                              onTap: onTagTap == null
                                  ? null
                                  : () => onTagTap!(allTags.first),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (!dense && batchLabel != null) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(batchLabel!,
                          style: TextStyle(
                              fontSize: 11, color: context.secondaryText)),
                    ],
                    // 错题本里标签可以多露一行（首页保持单行更清爽）
                    if (!dense && allTags.length > 1) ...<Widget>[
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: allTags
                              .skip(1)
                              .map((String tag) => QuestionTagChip(
                                    label: tag,
                                    maxWidth: 160,
                                    onTap: onTagTap == null
                                        ? null
                                        : () => onTagTap!(tag),
                                  ))
                              .toList(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: 4),
                trailing!,
              ] else if (dense) ...<Widget>[
                // 首页卡片没有操作按钮，补一个箭头表示「可进入详情」，
                // 否则整张卡片右侧空着，看不出能点。
                const SizedBox(width: 6),
                Icon(CupertinoIcons.chevron_right,
                    size: 15,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 掌握状态小胶囊（复习中 / 已掌握 / 新增）。
class _MasteryPill extends StatelessWidget {
  const _MasteryPill({required this.level});

  final MasteryLevel level;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (level) {
      MasteryLevel.mastered => AppPalette.success,
      MasteryLevel.reviewing => AppPalette.warning,
      MasteryLevel.newQuestion => AppPalette.brand,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppPalette.tintOf(color, context.isDarkMode),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        switch (level) {
          MasteryLevel.mastered => '已掌握',
          MasteryLevel.reviewing => '复习中',
          MasteryLevel.newQuestion => '新增',
        },
        style: TextStyle(
            fontSize: 10, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

/// 卡片上的日期：今天 / 昨天 / M月d日。
String formatQuestionDate(DateTime date) {
  final DateTime now = DateTime.now();
  final DateTime day = DateTime(date.year, date.month, date.day);
  final DateTime today = DateTime(now.year, now.month, now.day);
  final int diff = today.difference(day).inDays;
  if (diff == 0) return '今天';
  if (diff == 1) return '昨天';
  return '${date.month}月${date.day}日';
}