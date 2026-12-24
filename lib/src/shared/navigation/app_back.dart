import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// 统一的返回动作：栈里有上一页就返回上一页；没有上一页（直接打开的页面）
/// 就回主页，而不是退出应用。仅在主页再返回才会退出。
void appGoBack(BuildContext context, {String fallback = '/'}) {
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router == null) {
    final NavigatorState? navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) navigator.pop();
    return;
  }
  if (router.canPop()) {
    router.pop();
  } else {
    router.go(fallback);
  }
}

/// 给被推入的路由包一层系统返回兜底：
/// 有上一页时正常 pop；没有上一页时去 [fallback]（默认主页），避免直接退出应用。
class AppBackGuard extends StatelessWidget {
  const AppBackGuard({super.key, required this.child, this.fallback = '/'});

  final Widget child;
  final String fallback;

  @override
  Widget build(BuildContext context) {
    final GoRouter? router = GoRouter.maybeOf(context);
    final bool canPop = router?.canPop() ?? false;
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        final GoRouter? r = GoRouter.maybeOf(context);
        if (r == null) return;
        if (r.canPop()) {
          r.pop();
        } else {
          r.go(fallback);
        }
      },
      child: child,
    );
  }
}

/// 底部导航同级页（错题本 / 设置）的返回兜底：先回主页，不直接退出应用。
class TabBackToHome extends StatelessWidget {
  const TabBackToHome({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        final GoRouter? router = GoRouter.maybeOf(context);
        if (router == null) return;
        if (router.canPop()) {
          router.pop();
        } else {
          router.go('/');
        }
      },
      child: child,
    );
  }
}
