import 'package:drift/drift.dart';

/// 错题文件夹（树状结构，挂在科目下面）。
///
/// - `parent_id` 为空表示顶层文件夹（直接属于 [subjectName] 对应的科目）；
/// - 子文件夹的 `subject_name` 与父级一致，冗余存储方便查询；
/// - 一道题最多属于一个文件夹，通过 question_records.folder_id 关联；
/// - folder_id 为空表示「未分类」（但题目自身仍有科目）。
class Folders extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get parentId => text().nullable()();
  TextColumn get subjectName => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}
