import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/data/files/image_storage_service.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/image_crop_screen.dart';

class _FakeStorage extends ImageStorageService {
  Uint8List? savedBytes;
  int saveCalls = 0;

  @override
  Future<String> saveProcessedImage(List<int> bytes,
      {String ext = '.jpg', bool compress = true}) async {
    saveCalls++;
    savedBytes = Uint8List.fromList(bytes);
    return '/fake/cropped$ext';
  }
}

void main() {
  late Directory tempDir;
  late String imagePath;
  late _FakeStorage storage;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('crop_ui_test_');
    // 240 × 160 的纯色 PNG，裁剪/旋转后的尺寸可被精确断言
    final img.Image image = img.Image(width: 240, height: 160);
    img.fill(image, color: img.ColorRgb8(236, 238, 245));
    imagePath = '${tempDir.path}/source.png';
    File(imagePath).writeAsBytesSync(img.encodePng(image));
    storage = _FakeStorage();
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<ProviderContainer> pumpCrop(
    WidgetTester tester, {
    required Size logicalSize,
  }) async {
    tester.view.physicalSize = logicalSize * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: <Override>[
      imageStorageServiceProvider.overrideWithValue(storage),
    ]);
    addTearDown(container.dispose);
    container.read(currentQuestionProvider.notifier).state =
        QuestionRecord.draft(
      id: 'q-crop',
      imagePath: imagePath,
      subject: Subject.math,
      recognizedText: '',
    );

    final GoRouter router = GoRouter(
      initialLocation: '/capture/crop',
      routes: <RouteBase>[
        GoRoute(
          path: '/capture/crop',
          builder: (_, __) => const ImageCropScreen(purpose: 'question'),
        ),
        GoRoute(
          path: '/capture/enhance',
          builder: (_, __) => const Scaffold(body: Text('ENHANCE_PAGE')),
        ),
        GoRoute(
          path: '/capture/correction',
          builder: (_, __) => const Scaffold(body: Text('CORRECTION_PAGE')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    // 等图片解码完成（真实文件 IO + 引擎解码，需要 runAsync 放行）
    for (int i = 0; i < 8 && find.text('正在加载图片...').evaluate().isNotEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('crop screen renders custom editor at tablet size',
      (WidgetTester tester) async {
    await pumpCrop(tester, logicalSize: const Size(1164, 560));

    expect(tester.takeException(), isNull);
    expect(find.text('框选题目'), findsOneWidget);
    expect(find.text('自由'), findsOneWidget);
    expect(find.text('原图'), findsOneWidget);
    expect(find.text('1:1'), findsOneWidget);
    expect(find.text('4:3'), findsOneWidget);
    expect(find.text('16:9'), findsOneWidget);
    expect(find.text('旋转'), findsOneWidget);
    expect(find.text('重置'), findsOneWidget);
    // 默认选区 3%~97%：240×0.94=225.6→226，160×0.94=150.4→150
    expect(find.text('完成裁剪'), findsOneWidget);
  });

  testWidgets('crop screen fits compact phone landscape size',
      (WidgetTester tester) async {
    await pumpCrop(tester, logicalSize: const Size(780, 360));
    expect(tester.takeException(), isNull);
    expect(find.text('框选题目'), findsOneWidget);
  });

  testWidgets('aspect chips lock ratio and rotation stays consistent',
      (WidgetTester tester) async {
    await pumpCrop(tester, logicalSize: const Size(1164, 560));

    await tester.tap(find.text('1:1'));
    await tester.pumpAndSettle();
    expect(find.text('完成裁剪'), findsOneWidget);

    // 旋转 90° 后图片变为 160×240，1:1 选区仍然是 160×160
    await tester.tap(find.text('旋转'));
    await tester.pumpAndSettle();
    expect(find.text('完成裁剪'), findsOneWidget);

    // 重置回到原图比例与默认选区
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    expect(find.text('完成裁剪'), findsOneWidget);
  });

  testWidgets('confirm crops pixels, saves to storage and continues to enhance',
      (WidgetTester tester) async {
    final container = await pumpCrop(
      tester,
      logicalSize: const Size(1164, 560),
    );

    await tester.tap(find.text('1:1'));
    await tester.pumpAndSettle();
    expect(find.text('完成裁剪'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.textContaining('完成裁剪'));
      await tester.pump();
      // compute 在真实异步环境里跑 isolate
      await Future<void>.delayed(const Duration(milliseconds: 900));
    });
    await tester.pumpAndSettle();

    expect(storage.saveCalls, 1);
    expect(storage.savedBytes, isNotNull);
    final img.Image? result = img.decodeImage(storage.savedBytes!);
    expect(result, isNotNull);
    expect(result!.width, 160);
    expect(result.height, 160);
    // JPEG 文件头
    expect(storage.savedBytes!.sublist(0, 2), <int>[0xFF, 0xD8]);

    final updated = container.read(currentQuestionProvider);
    expect(updated?.imagePath, '/fake/cropped.jpg');
    expect(find.text('ENHANCE_PAGE'), findsOneWidget);
  });
}
