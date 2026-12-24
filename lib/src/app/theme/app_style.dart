import 'package:flutter/material.dart';

/// 全局设计令牌：圆角、间距、动效时长与语义色。
///
/// 页面里不再各写各的 12/14/16/18/24，统一从这里取，视觉才有一致性。
abstract final class AppRadius {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 24;
  static const double pill = 999;
}

abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 260);
  static const Curve curve = Curves.easeOutCubic;
}

/// 应用元信息（设置页版本脚注等展示用）。
abstract final class AppMeta {
  static const String version = '3.0.1';
}

/// 语义色板：亮/暗两套自动切换。
///
/// 品牌色沿用首页主视觉的靛蓝 → 紫渐变，#4F46E5 作为强调色。
abstract final class AppPalette {
  static const Color brand = Color(0xFF4F46E5);
  static const Color brandDeep = Color(0xFF4338CA);
  static const Color brandViolet = Color(0xFF7C3AED);
  static const Color brandTint = Color(0xFFEEF2FF);

  static const Color success = Color(0xFF16A34A);
  static const Color successTint = Color(0xFFF0FDF4);
  static const Color warning = Color(0xFFD97706);
  static const Color warningTint = Color(0xFFFFFBEB);
  static const Color orange = Color(0xFFEA580C);
  static const Color orangeTint = Color(0xFFFFF7ED);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerTint = Color(0xFFFEF2F2);
  static const Color star = Color(0xFFF59E0B);

  static Color tintOf(Color color, bool isDark) =>
      isDark ? color.withValues(alpha: 0.16) : color.withValues(alpha: 0.10);
}

extension AppThemeX on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;

  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;

  /// 分隔线 / 卡片描边
  Color get hairline =>
      isDarkMode ? const Color(0xFF232B45) : const Color(0xFFE7EAF2);

  /// 次级填充（搜索框、进度轨道、分组底）
  Color get softFill =>
      isDarkMode ? const Color(0xFF161D33) : const Color(0xFFF1F3FA);

  /// 输入框等可点控件的底色
  Color get fieldFill => isDarkMode ? const Color(0xFF141A2E) : Colors.white;

  Color get secondaryText => colors.onSurfaceVariant;

  Color get primaryText => colors.onSurface;

  LinearGradient get brandGradient => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[AppPalette.brand, AppPalette.brandViolet],
      );

  List<BoxShadow> get cardShadow => <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: isDarkMode ? 0.22 : 0.04),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];
}
