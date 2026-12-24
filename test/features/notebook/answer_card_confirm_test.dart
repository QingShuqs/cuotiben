import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/data/files/image_storage_service.dart';
import 'package:smart_wrong_notebook/src/data/remote/ai/ai_analysis_service.dart';
import 'package:smart_wrong_notebook/src/data/repositories/question_repository.dart';
import 'package:smart_wrong_notebook/src/data/repositories/settings_repository.dart';
import 'package:smart_wrong_notebook/src/data/services/answer_image_service.dart';
import 'package:smart_wrong_notebook/src/domain/models/analysis_result.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/notebook/presentation/question_detail_screen.dart';

/// 直接用内存 map 顶掉答案图存储，避免测试依赖 SharedPreferences 的时序。
class _FakeAnswerImageService extends AnswerImageService {
  _FakeAnswerImageService(this.data);

  final Map<String, String> data;

  @override
  Future<Map<String, String>> loadAll() async => Map<String, String>.from(data);

  @override
  Future<void> saveAll(Map<String, String> map) async {
    data
      ..clear()
      ..addAll(map);
  }
}

QuestionRecord _question(String id) {
  return QuestionRecord.draft(
    id: id,
    imagePath: '',
    subject: Subject.math,
    recognizedText: '题目 $id',
  ).copyWith(
    contentStatus: ContentStatus.ready,
    masteryLevel: MasteryLevel.newQuestion,
  );
}

void main() {
  // 详情页会读复习记录（走 SharedPreferences），必须先把 mock 装上，
  // 否则 provider 永远停在 loading，pumpAndSettle 会超时
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  late File answerFile;

  setUp(() async {
    final Directory imagesDir =
        await ImageStorageService.resolveImagesDirectory();
    answerFile = File('${imagesDir.path}/answer_confirm_test.jpg');
    await answerFile.writeAsBytes(List<int>.generate(32, (i) => i), flush: true);
  });

  tearDown(() async {
    if (await answerFile.exists()) await answerFile.delete();
  });

  /// 起详情页。[withAnswer] 为真时预置一张答案图；
  /// [questionImagePath] 非空时题目带图；[withAnalysis] 为真时带解析结果。
  Future<ProviderContainer> pumpDetail(
    WidgetTester tester, {
    required bool withAnswer,
    String? questionImagePath,
    bool withAnalysis = false,
  }) async {
    final Map<String, String> answers = <String, String>{
      if (withAnswer) 'q1': answerFile.path,
    };

    final repository = InMemoryQuestionRepository();
    var question = _question('q1');
    if (questionImagePath != null) {
      question = question.copyWith(imagePath: questionImagePath);
    }
    if (withAnalysis) {
      question = question.copyWith(
        analysisResult: const AnalysisResult(
          finalAnswer: 'x=2',
          steps: <String>['移项', '求解'],
          aiTags: <String>['一次方程'],
          knowledgePoints: <String>['等式性质'],
          mistakeReason: '移项错误',
          studyAdvice: '注意符号',
        ),
      );
    }
    await repository.saveDraft(question);

    final container = ProviderContainer(
      overrides: <Override>[
        questionRepositoryProvider.overrideWithValue(repository),
        settingsRepositoryProvider
            .overrideWithValue(InMemorySettingsRepository()),
        aiAnalysisServiceProvider.overrideWithValue(AiAnalysisService.fake()),
        answerImagesProvider.overrideWith(
          (ref) => AnswerImagesNotifier(_FakeAnswerImageService(answers)),
        ),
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

  Future<void> scrollTo(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  /// 滚动到答案卡右上角的溢出菜单按钮。详情页是懒加载 ListView 且板块位置
  /// 会随布局调整变化，必须滚到目标本体再点，不能借道其它元素的位置。
  Future<void> scrollToAnswerMenu(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byIcon(CupertinoIcons.ellipsis),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('有答案图时点「重拍」先弹二次确认', (tester) async {
    await pumpDetail(tester, withAnswer: true);
    await scrollTo(tester, '重拍');

    await tester.tap(find.text('重拍'));
    await tester.pumpAndSettle();

    expect(find.text('更换答案图？'), findsOneWidget);

    // 取消后不应进入选图流程（测试环境里 image_picker 会直接失败）
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('更换答案图？'), findsNothing);
    expect(find.text('重拍'), findsOneWidget);
  });

  testWidgets('没有答案图时点「拍照添加」不弹确认，直接走选图', (tester) async {
    await pumpDetail(tester, withAnswer: false);
    await scrollTo(tester, '拍照添加');

    await tester.tap(find.text('拍照添加'));
    await tester.pumpAndSettle();

    expect(find.text('更换答案图？'), findsNothing);
    expect(find.text('拍照添加'), findsOneWidget);
  });

  testWidgets('删除答案收进右上角菜单，取消后答案图还在', (tester) async {
    final container = await pumpDetail(tester, withAnswer: true);
    await scrollToAnswerMenu(tester);

    // 卡片上不再有直接可点的「删除答案」
    expect(find.text('删除答案'), findsNothing);

    await tester.tap(find.byIcon(CupertinoIcons.ellipsis));
    await tester.pumpAndSettle();
    expect(find.text('删除答案'), findsOneWidget);

    await tester.tap(find.text('删除答案'));
    await tester.pumpAndSettle();
    expect(find.text('删除答案图？'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(container.read(answerImagesProvider)['q1'], answerFile.path);
  });

  testWidgets('菜单里确认删除后才真的删掉答案图', (tester) async {
    final container = await pumpDetail(tester, withAnswer: true);
    await scrollToAnswerMenu(tester);

    await tester.tap(find.byIcon(CupertinoIcons.ellipsis));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除答案'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(container.read(answerImagesProvider).containsKey('q1'), isFalse);
    // 删完答案图，右上角菜单也跟着消失
    expect(find.byIcon(CupertinoIcons.ellipsis), findsNothing);
  });

  testWidgets('解析板块排在标准答案之后，易错点可见且不再出现解析依据两图', (tester) async {
    await pumpDetail(
      tester,
      withAnswer: true,
      questionImagePath: answerFile.path,
      withAnalysis: true,
    );

    // 更名后卡片标题是「标准答案」，「我的答案」不再出现
    await scrollTo(tester, '标准答案');
    expect(find.text('我的答案'), findsNothing);

    // 解析结果卡片仍保留答案
    await scrollTo(tester, '正确答案');
    expect(find.text('正确答案'), findsOneWidget);

    // 易错点（原「错因分析」）仍在，解析依据两图已移除
    await scrollTo(tester, '易错点');
    expect(find.text('易错点'), findsOneWidget);
    expect(find.text('解析依据'), findsNothing);
    expect(find.text('原题图'), findsNothing);
    expect(find.text('答案图'), findsNothing);
  });
}
