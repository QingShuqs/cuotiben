import 'package:flutter/material.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';

/// 复习 / 自测共用的进度头：当前题号 + 科目 + 圆角进度条。
class QuizProgressHeader extends StatelessWidget {
  const QuizProgressHeader({
    super.key,
    required this.index,
    required this.total,
    required this.subjectLabel,
    required this.subjectColor,
  });

  /// 0 起始的当前题下标
  final int index;
  final int total;
  final String subjectLabel;
  final Color subjectColor;

  @override
  Widget build(BuildContext context) {
    final double value =
        total == 0 ? 0 : ((index + 1) / total).clamp(0.0, 1.0);
    final bool isDark = context.isDarkMode;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppPalette.tintOf(AppPalette.brand, isDark),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '第 ${index + 1} / $total 题',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? const Color(0xFFC7D2FE)
                        : AppPalette.brandDeep,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppPalette.tintOf(subjectColor, isDark),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  subjectLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: subjectColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: value),
              duration: AppMotion.normal,
              curve: AppMotion.curve,
              builder: (_, double v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 6,
                backgroundColor: context.softFill,
                color: context.colors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
