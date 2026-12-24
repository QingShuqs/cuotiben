import 'package:drift/drift.dart';

/// 复习记录（当前版本）。
///
/// 旧表 [ReviewLogs] 是早期结构（自增 int id + wasCorrect 布尔），
/// 与领域模型对不上，已不再使用；保留旧表只是为了不做破坏性迁移。
/// 这里按领域模型重建：字符串 id、三态结果（熟悉/模糊/忘记）。
class ReviewLogEntries extends Table {
  TextColumn get id => text()();
  TextColumn get questionId => text()();
  DateTimeColumn get reviewedAt => dateTime()();
  TextColumn get result => text()();

  @override
  Set<Column> get primaryKey => {id};
}
