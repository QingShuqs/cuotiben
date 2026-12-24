import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';

/// 文件夹仓储。
abstract class FolderRepository {
  Future<List<QuestionFolder>> listAll();
  Future<void> save(QuestionFolder folder);
  Future<void> delete(String id);
  Future<void> rename(String id, String name);

  /// 移动整个文件夹子树到另一个位置：
  /// [parentId] 为 null 表示移到 [subjectName] 科目下当顶层文件夹。
  Future<void> move(String id, {String? parentId, required String subjectName});
}

class InMemoryFolderRepository implements FolderRepository {
  final List<QuestionFolder> _items = <QuestionFolder>[];

  @override
  Future<List<QuestionFolder>> listAll() async =>
      List<QuestionFolder>.unmodifiable(
        [..._items]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      );

  @override
  Future<void> save(QuestionFolder folder) async {
    _items.removeWhere((f) => f.id == folder.id);
    _items.add(folder);
  }

  @override
  Future<void> delete(String id) async {
    final ids = folderSubtreeIds(_items, id);
    _items.removeWhere((f) => ids.contains(f.id));
  }

  @override
  Future<void> rename(String id, String name) async {
    final index = _items.indexWhere((f) => f.id == id);
    if (index >= 0) {
      _items[index] = _items[index].copyWith(name: name);
    }
  }

  @override
  Future<void> move(String id, {String? parentId, required String subjectName}) async {
    final ids = folderSubtreeIds(_items, id);
    if (parentId != null && ids.contains(parentId)) return;
    for (int i = 0; i < _items.length; i++) {
      if (!ids.contains(_items[i].id)) continue;
      _items[i] = _items[i].copyWith(
        subjectName: subjectName,
        parentId: _items[i].id == id ? parentId : _items[i].parentId,
        clearParentId: _items[i].id == id && parentId == null,
      );
    }
  }
}
