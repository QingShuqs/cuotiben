import 'package:drift/drift.dart';
import 'package:smart_wrong_notebook/src/data/local/app_database.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/folder_repository.dart';

/// 文件夹仓储的 Drift 实现（表 [Folders]，树状结构：科目 → 文件夹 → 子文件夹）。
class DriftFolderRepository implements FolderRepository {
  DriftFolderRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<QuestionFolder>> listAll() async {
    final rows = await (_db.select(_db.folders)
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
    return rows
        .map((Folder row) => QuestionFolder(
              id: row.id,
              name: row.name,
              createdAt: row.createdAt,
              sortOrder: row.sortOrder,
              parentId: row.parentId,
              subjectName: row.subjectName,
            ))
        .toList();
  }

  @override
  Future<void> save(QuestionFolder folder) async {
    await _db.into(_db.folders).insertOnConflictUpdate(
          FoldersCompanion(
            id: Value<String>(folder.id),
            name: Value<String>(folder.name),
            createdAt: Value<DateTime>(folder.createdAt),
            sortOrder: Value<int>(folder.sortOrder),
            parentId: Value<String?>(folder.parentId),
            subjectName: Value<String>(folder.subjectName),
          ),
        );
  }

  @override
  Future<void> delete(String id) async {
    // 删除整个子树：里面的题回到「未分类」，不跟着删题
    final all = await listAll();
    final ids = folderSubtreeIds(all, id);
    await (_db.update(_db.questionRecords)
          ..where((t) => t.folderId.isIn(ids)))
        .write(const QuestionRecordsCompanion(folderId: Value<String?>(null)));
    await (_db.delete(_db.folders)..where((t) => t.id.isIn(ids))).go();
  }

  @override
  Future<void> rename(String id, String name) async {
    await (_db.update(_db.folders)..where((t) => t.id.equals(id)))
        .write(FoldersCompanion(name: Value<String>(name)));
  }

  @override
  Future<void> move(String id,
      {String? parentId, required String subjectName}) async {
    final all = await listAll();
    final ids = folderSubtreeIds(all, id);
    // 不能移动到自己或自己的子文件夹里
    if (parentId != null && ids.contains(parentId)) return;
    await (_db.update(_db.folders)..where((t) => t.id.isIn(ids)))
        .write(FoldersCompanion(subjectName: Value<String>(subjectName)));
    await (_db.update(_db.folders)..where((t) => t.id.equals(id)))
        .write(FoldersCompanion(parentId: Value<String?>(parentId)));
    // 子树里的题目科目跟着同步，保证按科目筛选能对得上
    await (_db.update(_db.questionRecords)
          ..where((t) => t.folderId.isIn(ids)))
        .write(QuestionRecordsCompanion(subject: Value<String>(subjectName)));
  }
}
