import 'package:flutter/material.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/math_content_view.dart';

/// 错题卡片上的小标签底纹。
///
/// 首页「最近新增」和错题本列表共用同一套样式：品牌淡底 + 同色细描边，
/// 10px 字号、6 圆角——两处卡片看起来是同一套卡片，不再各写一份。
class QuestionTagChip extends StatelessWidget {
  const QuestionTagChip({
    super.key,
    required this.label,
    this.onTap,
    this.color,
    this.maxWidth,
  });

  final String label;
  final VoidCallback? onTap;

  /// 文字/描边颜色，默认品牌靛蓝。
  final Color? color;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final Color tint = color ?? AppPalette.brand;

    final Widget chip = Container(
      constraints:
          maxWidth == null ? null : BoxConstraints(maxWidth: maxWidth!),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppPalette.tintOf(tint, isDark),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark
              ? tint.withValues(alpha: 0.22)
              : tint.withValues(alpha: 0.16),
        ),
      ),
      child: MathContentView(
        label,
        mode: MathContentViewMode.compact,
        maxLines: 1,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: tint,
        ),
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