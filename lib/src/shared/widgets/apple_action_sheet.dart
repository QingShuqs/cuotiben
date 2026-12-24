import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// 单个操作项，用于 [showAppleActionSheet] / [showAppleMenu]。
class AppleSheetAction<T> {
  const AppleSheetAction({
    required this.label,
    required this.value,
    this.isDestructive = false,
    this.isSelected = false,
  });

  final String label;
  final T value;
  final bool isDestructive;
  final bool isSelected;
}

/// iOS 风格底部操作表（CupertinoActionSheet）：标题 + 操作列表 + 取消。
Future<T?> showAppleActionSheet<T>(
  BuildContext context, {
  String? title,
  String? message,
  required List<AppleSheetAction<T>> actions,
}) {
  return showCupertinoModalPopup<T>(
    context: context,
    builder: (BuildContext ctx) {
      return CupertinoActionSheet(
        title: title == null ? null : Text(title),
        message: message == null ? null : Text(message),
        actions: <Widget>[
          for (final AppleSheetAction<T> action in actions)
            CupertinoActionSheetAction(
              isDestructiveAction: action.isDestructive,
              isDefaultAction: action.isSelected,
              onPressed: () => Navigator.of(ctx).pop(action.value),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (action.isSelected) ...<Widget>[
                    const Icon(CupertinoIcons.checkmark, size: 17),
                    const SizedBox(width: 6),
                  ],
                  Text(action.label, style: const TextStyle(fontSize: 17)),
                ],
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text(
            '取消',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        ),
      );
    },
  );
}

/// 统一的二级菜单：所有「…」/排序/更多菜单都用同一种扁平不透明的锚定菜单。
///
/// - 从按钮旁弹出，自动避开屏幕边缘（下面放不下就向上弹）；
/// - 点菜单外的任意空白处关闭；
/// - 系统返回键 / 返回手势关闭（走路由 pop，返回 null）；
/// - 不使用毛玻璃/半透明背景，统一纯色卡片 + 细分隔线。
Future<T?> showAppleMenu<T>(
  BuildContext context, {
  String? title,
  required List<AppleSheetAction<T>> actions,
  Rect? anchor,
}) {
  return _showPopoverMenu<T>(
    context,
    title: title,
    actions: actions,
    anchor: anchor,
  );
}

Future<T?> _showPopoverMenu<T>(
  BuildContext context, {
  String? title,
  required List<AppleSheetAction<T>> actions,
  Rect? anchor,
}) {
  final Size screen = MediaQuery.sizeOf(context);
  final EdgeInsets padding = MediaQuery.paddingOf(context);
  final double width = (screen.width - 32).clamp(180.0, 244.0);
  const double itemHeight = 46;
  const double titleHeight = 36;
  final double height =
      (title != null ? titleHeight : 0) + actions.length * itemHeight + 6;

  // 没有锚点时贴右上角弹出，保证始终是同一种菜单样式
  final Rect effectiveAnchor =
      anchor ?? Rect.fromLTWH(screen.width - 24, padding.top + 8, 1, 1);

  double left = effectiveAnchor.right - width;
  left = left.clamp(12.0, screen.width - width - 12);
  double top = effectiveAnchor.bottom + 8;
  if (top + height > screen.height - padding.bottom - 16) {
    top = effectiveAnchor.top - height - 8;
  }
  if (top < padding.top + 8) top = padding.top + 8;

  final bool dark = Theme.of(context).brightness == Brightness.dark;
  // 明确指定不透明底色，避免任何玻璃/半透明效果
  final Color surface = dark ? const Color(0xFF1B2238) : Colors.white;
  final Color onSurface = dark ? Colors.white : const Color(0xFF111827);
  final Color muted = dark ? const Color(0xFF94A3B8) : const Color(0xFF6B7280);
  final Color lineColor =
      dark ? const Color(0xFF2A3350) : const Color(0xFFECEEF3);
  const Color destructiveColor = Color(0xFFE5484D);

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭菜单',
    barrierColor: Colors.black.withValues(alpha: 0.16),
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (BuildContext ctx, Animation<double> a1, Animation<double> a2) {
      return BackButtonListener(
        onBackButtonPressed: () async {
          // 系统返回键 / 返回手势：只关闭菜单，不触发页面返回
          final NavigatorState? navigator = Navigator.maybeOf(ctx);
          if (navigator != null && navigator.canPop()) {
            navigator.pop();
            return true;
          }
          return false;
        },
        child: Stack(
        children: <Widget>[
          // 点空白处关闭：铺满全屏的透明点击层
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(ctx).maybePop(),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: width,
            child: _MenuCard<T>(
              title: title,
              actions: actions,
              surface: surface,
              onSurface: onSurface,
              muted: muted,
              lineColor: lineColor,
              destructiveColor: destructiveColor,
            ),
          ),
        ],
        ),
      );
    },
    transitionBuilder: (BuildContext ctx, Animation<double> animation,
        Animation<double> secondaryAnimation, Widget child) {
      final CurvedAnimation curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          alignment: effectiveAnchor.center.dy > screen.height / 2
              ? Alignment.bottomRight
              : Alignment.topRight,
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _MenuCard<T> extends StatelessWidget {
  const _MenuCard({
    required this.title,
    required this.actions,
    required this.surface,
    required this.onSurface,
    required this.muted,
    required this.lineColor,
    required this.destructiveColor,
  });

  final String? title;
  final List<AppleSheetAction<T>> actions;
  final Color surface;
  final Color onSurface;
  final Color muted;
  final Color lineColor;
  final Color destructiveColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: surface,
      elevation: 0,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: lineColor),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (title != null)
              Container(
                height: 36,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  title!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
              ),
            for (int i = 0; i < actions.length; i++) ...<Widget>[
              if (i > 0)
                Divider(height: 1, thickness: 1, color: lineColor),
              InkWell(
                onTap: () {
                  // 先关掉菜单再回调，避免回调里的新弹窗被一起 pop
                  Navigator.of(context).pop(actions[i].value);
                },
                child: SizedBox(
                  height: 46,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            actions[i].label,
                            style: TextStyle(
                              fontSize: 15,
                              color: actions[i].isDestructive
                                  ? destructiveColor
                                  : onSurface,
                              fontWeight: actions[i].isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (actions[i].isSelected)
                          Icon(CupertinoIcons.checkmark,
                              size: 17, color: muted),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

/// iOS 风格「更多」按钮（…）：点击后宽屏弹气泡菜单、窄屏弹底部操作表。
class AppleMoreButton<T> extends StatelessWidget {
  const AppleMoreButton({
    super.key,
    this.title,
    this.actions,
    this.onSelected,
    this.onPressed,
    this.tooltip = '更多',
    this.icon = CupertinoIcons.ellipsis_circle,
    this.color,
    this.size = 24,
  });

  final String? title;
  final List<AppleSheetAction<T>>? actions;
  final ValueChanged<T>? onSelected;
  final VoidCallback? onPressed;
  final String tooltip;
  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (BuildContext buttonContext) {
        return IconButton(
          icon: Icon(icon, size: size, color: color),
          tooltip: tooltip,
          onPressed: () async {
            final List<AppleSheetAction<T>>? items = actions;
            if (items == null) {
              onPressed?.call();
              return;
            }
            final RenderBox? box =
                buttonContext.findRenderObject() as RenderBox?;
            final Rect? anchor = box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size;
            final T? value = await showAppleMenu<T>(
              context,
              title: title,
              actions: items,
              anchor: anchor,
            );
            if (value != null) onSelected?.call(value);
          },
        );
      },
    );
  }
}

/// iOS 风格确认弹窗（CupertinoAlertDialog）：取消 + 确认（可设为红色破坏性操作）。
Future<bool> showAppleConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool destructive = false,
}) async {
  final bool? ok = await showCupertinoDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => CupertinoAlertDialog(
      title: Text(title),
      content: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(message),
      ),
      actions: <Widget>[
        CupertinoDialogAction(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelLabel),
        ),
        CupertinoDialogAction(
          isDestructiveAction: destructive,
          isDefaultAction: !destructive,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// iOS 风格提示弹窗（只有一个「好」按钮）。
Future<void> showAppleAlert(
  BuildContext context, {
  required String title,
  String? message,
  String buttonLabel = '好',
}) {
  return showCupertinoDialog<void>(
    context: context,
    builder: (BuildContext ctx) => CupertinoAlertDialog(
      title: Text(title),
      content: message == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(message),
            ),
      actions: <Widget>[
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(buttonLabel),
        ),
      ],
    ),
  );
}

/// iOS 风格输入弹窗：返回去掉首尾空白后的文本，取消返回 null。
Future<String?> showAppleInputDialog(
  BuildContext context, {
  required String title,
  String? message,
  String initialValue = '',
  String? hintText,
  int? maxLength,
  String confirmLabel = '确定',
}) async {
  final TextEditingController controller =
      TextEditingController(text: initialValue);
  final String? result = await showCupertinoDialog<String>(
    context: context,
    builder: (BuildContext ctx) => CupertinoAlertDialog(
      title: Text(title),
      content: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(message),
              ),
            CupertinoTextField(
              controller: controller,
              autofocus: true,
              placeholder: hintText,
              maxLength: maxLength,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              style: const TextStyle(fontSize: 15),
              decoration: BoxDecoration(
                color: CupertinoColors.systemBackground.resolveFrom(ctx),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: CupertinoColors.separator.resolveFrom(ctx),
                  width: 0.5,
                ),
              ),
              onSubmitted: (String value) =>
                  Navigator.of(ctx).pop(value.trim()),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        CupertinoDialogAction(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('取消'),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}
