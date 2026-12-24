import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// 页面转场统一用官方原生风格（替换之前自绘的“轻滑 + 淡入”过渡）：
/// - Android/桌面：类谷歌 Android 14 的 FadeForwards（当前页向左横移+渐显，
///   上一页淡出并轻微左移视差，返回时反向），干脆不糊；
/// - iOS/macOS：类苹果的 Cupertino 水平推入（整页从右滑入，上一页 1/3 视差
///   + 左缘阴影），详情 ↔ 错题本这类层级跳转观感最自然。
const PageTransitionsTheme _applePageTransitions = PageTransitionsTheme(
  builders: <TargetPlatform, PageTransitionsBuilder>{
    TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
    TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
    TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
  },
);

/// 品牌色板：靛蓝 #4F46E5 作主色、紫 #7C3AED 作辅色，与首页主视觉一致。
const FlexSchemeColor _brandLight = FlexSchemeColor(
  primary: Color(0xFF4F46E5),
  primaryContainer: Color(0xFFE0E7FF),
  secondary: Color(0xFF7C3AED),
  secondaryContainer: Color(0xFFEDE9FE),
  tertiary: Color(0xFF0EA5E9),
  tertiaryContainer: Color(0xFFE0F2FE),
);

const FlexSchemeColor _brandDark = FlexSchemeColor(
  primary: Color(0xFF818CF8),
  primaryContainer: Color(0xFF312E81),
  secondary: Color(0xFFA78BFA),
  secondaryContainer: Color(0xFF4C1D95),
  tertiary: Color(0xFF38BDF8),
  tertiaryContainer: Color(0xFF0C4A6E),
);

const Color _lightBg = Color(0xFFF4F6FB);
const Color _lightInk = Color(0xFF101828);
const Color _lightMuted = Color(0xFF667085);
const Color _lightHairline = Color(0xFFE7EAF2);
const Color _darkBg = Color(0xFF0B1020);
const Color _darkHairline = Color(0xFF232B45);
const Color _darkMuted = Color(0xFF94A3B8);

ThemeData buildLightTheme() {
  final base = FlexThemeData.light(
    colors: _brandLight,
    useMaterial3: true,
    surfaceMode: FlexSurfaceMode.levelSurfacesLowScaffold,
    scaffoldBackground: _lightBg,
    appBarBackground: _lightBg,
    appBarElevation: 0,
    subThemesData: const FlexSubThemesData(
      blendOnLevel: 8,
      blendOnColors: false,
      useM2StyleDividerInM3: true,
      inputDecoratorBorderType: FlexInputBorderType.outline,
      inputDecoratorRadius: 14,
      chipRadius: 10,
      navigationBarIndicatorRadius: 16,
      navigationBarSelectedLabelSchemeColor: SchemeColor.primary,
      navigationBarIndicatorSchemeColor: SchemeColor.primary,
    ),
  );
  const Color ink = _lightInk;
  const Color muted = _lightMuted;
  const Color hairline = _lightHairline;
  final Color primary = base.colorScheme.primary;

  return base.copyWith(
    pageTransitionsTheme: _applePageTransitions,
    splashFactory: NoSplash.splashFactory,
    highlightColor: base.colorScheme.onSurface.withValues(alpha: 0.05),
    scaffoldBackgroundColor: _lightBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: _lightBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 24,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: ink,
      ),
      iconTheme: IconThemeData(color: ink, size: 24),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
      contentTextStyle: const TextStyle(
        fontSize: 14,
        height: 1.45,
        color: Color(0xFF374151),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Color(0xFFD1D5DB),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: ink,
        side: const BorderSide(color: hairline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF98A2B3)),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: const Color(0xFFE0E7FF),
      disabledColor: const Color(0xFFF2F4F7),
      side: const BorderSide(color: hairline),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      showCheckmark: false,
      labelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Color(0xFF344054),
      ),
      secondaryLabelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Color(0xFF4338CA),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Color(0xFF4F46E5),
      linearTrackColor: Color(0xFFE9ECF5),
      linearMinHeight: 6,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentTextStyle: const TextStyle(fontSize: 14, color: Colors.white),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: primary.withValues(alpha: 0.12),
      indicatorShape: const StadiumBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        final bool selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? primary : muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        final bool selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? primary : muted, size: 24);
      }),
    ),
    dividerTheme: const DividerThemeData(
      color: hairline,
      thickness: 1,
      space: 1,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) =>
          s.contains(WidgetState.selected)
              ? Colors.white
              : const Color(0xFFFFFFFF)),
      trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) =>
          s.contains(WidgetState.selected)
              ? const Color(0xFF4F46E5)
              : const Color(0xFFE4E8F2)),
      trackOutlineColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) =>
          s.contains(WidgetState.selected)
              ? const Color(0xFF4F46E5)
              : const Color(0xFFD5DAE6)),
    ),
    listTileTheme: const ListTileThemeData(iconColor: muted),
    textTheme: base.textTheme.copyWith(
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: 18,
        letterSpacing: -0.2,
        color: ink,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.5),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
      bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.4),
    ),
  );
}

ThemeData buildDarkTheme() {
  final base = FlexThemeData.dark(
    colors: _brandDark,
    useMaterial3: true,
    surfaceMode: FlexSurfaceMode.levelSurfacesLowScaffold,
    scaffoldBackground: _darkBg,
    appBarBackground: _darkBg,
    appBarElevation: 0,
    subThemesData: const FlexSubThemesData(
      blendOnLevel: 20,
      useM2StyleDividerInM3: true,
      inputDecoratorBorderType: FlexInputBorderType.outline,
      inputDecoratorRadius: 14,
      chipRadius: 10,
      navigationBarIndicatorRadius: 16,
      navigationBarSelectedLabelSchemeColor: SchemeColor.primary,
      navigationBarIndicatorSchemeColor: SchemeColor.primary,
    ),
  );
  const Color hairline = _darkHairline;
  const Color muted = _darkMuted;
  final Color primary = base.colorScheme.primary;
  final Color surface = base.colorScheme.surface;

  return base.copyWith(
    pageTransitionsTheme: _applePageTransitions,
    splashFactory: NoSplash.splashFactory,
    highlightColor: base.colorScheme.onSurface.withValues(alpha: 0.08),
    scaffoldBackgroundColor: _darkBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: _darkBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 24,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: Colors.white,
      ),
      iconTheme: IconThemeData(color: Colors.white, size: 24),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
      contentTextStyle: const TextStyle(
        fontSize: 14,
        height: 1.45,
        color: Color(0xFFCBD5E1),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Colors.white.withValues(alpha: 0.22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: Colors.white,
        side: const BorderSide(color: hairline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF141A2E),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: const TextStyle(fontSize: 14, color: muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0xFF141A2E),
      selectedColor: const Color(0xFF312E81),
      disabledColor: const Color(0xFF161D33),
      side: const BorderSide(color: hairline),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      showCheckmark: false,
      labelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Color(0xFFE2E8F0),
      ),
      secondaryLabelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Color(0xFFC7D2FE),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Color(0xFF818CF8),
      linearTrackColor: Color(0xFF1B2338),
      linearMinHeight: 6,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(0xFF2B3350),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      contentTextStyle: TextStyle(fontSize: 14, color: Colors.white),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      backgroundColor: const Color(0xFF10162B),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: primary.withValues(alpha: 0.2),
      indicatorShape: const StadiumBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        final bool selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? primary : muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        final bool selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? primary : muted, size: 24);
      }),
    ),
    dividerTheme: const DividerThemeData(
      color: hairline,
      thickness: 1,
      space: 1,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) =>
          s.contains(WidgetState.selected)
              ? Colors.white
              : const Color(0xFF94A3B8)),
      trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) =>
          s.contains(WidgetState.selected)
              ? const Color(0xFF6366F1)
              : const Color(0xFF1B2338)),
      trackOutlineColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) =>
          s.contains(WidgetState.selected)
              ? const Color(0xFF6366F1)
              : const Color(0xFF2A3350)),
    ),
    listTileTheme: const ListTileThemeData(iconColor: muted),
    textTheme: base.textTheme.copyWith(
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: 18,
        letterSpacing: -0.2,
        color: Colors.white,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.5),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
      bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.4),
    ),
  );
}

// --- 主题缓存 ---
//
// `FlexThemeData.light/dark` 会算一整套 ColorScheme + 几十个组件子主题，
// 是重量级构造。之前 `MaterialApp` 直接在 builder 里调
// `buildLightTheme()` / `buildDarkTheme()`，于是每次 rebuild（切主题、
// 切语言、任何让 App 重建的状态变化）都要重算两遍主题，白白拖慢首帧。
// 做成只算一次的懒加载缓存。
ThemeData? _lightCache;
ThemeData? _darkCache;

/// 浅色主题（进程内只构建一次）。
ThemeData lightTheme() => _lightCache ??= buildLightTheme();

/// 深色主题（进程内只构建一次）。
ThemeData darkTheme() => _darkCache ??= buildDarkTheme();
