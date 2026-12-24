import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/data/repositories/settings_repository.dart';
import 'package:smart_wrong_notebook/src/data/services/image_enhance_service.dart';
import 'package:smart_wrong_notebook/src/domain/models/ai_provider_config.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/image_enhance_screen.dart';

class _FakeSettingsRepo implements SettingsRepository {
  _FakeSettingsRepo({this.config});

  final AiProviderConfig? config;

  @override
  Future<AiProviderConfig?> getAiProviderConfig() async => config;

  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> saveAiProviderConfig(AiProviderConfig config) async {}

  @override
  Future<void> setString(String key, String value) async {}
}

class _FakeEnhanceService extends ImageEnhanceService {
  int calls = 0;

  @override
  Future<String> processAndSave(
    String inputPath,
    ImageProcessMode mode, {
    int dehandwritingStrength = 32,
  }) async {
    calls++;
    return inputPath;
  }
}

void main() {
  late Directory tempDir;
  late String imagePath;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('enhance_ui_test_');
    final image = img.Image(width: 160, height: 120);
    img.fill(image, color: img.ColorRgb8(240, 240, 240));
    imagePath = '${tempDir.path}/question.png';
    File(imagePath).writeAsBytesSync(img.encodePng(image));
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    required Size logicalSize,
    AiProviderConfig? config,
  }) async {
    tester.view.physicalSize = logicalSize * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: <Override>[
      settingsRepositoryProvider.overrideWithValue(
        _FakeSettingsRepo(config: config),
      ),
      imageEnhanceServiceProvider.overrideWithValue(_FakeEnhanceService()),
    ]);
    addTearDown(container.dispose);
    container.read(currentQuestionProvider.notifier).state =
        QuestionRecord.draft(
      id: 'q-ui',
      imagePath: imagePath,
      subject: Subject.math,
      recognizedText: '测试题目',
    );

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: ImageEnhanceScreen(purpose: 'question'),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('question enhance screen renders at tablet landscape size',
      (WidgetTester tester) async {
    await pumpScreen(
      tester,
      logicalSize: const Size(1164, 560),
      config: const AiProviderConfig(
        id: 'p',
        displayName: '测试',
        baseUrl: 'https://api.example.com',
        model: 'test-model',
        apiKey: 'key',
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('图片处理'), findsOneWidget);
    expect(find.text('原图'), findsOneWidget);
    // 分段控件里的「增强」+ 预览左上角的当前模式标签
    expect(find.text('增强'), findsNWidgets(2));
    expect(find.text('去手写'), findsOneWidget);
    expect(find.text('手动擦除'), findsOneWidget);
    expect(find.text('AI 解析并录入'), findsOneWidget);
    expect(find.text('仅保存'), findsOneWidget);
    expect(find.text('保存到'), findsOneWidget);
  });

  testWidgets('question enhance screen fits compact phone landscape size',
      (WidgetTester tester) async {
    await pumpScreen(tester, logicalSize: const Size(780, 360));

    expect(tester.takeException(), isNull);
    expect(find.text('保存到错题本'), findsOneWidget);
    expect(find.text('仅保存'), findsNothing);
  });
}
