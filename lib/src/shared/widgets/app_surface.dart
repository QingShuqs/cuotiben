import 'package:flutter/material.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';

/// 统一的白色卡片容器：细描边 + 轻阴影 + 18 圆角。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.lg),
    this.onTap,
    this.radius = AppRadius.lg,
    this.color,
    this.borderColor,
    this.shadow = false,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final bool shadow;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final BorderRadius borderRadius = BorderRadius.circular(radius);
    final Widget body = InkWell(
      onTap: onTap,
      borderRadius: borderRadius,
      child: Padding(padding: padding, child: child),
    );
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color ?? context.colors.surface,
          borderRadius: borderRadius,
          border: Border.all(color: borderColor ?? context.hairline),
          boxShadow: shadow ? context.cardShadow : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: body,
        ),
      ),
    );
  }
}

/// 设置 / 统计分组里的小标题。
class AppSectionTitle extends StatelessWidget {
  const AppSectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: context.secondaryText,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// 圆角方形图标底座（营销色底 + 同色图标）。
class AppIconBadge extends StatelessWidget {
  const AppIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 38,
    this.iconSize = 19,
    this.filled = false,
  });

  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;

  /// 是否用实色底（用于强调的主入口）。
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled
            ? color.withValues(alpha: isDark ? 0.9 : 1)
            : AppPalette.tintOf(color, isDark),
        borderRadius: BorderRadius.circular(size * 0.30),
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: filled ? Colors.white : color,
      ),
    );
  }
}

/// 按下轻微缩放的交互反馈，用于大卡片 / 主按钮，让点按更有"手感"。
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.97,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null
          ? null
          : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null
          ? null
          : (_) => setState(() => _pressed = false),
      onTapCancel:
          widget.onTap == null ? null : () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// 空状态：图标徽章 + 标题 + 说明 + 可选主次操作。
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.secondaryAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final Widget? secondaryAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppPalette.tintOf(AppPalette.brand, context.isDarkMode),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: AppPalette.brand),
            ),
            const SizedBox(height: AppSpace.lg),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: context.primaryText,
              ),
            ),
            if (message != null) ...<Widget>[
              const SizedBox(height: AppSpace.sm),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: context.secondaryText),
              ),
            ],
            if (action != null) ...<Widget>[
              const SizedBox(height: AppSpace.xl),
              action!,
            ],
            if (secondaryAction != null) ...<Widget>[
              const SizedBox(height: AppSpace.sm),
              secondaryAction!,
            ],
          ],
        ),
      ),
    );
  }
}
