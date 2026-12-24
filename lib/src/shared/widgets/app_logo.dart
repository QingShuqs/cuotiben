import 'package:flutter/material.dart';

/// 应用标志：直接展示项目图标图稿，用于应用内的品牌位置。
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 44,
    this.radius,
    this.shadow = false,
  });

  final double size;

  /// 圆角半径；为 null 时按圆形裁切。
  final double? radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final double r = radius ?? size / 2;
    final Widget image = ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: Image.asset(
        'assets/icon/app_icon.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
      ),
    );
    if (!shadow) return image;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF6148E2).withValues(alpha: 0.28),
            blurRadius: size * 0.32,
            offset: Offset(0, size * 0.14),
          ),
        ],
      ),
      child: image,
    );
  }
}