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

  @override
  Future<String> saveProcessedImage(List<int> bytes,
      {String ext = '.jpg', bool compress = true}) async {
    savedBytes = Uint8List.fromList(bytes);
    return '/fake/cropped$ext';
  }
}

void main() {
  testWidgets(
      'crop → enhance → system back returns to crop with original photo, then home',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2328, 1120);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final Directory tempDir =
        Directory.systemTemp.createTempSync('capture_back_test_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final img.Image image = img.Image(width: 240, height: 160);
    img.fill(image, color: img.ColorRgb8(236, 238, 245));
    final String imagePath = '${tempDir.path}/source.png';
    File(imagePath).writeAsBytesSync(img.encodePng(image));

    final _FakeStorage storage = _FakeStorage();
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      imageStorageServiceProvider.overrideWithValue(storage),
    ]);
    addTearDown(container.dispose);

    final GoRouter router = GoRouter(
      initialLocation: '/',
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  container.read(captureSourcePathProvider.notifier).state =
                      imagePath;
                  container.read(currentQuestionProvider.notifier).state =
                      QuestionRecord.draft(
                    id: 'q-flow',
                    imagePath: imagePath,
                    subject: Subject.math,
                    recognizedText: '',
                  );
                  context.push('/capture/crop');
                },
                child: const Text('START_CAPTURE'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/capture/crop',
          builder: (_, __) => const ImageCropScreen(purpose: 'question'),
        ),
        GoRoute(
          path: '/capture/enhance',
          builder: (_, __) => const Scaffold(body: Text('ENHANCE_PAGE')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('START_CAPTURE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    for (int i = 0;
        i < 10 && find.text('正在加载图片...').evaluate().isNotEmpty;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('完成裁剪'), findsOneWidget);

    // 选 1:1 并完成裁剪 → 进入处理页
    await tester.tap(find.text('1:1'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.textContaining('完成裁剪'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 900));
    });
    await tester.pumpAndSettle();
    expect(find.text('ENHANCE_PAGE'), findsOneWidget);
    expect(container.read(currentQuestionProvider)?.imagePath,
        '/fake/cropped.jpg');

    // 系统返回：处理页 → 裁剪页（保留刚才的 1:1 选择，且仍基于原图 240×160）
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('ENHANCE_PAGE'), findsNothing);
    expect(find.text('框选题目'), findsOneWidget);
    expect(find.text('完成裁剪'), findsOneWidget);

    // 重置后回到原图全幅（240×160 的 94% ≈ 226×150，证明不是裁出来的 160×160）
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    expect(find.text('完成裁剪'), findsOneWidget);

    // 再返回：裁剪页 → 主页
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('START_CAPTURE'), findsOneWidget);
  });
}
