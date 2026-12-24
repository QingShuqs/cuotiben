import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/data/remote/ai/ai_analysis_service.dart';
import 'package:smart_wrong_notebook/src/data/repositories/question_repository.dart';
import 'package:smart_wrong_notebook/src/data/repositories/settings_repository.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/notebook/presentation/question_detail_screen.dart';

QuestionRecord _question(String id) {
  return QuestionRecord.draft(
    id: id,
    imagePath: '/tmp/$id.jpg',
    subject: Subject.math,
    recognizedText: '题目 $id',
  ).copyWith(
    contentStatus: ContentStatus.ready,
    masteryLevel: MasteryLevel.newQuestion,
  );
}

/// 在 widget 树构建之前就把 currentQuestion 写入容器，
/// 避免在 build 阶段修改 provider。
Future<ProviderContainer> _pumpDetail(
  WidgetTester tester,
  QuestionRecord question,
) async {
  final repository = InMemoryQuestionRepository();
  await repository.saveDraft(question);

  final container = ProviderContainer(
    overrides: <Override>[
      questionRepositoryProvider.overrideWithValue(repository),
      settingsRepositoryProvider.overrideWithValue(InMemorySettingsRepository()),
      aiAnalysisServiceProvider.overrideWithValue(AiAnalysisService.fake()),
    ],
  );
  addTearDown(container.dispose);
  container.read(currentQuestionProvider.notifier).state = question;

  final router = GoRouter(
    initialLocation: '/detail',
    routes: <RouteBase>[
      GoRoute(
        path: '/detail',
        builder: (_, __) => const QuestionDetailScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return container;
}

Future<void> _scrollTo(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(
    find.text(text),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('详情页展示复习记录卡与记录按钮', (tester) async {
    await _pumpDetail(tester, _question('q1'));

    await _scrollTo(tester, '复习记录');
    expect(find.text('复习记录'), findsOneWidget);
    expect(find.text('还没有复习记录'), findsOneWidget);
    expect(find.text('记录一次复习'), findsOneWidget);
  });

  testWidgets('点击记录按钮可选熟悉/模糊/忘记并写入历史', (tester) async {
    final container = await _pumpDetail(tester, _question('q1'));

    await _scrollTo(tester, '记录一次复习');
    await tester.tap(find.text('记录一次复习'));
    await tester.pumpAndSettle();

    expect(find.text('这次复习的结果'), findsOneWidget);
    for (final label in <String>['熟悉', '模糊', '忘记']) {
      expect(find.text(label), findsWidgets);
    }

    await tester.tap(find.text('熟悉'));
    await tester.pumpAndSettle();

    final logs = await container
        .read(reviewLogRepositoryProvider)
        .getByQuestionId('q1');
    expect(logs.length, 1);
    expect(logs.single.result, ReviewResult.familiar);

    final updated =
        await container.read(questionRepositoryProvider).getById('q1');
    expect(updated!.reviewCount, 1);
    expect(updated.lastReviewedAt, isNotNull);
  });

  testWidgets('点击历史记录可更正结果', (tester) async {
    final repository = InMemoryQuestionRepository();
    final question = _question('q1');
    await repository.saveDraft(question);

    final container = ProviderContainer(
      overrides: <Override>[
        questionRepositoryProvider.overrideWithValue(repository),
        settingsRepositoryProvider
            .overrideWithValue(InMemorySettingsRepository()),
        aiAnalysisServiceProvider.overrideWithValue(AiAnalysisService.fake()),
      ],
    );
    addTearDown(container.dispose);

    // 先在 widget 树之外写入一条「忘记」记录
    await container
        .read(reviewLogServiceProvider)
        .record('q1', ReviewResult.forgot);

    container.read(currentQuestionProvider.notifier).state = question;
    final router = GoRouter(
      initialLocation: '/detail',
      routes: <RouteBase>[
        GoRoute(
          path: '/detail',
          builder: (_, __) => const QuestionDetailScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();

    await _scrollTo(tester, '复习记录');
    expect(find.textContaining('已复习 1 次'), findsOneWidget);

    // 历史条目：找到包含「忘记」标签的那一行
    await tester.tap(find.text('忘记').first);
    await tester.pumpAndSettle();

    expect(find.text('删除这条记录'), findsOneWidget);
    await tester.tap(find.text('模糊'));
    await tester.pumpAndSettle();

    final logs =
        await container.read(reviewLogRepositoryProvider).getByQuestionId('q1');
    expect(logs.single.result, ReviewResult.vague);
  });

  testWidgets('记一次复习后详情页状态标签跟着变', (tester) async {
    final container = await _pumpDetail(tester, _question('q1'));

    // 还没有复习记录时是「待复习」
    expect(find.text('待复习'), findsWidgets);
    expect(find.text('已掌握'), findsNothing);

    await _scrollTo(tester, '记录一次复习');
    await tester.tap(find.text('记录一次复习'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('熟悉'));
    await tester.pumpAndSettle();

    // 记录后立刻变为「已掌握」，无需重进页面。
    // 掌握状态标签在页面顶部，而详情页是懒加载 ListView，
    // 刚才为了点按钮已经滚下去了，视口外的节点根本没构建，必须先滚回顶部。
    await tester.scrollUntilVisible(
      find.text('已掌握'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('已掌握'), findsWidgets);

    final updated =
        await container.read(questionRepositoryProvider).getById('q1');
    expect(updated!.masteryLevel, MasteryLevel.mastered);
  });

  testWidgets('记一次「忘记」则保持待复习', (tester) async {
    final container = await _pumpDetail(tester, _question('q1'));

    await _scrollTo(tester, '记录一次复习');
    await tester.tap(find.text('记录一次复习'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('忘记'));
    await tester.pumpAndSettle();

    final updated =
        await container.read(questionRepositoryProvider).getById('q1');
    expect(updated!.masteryLevel, MasteryLevel.newQuestion);
    expect(updated.reviewCount, 1);
  });

  testWidgets('自定义标签可以删除', (tester) async {
    final repository = InMemoryQuestionRepository();
    final question = _question('q1').copyWith(
      customTags: const <String>['易错', '课堂'],
    );
    await repository.saveDraft(question);

    final container = ProviderContainer(
      overrides: <Override>[
        questionRepositoryProvider.overrideWithValue(repository),
        settingsRepositoryProvider
            .overrideWithValue(InMemorySettingsRepository()),
        aiAnalysisServiceProvider.overrideWithValue(AiAnalysisService.fake()),
      ],
    );
    addTearDown(container.dispose);
    container.read(currentQuestionProvider.notifier).state = question;

    final router = GoRouter(
      initialLocation: '/detail',
      routes: <RouteBase>[
        GoRoute(
          path: '/detail',
          builder: (_, __) => const QuestionDetailScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();

    expect(find.text('易错'), findsOneWidget);
    expect(find.text('课堂'), findsOneWidget);

    // 删除「易错」：标签右侧的叉号
    await tester.tap(find.descendant(
      of: find.ancestor(
        of: find.text('易错'),
        matching: find.byType(Row),
      ).first,
      matching: find.byIcon(CupertinoIcons.xmark),
    ));
    await tester.pumpAndSettle();

    expect(find.text('删除标签'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(find.text('易错'), findsNothing);
    expect(find.text('课堂'), findsOneWidget);

    final updated =
        await container.read(questionRepositoryProvider).getById('q1');
    expect(updated!.customTags, <String>['课堂']);
  });

  testWidgets('删除历史记录会回退复习次数', (tester) async {
    final repository = InMemoryQuestionRepository();
    final question = _question('q1');
    await repository.saveDraft(question);

    final container = ProviderContainer(
      overrides: <Override>[
        questionRepositoryProvider.overrideWithValue(repository),
        settingsRepositoryProvider
            .overrideWithValue(InMemorySettingsRepository()),
        aiAnalysisServiceProvider.overrideWithValue(AiAnalysisService.fake()),
      ],
    );
    addTearDown(container.dispose);

    final service = container.read(reviewLogServiceProvider);
    final log = await service.record('q1', ReviewResult.familiar);
    expect((await repository.getById('q1'))!.reviewCount, 1);

    await service.remove(log);

    expect((await repository.getById('q1'))!.reviewCount, 0);
    expect(await service.logsOf('q1'), isEmpty);
  });
}
