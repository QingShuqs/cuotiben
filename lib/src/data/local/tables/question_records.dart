import 'package:drift/drift.dart';

class QuestionRecords extends Table {
  TextColumn get id => text()();
  TextColumn get subject => text()();
  TextColumn get originalImagePath => text().nullable()();
  TextColumn get originalText => text()();
  TextColumn get correctedText => text()();
  TextColumn get masteryLevel => text()();
  TextColumn get contentStatus => text()();
  IntColumn get reviewCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextReviewAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get aiAnalysisJson => text().nullable()();
  TextColumn get tags => text().withDefault(const Constant(''))();
  TextColumn get aiTags => text().withDefault(const Constant(''))();
  TextColumn get aiKnowledgePoints => text().withDefault(const Constant(''))();
  TextColumn get customTags => text().withDefault(const Constant(''))();
  /// 人工填写的题目出处 / 备注（如 A1.1）
  TextColumn get sourceNote => text().withDefault(const Constant(''))();
  TextColumn get parentQuestionId => text().nullable()();
  TextColumn get rootQuestionId => text().nullable()();
  IntColumn get splitOrder => integer().nullable()();
  /// 所属文件夹，空表示未分类
  TextColumn get folderId => text().nullable()();
  /// 是否标星收藏
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}