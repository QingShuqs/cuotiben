import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wrong_notebook/src/data/remote/ai/ai_analysis_service.dart';
import 'package:smart_wrong_notebook/src/data/repositories/settings_repository.dart';
import 'package:smart_wrong_notebook/src/domain/models/analysis_result.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_split_result.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';

const AnalysisResult _stubAnalysis = AnalysisResult(
  subject: Subject.math,
  finalAnswer: '答案',
  steps: <String>['步骤'],
  aiTags: <String>[],
  knowledgePoints: <String>[],
  mistakeReason: '',
  studyAdvice: '',
);

TestAiAnalysisService _service() => TestAiAnalysisService(
      settingsRepository: InMemorySettingsRepository(),
      extractionResult: const AiQuestionExtractionResult(
        extractedQuestionText: '',
        normalizedQuestionText: '',
      ),
      analysisResultValue: _stubAnalysis,
    );

QuestionSplitResult _splitOf(List<String> texts) => QuestionSplitResult(
      sourceText: texts.join('\n'),
      strategy: QuestionSplitStrategy.numbered,
      candidates: <QuestionSplitCandidate>[
        for (int i = 0; i < texts.length; i++)
          QuestionSplitCandidate(
            id: 'candidate-${i + 1}',
            order: i + 1,
            text: texts[i],
            strategy: QuestionSplitStrategy.numbered,
          ),
      ],
    );

void main() {
  late File image;

  setUp(() async {
    image = File(
        '${Directory.systemTemp.path}/split_image_test_${DateTime.now().microsecondsSinceEpoch}.jpg');
    await image.writeAsBytes(List<int>.generate(16, (i) => i), flush: true);
  });

  tearDown(() async {
    if (await image.exists()) await image.delete();
  });

  group('多题子题解析必须带上题图', () {
    test('子题只剩一个题号时也要把图发给模型', () async {
      final service = _service();

      final results = await service.analyzeSplitCandidates(
        questionId: 'q1',
        subjectName: Subject.math.name,
        splitResult: _splitOf(<String>['第15题', '第16题']),
        imagePath: image.path,
      );

      expect(results, hasLength(2));
      expect(
        service.analysisImageCallCount,
        2,
        reason: '子题文本只有题号，图片是唯一信息来源，不能被过滤掉',
      );
    });

    test('几何题子题带图', () async {
      final service = _service();

      await service.analyzeSplitCandidates(
        questionId: 'q1',
        subjectName: Subject.math.name,
        splitResult: _splitOf(<String>['如图，求阴影部分面积是多少？']),
        imagePath: image.path,
      );

      expect(service.analysisImageCallCount, 1);
    });

    test('化学子题只有题号时同样带图（历史 bug：化学不在数学/物理/科学白名单里）',
        () async {
      final service = _service();

      await service.analyzeSplitCandidates(
        questionId: 'q1',
        subjectName: Subject.chemistry.name,
        splitResult: _splitOf(<String>['第7题']),
        imagePath: image.path,
      );

      expect(service.analysisImageCallCount, 1);
    });

    test('自定义科目子题只有题号时同样带图', () async {
      final service = _service();

      await service.analyzeSplitCandidates(
        questionId: 'q1',
        subjectName: '科学探究',
        splitResult: _splitOf(<String>['第3题']),
        imagePath: image.path,
      );

      expect(service.analysisImageCallCount, 1);
    });

    test('文本自足的子题不带图，避免同一张卷子重复上传', () async {
      final service = _service();

      final results = await service.analyzeSplitCandidates(
        questionId: 'q1',
        subjectName: Subject.math.name,
        splitResult: _splitOf(<String>['2. 解方程 x+2=5。', '3. 计算 7×8。']),
        imagePath: image.path,
      );

      expect(results, hasLength(2));
      expect(
        service.analysisImageCallCount,
        0,
        reason: '这两道子题文本已经说清楚了，不需要配图；'
            '否则十几道子题的卷子会把同一张图重复上传十几遍',
      );
    });

    test('「第15题（1）」这种叠了两层编号的也认得出是纯题号', () async {
      final service = _service();

      await service.analyzeSplitCandidates(
        questionId: 'q1',
        subjectName: Subject.math.name,
        splitResult: _splitOf(<String>['第15题（1）']),
        imagePath: image.path,
      );

      expect(service.analysisImageCallCount, 1);
    });
  });

  group('decideImageUsage', () {
    test('题号 + 有图 → 带图', () {
      final usage = _service()
          .decideImageUsage('第15题', Subject.math.name, imagePath: image.path);

      expect(usage.sendImage, isTrue);
      expect(usage.analyzeImageFirst, isTrue);
    });

    test('图片文件不存在时不发图', () {
      final usage = _service().decideImageUsage(
        '第15题',
        Subject.math.name,
        imagePath: '${image.path}.missing',
      );

      expect(usage.sendImage, isFalse);
    });

    test('没有图片路径时不发图', () {
      final usage =
          _service().decideImageUsage('第15题', Subject.math.name, imagePath: null);

      expect(usage.sendImage, isFalse);
    });

    test('题干足够长、又不含图形线索时不必发图', () {
      // 数学/物理/科学的题干在 80 字以内本来就默认带图（既有设计），
      // 所以这里要写一条明显超过 80 字、且不含图形线索的题干
      const String text =
          '某商店购进一批文具，每支钢笔的进价是12元，售价是18元；每本笔记本的进价是5元，'
          '售价是8元。商店一共购进了30支钢笔和50本笔记本，全部卖完之后可以获得的利润是多少元？'
          '请写出完整的计算过程，并说明每一步的依据。';

      final usage = _service()
          .decideImageUsage(text, Subject.math.name, imagePath: image.path);

      expect(usage.sendImage, isFalse);
    });

    test('题干里出现「如图」时发图', () {
      const String text =
          '如图，在长方形ABCD中，已知AB等于8厘米，BC等于6厘米，求阴影部分的面积是多少平方厘米？';

      final usage = _service()
          .decideImageUsage(text, Subject.math.name, imagePath: image.path);

      expect(usage.sendImage, isTrue);
    });

    test('题干为空且没有图片时，仍按看图模式写 prompt', () {
      final usage =
          _service().decideImageUsage('', Subject.math.name, imagePath: null);

      expect(usage.analyzeImageFirst, isTrue);
      expect(usage.sendImage, isFalse);
    });
  });
}
