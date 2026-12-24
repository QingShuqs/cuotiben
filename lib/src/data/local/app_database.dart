import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'dart:io';

import 'package:smart_wrong_notebook/src/data/local/tables/question_records.dart';
import 'package:smart_wrong_notebook/src/data/local/tables/generated_exercises.dart';
import 'package:smart_wrong_notebook/src/data/local/tables/review_logs.dart';
import 'package:smart_wrong_notebook/src/data/local/tables/review_log_entries.dart';
import 'package:smart_wrong_notebook/src/data/local/tables/folders.dart';
import 'package:smart_wrong_notebook/src/data/local/tables/settings_entries.dart';
import 'package:smart_wrong_notebook/src/data/local/tables/ai_conversation_messages.dart';
import 'package:smart_wrong_notebook/src/data/local/tables/analysis_jobs.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  QuestionRecords,
  GeneratedExercises,
  ReviewLogs,
  ReviewLogEntries,
  Folders,
  SettingsEntries,
  AiConversationMessages,
  AnalysisJobs,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase._internal(super.e);

  static AppDatabase? _instance;

  factory AppDatabase() {
    _instance ??= AppDatabase._internal(_openConnection());
    return _instance!;
  }

  AppDatabase.memory() : super(NativeDatabase.memory());

/// 测试用：挂到一个已存在的 sqlite 文件上，用来验证真实升级路径
/// （打开旧库 → 触发 onUpgrade → 数据是否完整）。
AppDatabase.forTesting(QueryExecutor executor) : super(executor);

  @override
  int get schemaVersion => 13;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (migrator, from, to) async {
          if (from < 2) {
            await migrator.deleteTable('generated_exercises');
            await migrator.createTable(generatedExercises);
          }
          if (from < 3) {
            await migrator.addColumn(
                questionRecords, questionRecords.parentQuestionId);
            await migrator.addColumn(
                questionRecords, questionRecords.rootQuestionId);
            await migrator.addColumn(
                questionRecords, questionRecords.splitOrder);
          }
          if (from < 4) {
            await migrator.addColumn(
                generatedExercises, generatedExercises.roundIndex);
            await migrator.addColumn(
                generatedExercises, generatedExercises.roundTotal);
            await migrator.addColumn(
                generatedExercises, generatedExercises.roundGroupId);
            await migrator.addColumn(
                generatedExercises, generatedExercises.sourceExerciseId);
          }
          if (from < 5) {
            await migrator.addColumn(
                generatedExercises, generatedExercises.diagramDataJson);
          }
          if (from < 6) {
            await migrator.createTable(aiConversationMessages);
          }
          if (from < 7) {
            await migrator.createTable(analysisJobs);
          }
          if (from >= 7 && from < 8) {
            await migrator.addColumn(analysisJobs, analysisJobs.progressJson);
          }
          if (from < 9) {
            await migrator.createTable(reviewLogEntries);
          }
          if (from < 10) {
            await migrator.createTable(folders);
            await migrator.addColumn(questionRecords, questionRecords.folderId);
            await migrator.addColumn(
                questionRecords, questionRecords.isFavorite);
          }
          // 迁移步骤必须按版本号升序执行：后一步可能依赖前一步新增的列。
          if (from < 11) {
            await migrator.addColumn(folders, folders.parentId);
            await migrator.addColumn(folders, folders.subjectName);
            // 老文件夹按里面第一道题的科目回填所属科目，没题目的归到「未指定科目」
            await customStatement('''
              UPDATE folders SET subject_name = COALESCE(
                (SELECT subject FROM question_records
                 WHERE folder_id = folders.id LIMIT 1), '')
            ''');
          }
          if (from < 12) {
            await migrator.addColumn(
                questionRecords, questionRecords.sourceNote);
          }
          if (from < 13) {
            // 老题目的「题号」是存在 corrected_text 里的，搬进 source_note，
            // 免得升级后详情页的题目出处栏空白、也没法改。
            // 只搬「短且不像完整题干」的记录（20 字以内、无句读符号与空格）。
            await customStatement('''
              UPDATE question_records SET source_note = corrected_text
              WHERE (source_note IS NULL OR TRIM(source_note) = '')
                AND corrected_text IS NOT NULL
                AND LENGTH(TRIM(corrected_text)) BETWEEN 1 AND 20
                AND corrected_text NOT LIKE '%。%'
                AND corrected_text NOT LIKE '%？%'
                AND corrected_text NOT LIKE '%?%'
                AND corrected_text NOT LIKE '% %'
            ''');
          }
        },
      );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    try {
      final dbFolder = await getApplicationDocumentsDirectory()
          .timeout(const Duration(seconds: 10));
      final file = File(p.join(dbFolder.path, 'smart_wrong_notebook.db'));
      return NativeDatabase.createInBackground(file);
    } catch (e) {
      return NativeDatabase.memory();
    }
  });
}
