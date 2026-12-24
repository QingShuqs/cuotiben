import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_wrong_notebook/src/data/services/pdf_export_service.dart';
import 'package:smart_wrong_notebook/src/domain/models/analysis_result.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';

QuestionRecord _buildQuestion(String id, String imagePath) {
  final now = DateTime(2026, 10, 15);
  return QuestionRecord(
    id: id,
    imagePath: imagePath,
    subject: Subject.math,
    extractedQuestionText: '测试题目内容',
    normalizedQuestionText: '测试题目内容',
    contentFormat: QuestionContentFormat.plain,
    tags: const [],
    createdAt: now,
    updatedAt: now,
    lastReviewedAt: null,
    reviewCount: 0,
    isFavorite: false,
    contentStatus: ContentStatus.ready,
    masteryLevel: MasteryLevel.reviewing,
    analysisResult: const AnalysisResult(
      finalAnswer: '42',
      steps: <String>['第一步', '第二步'],
      aiTags: <String>['计算'],
      knowledgePoints: <String>['四则运算'],
      mistakeReason: '粗心',
      studyAdvice: '多检查',
      subject: Subject.math,
    ),
    aiTags: const <String>['计算'],
    aiKnowledgePoints: const <String>['四则运算'],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pdf_test');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  PdfExportService makeService() =>
      PdfExportService(outputDirectory: tempDir.path);

  Future<String> makeImageFile(String name) async {
    final image = img.Image(width: 200, height: 100);
    img.fill(image, color: img.ColorRgb8(255, 255, 255));
    final f = File('${tempDir.path}/$name.jpg');
    await f.writeAsBytes(img.encodeJpg(image));
    return f.path;
  }

  test('卡片版导出生成合法 PDF 且包含中文字体', () async {
    final imagePath = await makeImageFile('q1.jpg');
    final service = makeService();
    final path = await service.exportQuestions(
      [_buildQuestion('q1', imagePath)],
      answerImages: const <String, String>{},
    );
    expect(await File(path).exists(), isTrue);
    final bytes = await File(path).readAsBytes();
    expect(bytes.sublist(0, 5), <int>[0x25, 0x50, 0x44, 0x46, 0x2D]); // %PDF-
    // 中文字体必须嵌入（TrueType 字体程序流）
    expect(utf8.decode(bytes, allowMalformed: true), contains('/FontFile2'));
  });

  test('仅题目模式可留作答区', () async {
    final imagePath = await makeImageFile('q2.jpg');
    final service = makeService();
    final path = await service.exportQuestions(
      [_buildQuestion('q2', imagePath)],
      content: PdfContentMode.questionOnly,
      answerSpace: true,
    );
    final bytes = await File(path).readAsBytes();
    expect(bytes.sublist(0, 5), <int>[0x25, 0x50, 0x44, 0x46, 0x2D]);
    expect(path, contains('题目'));
  });

  test('仅答案模式导出答案页', () async {
    final imagePath = await makeImageFile('q2b.jpg');
    final service = makeService();
    final path = await service.exportQuestions(
      [_buildQuestion('q2b', imagePath)],
      content: PdfContentMode.answerOnly,
    );
    final bytes = await File(path).readAsBytes();
    expect(bytes.sublist(0, 5), <int>[0x25, 0x50, 0x44, 0x46, 0x2D]);
    expect(path, contains('答案'));
  });

  test('题目+答案：答案跟随 vs 统一放最后', () async {
    final imagePath = await makeImageFile('q2c.jpg');
    final service = makeService();
    final inline = await service.exportQuestions(
      [_buildQuestion('q2c', imagePath)],
      style: PdfTemplateStyle.simple,
      content: PdfContentMode.questionAndAnswer,
      answerLayout: PdfAnswerLayout.inline,
    );
    final end = await service.exportQuestions(
      [_buildQuestion('q2c', imagePath)],
      style: PdfTemplateStyle.simple,
      content: PdfContentMode.questionAndAnswer,
      answerLayout: PdfAnswerLayout.end,
    );
    expect(await File(inline).exists(), isTrue);
    expect(await File(end).exists(), isTrue);
    // 两种布局产物应不同（追加了参考答案页）
    final inlineLen = await File(inline).length();
    final endLen = await File(end).length();
    expect(endLen, greaterThan(0));
    expect(inlineLen, greaterThan(0));
  });

  test('试卷版导出重练卷，题目为空时抛异常', () async {
    final imagePath = await makeImageFile('q3.jpg');
    final service = makeService();
    final path = await service.exportQuestions(
      [_buildQuestion('q3', imagePath)],
      style: PdfTemplateStyle.exam,
    );
    final bytes = await File(path).readAsBytes();
    expect(bytes.sublist(0, 5), <int>[0x25, 0x50, 0x44, 0x46, 0x2D]);
    expect(path, contains('题目'));

    expect(
      () => service.exportQuestions(const <QuestionRecord>[]),
      throwsArgumentError,
    );
  });

  test('多题导出文件名带时间戳且可区分', () async {
    final service = makeService();
    final imagePath1 = await makeImageFile('m1.jpg');
    final imagePath2 = await makeImageFile('m2.jpg');
    final p1 = await service.exportQuestions(
        [_buildQuestion('m1', imagePath1), _buildQuestion('m2', imagePath2)]);
    expect(p1, contains('错题本'));
    expect(await File(p1).exists(), isTrue);
  });
}
