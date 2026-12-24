import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/shared/navigation/app_back.dart';

GoRouter _buildRouter({
  String initialLocation = '/',
  bool guardSecond = true,
  bool tabGuard = false,
}) {
  Widget guarded(Widget child) =>
      guardSecond ? AppBackGuard(child: child) : child;
  return GoRouter(
    initialLocation: initialLocation,
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, _) => Scaffold(
          body: Column(
            children: <Widget>[
              const Text('HOME'),
              TextButton(
                onPressed: () => context.push('/detail'),
                child: const Text('GO_DETAIL'),
              ),
              TextButton(
                onPressed: () => context.push('/second'),
                child: const Text('GO_SECOND'),
              ),
            ],
          ),
        ),
      ),
      GoRoute(
        path: '/detail',
        builder: (_, __) =>
            guarded(const Scaffold(body: Text('DETAIL_PAGE'))),
      ),
      GoRoute(
        path: '/second',
        builder: (_, __) => tabGuard
            ? const TabBackToHome(child: Scaffold(body: Text('SECOND_PAGE')))
            : guarded(const Scaffold(body: Text('SECOND_PAGE'))),
      ),
    ],
  );
}

void main() {
  testWidgets('system back pops to previous page when stack has one',
      (WidgetTester tester) async {
    final GoRouter router = _buildRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('GO_DETAIL'));
    await tester.pumpAndSettle();
    expect(find.text('DETAIL_PAGE'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('DETAIL_PAGE'), findsNothing);
  });

  testWidgets('system back on a top-level page goes home instead of exiting',
      (WidgetTester tester) async {
    final GoRouter router = _buildRouter(initialLocation: '/detail');
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('DETAIL_PAGE'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('system back on a sibling tab page returns home',
      (WidgetTester tester) async {
    final GoRouter router =
        _buildRouter(initialLocation: '/second', tabGuard: true);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('SECOND_PAGE'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('appGoBack pops when possible and uses fallback otherwise',
      (WidgetTester tester) async {
    late BuildContext ctx;
    final GoRouter router = GoRouter(
      initialLocation: '/',
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, _) {
            ctx = context;
            return const Scaffold(body: Text('HOME'));
          },
        ),
        GoRoute(
          path: '/other',
          builder: (_, __) => const Scaffold(body: Text('OTHER')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    appGoBack(ctx, fallback: '/other');
    await tester.pumpAndSettle();
    expect(find.text('OTHER'), findsOneWidget);
  });
}
