import 'package:drift/drift.dart';
import 'package:smart_wrong_notebook/src/data/local/app_database.dart' as db;
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart'
    as domain;
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/domain/models/analysis_result.dart';
import 'package:smart_wrong_notebook/src/domain/models/generated_exercise.dart';
import 'package:smart_wrong_notebook/src/data/repositories/question_repository.dart';
import 'dart:convert';

class DriftQuestionRepository implements QuestionRepository {
  DriftQuestionRepository(this._db);
  final db.AppDatabase _db;

  @override
  Future<List<domain.QuestionRecord>> listAll() async {
    final rows = await _db.select(_db.questionRecords).get();
    if (rows.isEmpty) return <domain.QuestionRecord>[];

    // 一次把所有题目下的练习取出来按题目分组，避免逐题查询（N+1）。
    // 之前每道题都要单独查一次 generated_exercises，300 题就是 301 次查询。
    final exerciseRows = await (_db.select(_db.generatedExercises)
          ..orderBy([
            (t) => OrderingTerm.asc(t.roundIndex),
            (t) => OrderingTerm.asc(t.orderIndex),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
    final exercisesByQuestion = <String, List<db.GeneratedExercise>>{};
    for (final exercise in exerciseRows) {
      exercisesByQuestion
          .putIfAbsent(exercise.questionId, () => <db.GeneratedExercise>[])
          .add(exercise);
    }

    return rows
        .map((row) => _toModel(
              row,
              exercisesByQuestion[row.id] ?? const <db.GeneratedExercise>[],
            ))
        .toList();
  }

  @override
  Future<domain.QuestionRecord?> getById(String id) async {
    final row = await (_db.select(_db.questionRecords)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return null;
    final exerciseRows = await (_db.select(_db.generatedExercises)
          ..where((t) => t.questionId.equals(id))
          ..orderBy([
            (t) => OrderingTerm.asc(t.roundIndex),
            (t) => OrderingTerm.asc(t.orderIndex),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
    return _toModel(row, exerciseRows);
  }

  @override
  Future<void> saveDraft(domain.QuestionRecord record) async {
    await _db.into(_db.questionRecords).insertOnConflictUpdate(
          db.QuestionRecordsCompanion(
            id: Value(record.id),
            subject: Value(record.subject.name),
            originalImagePath: Value(record.imagePath),
            originalText: Value(record.extractedQuestionText),
            correctedText: Value(record.normalizedQuestionText),
            masteryLevel: Value(record.masteryLevel.name),
            contentStatus: Value(record.contentStatus.name),
            reviewCount: Value(record.reviewCount),
            nextReviewAt: Value(record.lastReviewedAt),
            createdAt: Value(record.createdAt),
            updatedAt: Value(record.updatedAt),
            aiAnalysisJson: Value(record.analysisResult != null
                ? jsonEncode(record.analysisResult!.toJson())
                : null),
            tags: Value(record.tags.join(',')),
            aiTags: Value(record.aiTags.join(',')),
            aiKnowledgePoints: Value(record.aiKnowledgePoints.join(',')),
            customTags: Value(record.customTags.join(',')),
            sourceNote: Value(record.sourceNote),
            parentQuestionId: Value(record.parentQuestionId),
            rootQuestionId: Value(record.rootQuestionId),
            splitOrder: Value(record.splitOrder),
            folderId: Value(record.folderId),
            isFavorite: Value(record.isFavorite),
          ),
        );

    await (_db.delete(_db.generatedExercises)
          ..where((t) => t.questionId.equals(record.id)))
        .go();
    if (record.savedExercises.isNotEmpty) {
      await _db.batch((batch) {
        batch.insertAll(
          _db.generatedExercises,
          record.savedExercises.map((exercise) {
            final roundIndex = exercise.roundIndex ?? 1;
            final normalized = exercise.copyWith(
              id: '${record.id}-round-$roundIndex-exercise-${(exercise.order ?? 0) + 1}',
              questionId: record.id,
            );
            return db.GeneratedExercisesCompanion.insert(
              id: normalized.id,
              questionId: normalized.questionId,
              generationMode: Value(normalized.generationMode.name),
              orderIndex: Value(normalized.order),
              difficulty: normalized.difficulty,
              question: normalized.question,
              answer: normalized.answer,
              explanation: Value(normalized.explanation),
              optionsJson: Value(normalized.options == null
                  ? null
                  : jsonEncode(normalized.options)),
              userAnswer: Value(normalized.userAnswer),
              isCorrect: Value(normalized.isCorrect),
              roundIndex: Value(normalized.roundIndex),
              roundTotal: Value(normalized.roundTotal),
              roundGroupId: Value(normalized.roundGroupId),
              sourceExerciseId: Value(normalized.sourceExerciseId),
              diagramDataJson: Value(normalized.diagramData == null
                  ? null
                  : jsonEncode(normalized.diagramData)),
              createdAt: normalized.createdAt,
            );
          }).toList(),
        );
      });
    }
  }

  @override
  Future<void> saveDrafts(List<domain.QuestionRecord> records) async {
    for (final record in records) {
      await saveDraft(record);
    }
  }

  @override
  Future<void> delete(String id) async {
    await (_db.delete(_db.aiConversationMessages)
          ..where((t) => t.questionId.equals(id)))
        .go();
    await (_db.delete(_db.generatedExercises)
          ..where((t) => t.questionId.equals(id)))
        .go();
    await (_db.delete(_db.questionRecords)..where((t) => t.id.equals(id))).go();
  }

  @override
  Future<void> update(domain.QuestionRecord record) => saveDraft(record);

  @override
  Future<void> updateReviewStats(
    String id, {
    required int reviewCount,
    DateTime? lastReviewedAt,
    required MasteryLevel masteryLevel,
  }) async {
    await (_db.update(_db.questionRecords)
          ..where((t) => t.id.equals(id)))
        .write(db.QuestionRecordsCompanion(
      reviewCount: Value(reviewCount),
      nextReviewAt: Value(lastReviewedAt),
      masteryLevel: Value(masteryLevel.name),
      updatedAt: Value(DateTime.now()),
    ));
  }

  @override
  Future<void> setFavorite(String id, bool favorite) async {
    await (_db.update(_db.questionRecords)
          ..where((t) => t.id.equals(id)))
        .write(db.QuestionRecordsCompanion(
      isFavorite: Value(favorite),
      updatedAt: Value(DateTime.now()),
    ));
  }

  @override
  Future<void> setFolder(String id, String? folderId,
      {Subject? subject}) async {
    await (_db.update(_db.questionRecords)
          ..where((t) => t.id.equals(id)))
        .write(db.QuestionRecordsCompanion(
      folderId: Value(folderId),
      subject: subject == null ? const Value.absent() : Value(subject.name),
      updatedAt: Value(DateTime.now()),
    ));
  }

  @override
  Future<void> setFolderBatch(List<String> ids, String? folderId,
      {Subject? subject}) async {
    if (ids.isEmpty) return;
    await (_db.update(_db.questionRecords)
          ..where((t) => t.id.isIn(ids)))
        .write(db.QuestionRecordsCompanion(
      folderId: Value(folderId),
      subject: subject == null ? const Value.absent() : Value(subject.name),
      updatedAt: Value(DateTime.now()),
    ));
  }

  domain.QuestionRecord _toModel(
    db.QuestionRecord row,
    List<db.GeneratedExercise> exerciseRows,
  ) {
    AnalysisResult? analysisResult;
    List<GeneratedExercise> legacyExercises = <GeneratedExercise>[];

    if (row.aiAnalysisJson != null && row.aiAnalysisJson!.isNotEmpty) {
      try {
        final decoded = jsonDecode(row.aiAnalysisJson!) as Map<String, dynamic>;
        analysisResult = AnalysisResult.fromJson(decoded);
        legacyExercises = ((decoded['generatedExercises'] as List?) ?? const [])
            .map((e) => GeneratedExercise.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        analysisResult = null;
      }
    }

    final savedExercises = exerciseRows.isNotEmpty
        ? exerciseRows.map(_toExerciseModel).toList()
        : legacyExercises
            .asMap()
            .entries
            .map((entry) => entry.value.copyWith(
                  questionId: row.id,
                  order: entry.value.order ?? entry.key,
                ))
            .toList();

    return domain.QuestionRecord(
      id: row.id,
      imagePath: row.originalImagePath ?? '',
      subject: Subject.values.firstWhere((s) => s.name == row.subject,
          orElse: () => Subject.unknown),
      extractedQuestionText: row.originalText,
      normalizedQuestionText: row.correctedText,
      contentFormat: domain.QuestionContentFormat.plain,
      tags: row.tags.isNotEmpty ? row.tags.split(',') : <String>[],
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      lastReviewedAt: row.nextReviewAt,
      reviewCount: row.reviewCount,
      isFavorite: row.isFavorite,
      contentStatus: ContentStatus.values.firstWhere(
          (c) => c.name == row.contentStatus,
          orElse: () => ContentStatus.processing),
      masteryLevel: MasteryLevel.values.firstWhere(
          (m) => m.name == row.masteryLevel,
          orElse: () => MasteryLevel.newQuestion),
      analysisResult: analysisResult,
      savedExercises: savedExercises,
      aiTags: row.aiTags.isNotEmpty ? row.aiTags.split(',') : <String>[],
      aiKnowledgePoints: row.aiKnowledgePoints.isNotEmpty
          ? row.aiKnowledgePoints.split(',')
          : <String>[],
      customTags:
          row.customTags.isNotEmpty ? row.customTags.split(',') : <String>[],
      sourceNote: row.sourceNote,
      parentQuestionId: row.parentQuestionId,
      rootQuestionId: row.rootQuestionId,
      splitOrder: row.splitOrder,
      folderId: row.folderId,
    );
  }

  GeneratedExercise _toExerciseModel(db.GeneratedExercise row) {
    final options = row.optionsJson == null || row.optionsJson!.isEmpty
        ? null
        : List<String>.from(jsonDecode(row.optionsJson!) as List);

    Map<String, dynamic>? diagramData;
    if (row.diagramDataJson != null && row.diagramDataJson!.isNotEmpty) {
      try {
        diagramData = jsonDecode(row.diagramDataJson!) as Map<String, dynamic>;
      } catch (_) {
        diagramData = null;
      }
    }

    return GeneratedExercise(
      id: row.id,
      questionId: row.questionId,
      generationMode: ExerciseGenerationMode.values.firstWhere(
        (mode) => mode.name == row.generationMode,
        orElse: () => ExerciseGenerationMode.practice,
      ),
      difficulty: row.difficulty,
      question: row.question,
      answer: row.answer,
      explanation: row.explanation ?? '',
      createdAt: row.createdAt,
      order: row.orderIndex,
      isCorrect: row.isCorrect,
      options: options,
      userAnswer: row.userAnswer,
      roundIndex: row.roundIndex,
      roundTotal: row.roundTotal,
      roundGroupId: row.roundGroupId,
      sourceExerciseId: row.sourceExerciseId,
      diagramData: diagramData,
    );
  }
}
