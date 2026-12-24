import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_surface.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_logo.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/responsive_center.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final bool aiEnabled = ref.watch(aiEnabledProvider);
    final TextTheme text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ResponsiveCenter(
        maxWidth: 760,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 108),
          children: <Widget>[
            // 外观
            const AppSectionTitle('外观'),
            const SizedBox(height: AppSpace.md),
            _ThemeSegmentedControl(
              themeMode: themeMode,
              onChanged: (ThemeMode mode) {
                HapticFeedback.selectionClick();
                ref.read(themeModeProvider.notifier).setMode(mode);
              },
            ),
            const SizedBox(height: AppSpace.xl),
            // 提醒
            const AppSectionTitle('提醒'),
            const SizedBox(height: AppSpace.md),
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              shadow: true,
              child: Row(
                children: <Widget>[
                  const AppIconBadge(
                    icon: CupertinoIcons.bell_fill,
                    color: AppPalette.orange,
                    size: 40,
                    iconSize: 19,
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '复习提醒',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.primaryText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '发送待复习错题通知',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  FilledButton.tonal(
                    onPressed: () async {
                      final svc = ref.read(notificationServiceProvider);
                      await svc.checkAndNotify();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已发送复习提醒')),
                        );
                      }
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    child: const Text('发送'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.xl),
            // AI 服务
            Text('AI 服务',
                style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: AppSpace.xs),
            Text(
              aiEnabled
                  ? '开启中：可使用 AI 解析、AI 标签与举一反三'
                  : '已关闭：所有界面不再显示 AI 解析、AI 标签、举一反三及服务商设置',
              style: TextStyle(fontSize: 12, color: context.secondaryText),
            ),
            const SizedBox(height: AppSpace.md),
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              shadow: true,
              child: Row(
                children: <Widget>[
                  AppIconBadge(
                    icon: CupertinoIcons.sparkles,
                    color: AppPalette.brand,
                    size: 40,
                    iconSize: 19,
                    filled: aiEnabled,
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Text(
                      'AI 辅助解析与练习',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.primaryText,
                      ),
                    ),
                  ),
                  Switch(
                    value: aiEnabled,
                    onChanged: (bool value) {
                      HapticFeedback.selectionClick();
                      ref.read(aiEnabledProvider.notifier).setEnabled(value);
                    },
                  ),
                ],
              ),
            ),
            if (aiEnabled) ...<Widget>[
              const SizedBox(height: AppSpace.md),
              AppCard(
                padding: EdgeInsets.zero,
                shadow: true,
                child: Column(
                  children: <Widget>[
                    _SettingsRow(
                      icon: CupertinoIcons.sparkles,
                      iconColor: AppPalette.brand,
                      title: 'AI 服务商配置',
                      subtitle: '接口地址、模型与密钥',
                      onTap: () => context.go('/settings/provider'),
                    ),
                    Divider(height: 1, indent: 62, color: context.hairline),
                    _SettingsRow(
                      icon: CupertinoIcons.pencil,
                      iconColor: AppPalette.warning,
                      title: '提示词设置',
                      subtitle: '自定义解析与出题风格',
                      onTap: () => context.go('/settings/prompts'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpace.xl),
            // 内容
            const AppSectionTitle('内容'),
            const SizedBox(height: AppSpace.md),
            AppCard(
              padding: EdgeInsets.zero,
              shadow: true,
              child: Column(
                children: <Widget>[
                  _SettingsRow(
                    icon: CupertinoIcons.folder_fill,
                    iconColor: AppPalette.success,
                    title: '分类管理',
                    subtitle: '科目 → 文件夹 → 子文件夹',
                    onTap: () => context.go('/settings/categories'),
                  ),
                  Divider(height: 1, indent: 62, color: context.hairline),
                  _SettingsRow(
                    icon: CupertinoIcons.tray_fill,
                    iconColor: AppPalette.orange,
                    title: '数据管理',
                    subtitle: '备份 / 导入 / 导出 / 清空',
                    onTap: () => context.go('/settings/data'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.xxl),
            // 版本脚注
            Column(
              children: <Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppPalette.tintOf(
                        AppPalette.brand, context.isDarkMode),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(CupertinoIcons.lock_shield_fill,
                          size: 12, color: AppPalette.brand),
                      const SizedBox(width: 4),
                      Text(
                        '错题数据仅保存在本机',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: context.isDarkMode
                              ? AppPalette.brand
                              : AppPalette.brandDeep,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const AppLogo(size: 18, radius: 5),
                    const SizedBox(width: 6),
                    Text(
                      'AI 错题本 · v${AppMeta.version}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.secondaryText.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 外观切换：iOS 分段控件样式（灰色轨道 + 选中白色滑块）。
class _ThemeSegmentedControl extends StatelessWidget {
  const _ThemeSegmentedControl({
    required this.themeMode,
    required this.onChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onChanged;

  static const List<(ThemeMode, String, IconData)> _options =
      <(ThemeMode, String, IconData)>[
    (ThemeMode.system, '系统', CupertinoIcons.device_phone_portrait),
    (ThemeMode.light, '浅色', CupertinoIcons.sun_max),
    (ThemeMode.dark, '深色', CupertinoIcons.moon),
  ];

  @override
  Widget build(BuildContext context) {
    final int found = _options.indexWhere(
      ((ThemeMode, String, IconData) o) => o.$1 == themeMode,
    );
    final int activeIndex = found < 0 ? 0 : found;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // 三段等分，内宽要扣掉左右各 4 的 padding
        final double segWidth = (constraints.maxWidth - 8) / _options.length;
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: context.softFill,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.hairline),
          ),
          child: SizedBox(
            height: 46,
            child: Stack(
              children: <Widget>[
                // 只有这一块高亮在动：位移做补间，颜色跟主题瞬时切换。
                // 原来是三段各自 AnimatedContainer 同时补间颜色 + 阴影，
                // 每帧都要重算三份模糊阴影，换肤时明显掉帧。
                AnimatedPositioned(
                  duration: AppMotion.normal,
                  curve: AppMotion.curve,
                  left: activeIndex * segWidth,
                  top: 0,
                  width: segWidth,
                  height: 46,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.colors.surface,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(
                              alpha: context.isDarkMode ? 0.30 : 0.08),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: _options
                      .map(((ThemeMode, String, IconData) option) {
                    final bool selected = themeMode == option.$1;
                    return Expanded(
                      child: Semantics(
                        button: true,
                        selected: selected,
                        label: option.$2,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(option.$1),
                          child: SizedBox(
                            height: 46,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Icon(
                                  option.$3,
                                  size: 18,
                                  color: selected
                                      ? context.colors.primary
                                      : context.secondaryText,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  option.$2,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected
                                        ? context.colors.primary
                                        : context.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: <Widget>[
            AppIconBadge(icon: icon, color: iconColor, size: 36, iconSize: 18),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: context.primaryText,
                    ),
                  ),
                  if (subtitle != null) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                          fontSize: 12, color: context.secondaryText),
                    ),
                  ],
                ],
              ),
            ),
            Icon(CupertinoIcons.chevron_right,
                size: 18,
                color: context.secondaryText.withValues(alpha: 0.55)),
          ],
        ),
      ),
    );
  }
}
