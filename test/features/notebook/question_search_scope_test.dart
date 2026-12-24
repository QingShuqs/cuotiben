import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/domain/models/analysis_result.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';

QuestionRecord _record({
  String id = 'q1',
  String sourceNote = '',
  String text = '',
  List<String> aiTags = const <String>[],
  List<String> customTags = const <String>[],
  List<String> knowledgePoints = const <String>[],
  AnalysisResult? analysis,
}) {
  final DateTime now = DateTime(2026, 1, 1);
  return QuestionRecord(
    id: id,
    imagePath: '',
    subject: Subject.math,
    extractedQuestionText: text,
    normalizedQuestionText: text,
    contentFormat: QuestionContentFormat.plain,
    tags: const <String>[],
    createdAt: now,
    updatedAt: now,
    lastReviewedAt: null,
    reviewCount: 0,
    isFavorite: false,
    contentStatus: ContentStatus.ready,
    masteryLevel: MasteryLevel.newQuestion,
    analysisResult: analysis,
    aiTags: aiTags,
    customTags: customTags,
    aiKnowledgePoints: knowledgePoints,
    sourceNote: sourceNote,
  );
}

void main() {
  group('questionMatchesQuery', () {
    test('matches by source note (题号)', () {
      expect(questionMatchesQuery(_record(sourceNote: 'A1.1'), 'a1.1'), isTrue);
    });

    test('matches by question text', () {
      expect(
        questionMatchesQuery(_record(text: '已知 x+1=3，求 x'), 'x+1'),
        isTrue,
      );
    });

    test('matches by ai tag', () {
      expect(
        questionMatchesQuery(_record(aiTags: <String>['顺序表']), '顺序表'),
        isTrue,
      );
    });

    test('matches by custom tag', () {
      expect(
        questionMatchesQuery(_record(customTags: <String>['重点题']), '重点'),
        isTrue,
      );
    });

    test('matches by knowledge point', () {
      expect(
        questionMatchesQuery(
          _record(knowledgePoints: <String>['时间复杂度']),
          '复杂度',
        ),
        isTrue,
      );
    });

    test('matches by analysis content', () {
      final AnalysisResult analysis = AnalysisResult(
        finalAnswer: 'x = 2',
        steps: const <String>['移项得到 x = 2'],
        aiTags: const <String>[],
        mistakeReason: '忘记讨论定义域导致漏解',
        studyAdvice: '',
        knowledgePoints: const <String>['函数定义域'],
      );
      expect(
        questionMatchesQuery(_record(analysis: analysis), '定义域'),
        isTrue,
      );
      expect(
        questionMatchesQuery(_record(analysis: analysis), '移项'),
        isTrue,
      );
    });

    test('does not match unrelated query', () {
      expect(
        questionMatchesQuery(
          _record(sourceNote: 'A1.1', aiTags: <String>['顺序表']),
          'zzz',
        ),
        isFalse,
      );
    });
  });
}