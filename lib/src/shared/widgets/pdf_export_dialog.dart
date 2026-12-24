import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/data/services/pdf_export_service.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_surface.dart';

/// PDF 导出选项
class PdfExportOptions {
  const PdfExportOptions({
    required this.style,
    required this.content,
    required this.answerSpace,
    required this.answerLayout,
  });

  final PdfTemplateStyle style;
  final PdfContentMode content;

  /// 仅题目时是否留作答区
  final bool answerSpace;

  /// 题目+答案时答案的位置
  final PdfAnswerLayout answerLayout;
}

/// 弹出导出选项对话框；取消时返回 null。
Future<PdfExportOptions?> showPdfExportOptionsDialog(
  BuildContext context, {
  required int questionCount,
}) async {
  PdfTemplateStyle style = PdfTemplateStyle.card;
  PdfContentMode content = PdfContentMode.questionAndAnswer;
  bool answerSpace = true;
  PdfAnswerLayout answerLayout = PdfAnswerLayout.end;

  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setState) {
          final bool isExam = style == PdfTemplateStyle.exam;
          final PdfContentMode effectiveContent =
              isExam ? PdfContentMode.questionOnly : content;
          final bool isDark = ctx.isDarkMode;
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Container(
                decoration: BoxDecoration(
                  color: ctx.colors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: ctx.hairline),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black
                          .withValues(alpha: isDark ? 0.45 : 0.14),
                      blurRadius: 40,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // 标题
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: Row(
                        children: <Widget>[
                          const AppIconBadge(
                            icon: CupertinoIcons.doc_text,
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
                                  '导出 PDF',
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                    color: ctx.primaryText,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '共 $questionCount 道错题',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: ctx.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // 选项
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const AppSectionTitle('模板'),
                            const SizedBox(height: AppSpace.sm),
                            for (final PdfTemplateStyle value
                                in PdfTemplateStyle.values)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _TemplateOption(
                                  value: value,
                                  selected: style == value,
                                  onTap: () => setState(() => style = value),
                                ),
                              ),
                            const SizedBox(height: 10),
                            const AppSectionTitle('导出内容'),
                            const SizedBox(height: AppSpace.sm),
                            if (isExam)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: ctx.softFill,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Icon(CupertinoIcons.info_circle,
                                        size: 15, color: ctx.secondaryText),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '练习卷模板固定为「仅题目 + 作答区」',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: ctx.secondaryText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              _Segmented<PdfContentMode>(
                                values: PdfContentMode.values,
                                selected: content,
                                labelOf: (PdfContentMode v) => switch (v) {
                                  PdfContentMode.questionOnly => '仅题目',
                                  PdfContentMode.answerOnly => '仅答案',
                                  PdfContentMode.questionAndAnswer =>
                                    '题目 + 答案',
                                },
                                onChanged: (PdfContentMode v) =>
                                    setState(() => content = v),
                              ),
                            if (effectiveContent ==
                                    PdfContentMode.questionOnly &&
                                !isExam) ...<Widget>[
                              const SizedBox(height: 10),
                              _SwitchRow(
                                title: '留作答区',
                                subtitle: '题目下方留空白横线，便于手写作答',
                                value: answerSpace,
                                onChanged: (bool v) =>
                                    setState(() => answerSpace = v),
                              ),
                            ],
                            if (effectiveContent ==
                                    PdfContentMode.questionAndAnswer &&
                                !isExam) ...<Widget>[
                              const SizedBox(height: 16),
                              const AppSectionTitle('答案位置'),
                              const SizedBox(height: AppSpace.sm),
                              _Segmented<PdfAnswerLayout>(
                                values: PdfAnswerLayout.values,
                                selected: answerLayout,
                                labelOf: (PdfAnswerLayout v) => v.label,
                                onChanged: (PdfAnswerLayout v) =>
                                    setState(() => answerLayout = v),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    // 底部按钮
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: const Text('取消'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, true),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon:
                                  const Icon(CupertinoIcons.share, size: 16),
                              label: const Text('导出'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );

  if (confirmed != true) return null;
  return PdfExportOptions(
    style: style,
    content: content,
    answerSpace: answerSpace,
    answerLayout: answerLayout,
  );
}

/// 模板选项卡：整行可点，选中态品牌淡底 + 品牌描边 + 主色自绘单选圆点。
class _TemplateOption extends StatelessWidget {
  const _TemplateOption({
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final PdfTemplateStyle value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    return Semantics(
      button: true,
      selected: selected,
      label: value.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          // 选中态瞬时切换（同列表选择控件）：底色/描边跟主题走，
          // 不做补间，避免换肤时反复重启
          decoration: BoxDecoration(
            color: selected
                ? AppPalette.tintOf(AppPalette.brand, isDark)
                : (isDark ? const Color(0xFF141A2E) : Colors.white),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? AppPalette.brand.withValues(alpha: 0.55)
                  : context.hairline,
              width: selected ? 1.3 : 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color:
                      selected ? context.colors.primary : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? context.colors.primary
                        : context.secondaryText.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? const Center(
                        child: Icon(CupertinoIcons.checkmark,
                            size: 12, color: Colors.white),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      value.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: context.primaryText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// iOS 分段控件：浅底轨道 + 白色选中滑块（带轻阴影 + 主色字）。
class _Segmented<T> extends StatelessWidget {
  const _Segmented({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.softFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.hairline),
      ),
      child: Row(
        children: <Widget>[
          for (final T value in values)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                label: labelOf(value),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(value),
                  child: Container(
                    height: 38,
                    alignment: Alignment.center,
                    // 同其它分段控件：底色跟主题走，不做补间
                    decoration: BoxDecoration(
                      color: value == selected
                          ? context.colors.surface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                      boxShadow: value == selected
                          ? <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(
                                    alpha: isDark ? 0.32 : 0.08),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      labelOf(value),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: value == selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: value == selected
                            ? context.colors.primary
                            : context.secondaryText,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.softFill,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: context.primaryText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}
