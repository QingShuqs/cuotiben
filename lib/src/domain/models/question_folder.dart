/// 错题文件夹（用户自建的分组，树状结构：科目 → 文件夹 → 子文件夹）。
class QuestionFolder {
  const QuestionFolder({
    required this.id,
    required this.name,
    required this.createdAt,
    this.sortOrder = 0,
    this.parentId,
    this.subjectName = '',
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final int sortOrder;

  /// 父文件夹 id；null 表示直接挂在科目下。
  final String? parentId;

  /// 所属科目 name（如 'math' 或自定义科目的 custom_xxx）。
  final String subjectName;

  QuestionFolder copyWith({
    String? name,
    int? sortOrder,
    String? parentId,
    bool clearParentId = false,
    String? subjectName,
  }) {
    return QuestionFolder(
      id: id,
      name: name ?? this.name,
      createdAt: createdAt,
      sortOrder: sortOrder ?? this.sortOrder,
      parentId: clearParentId ? null : (parentId ?? this.parentId),
      subjectName: subjectName ?? this.subjectName,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'sortOrder': sortOrder,
        'parentId': parentId,
        'subjectName': subjectName,
      };

  factory QuestionFolder.fromJson(Map<String, dynamic> json) {
    return QuestionFolder(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      sortOrder: json['sortOrder'] as int? ?? 0,
      parentId: (json['parentId'] as String?)?.trim().isEmpty ?? true
          ? null
          : json['parentId'] as String,
      subjectName: json['subjectName'] as String? ?? '',
    );
  }
}

int _folderCompare(QuestionFolder a, QuestionFolder b) {
  final bySort = a.sortOrder.compareTo(b.sortOrder);
  return bySort != 0 ? bySort : a.createdAt.compareTo(b.createdAt);
}

/// 某个父节点下的直接子文件夹。
///
/// [parentId] 为 null 时返回该科目下的顶层文件夹；
/// 否则返回该文件夹的直接子文件夹（不区分科目，子文件夹继承父级科目）。
List<QuestionFolder> folderChildren(
  List<QuestionFolder> all,
  String? parentId, {
  String? subjectName,
}) {
  final result = all.where((f) {
    if (f.parentId != parentId) return false;
    if (parentId == null && subjectName != null) {
      return f.subjectName == subjectName;
    }
    return true;
  }).toList()
    ..sort(_folderCompare);
  return result;
}

/// 根节点到自身的路径（不含科目名），如「第一讲 / 例题」。
List<QuestionFolder> folderAncestors(
  List<QuestionFolder> all,
  String folderId,
) {
  final byId = <String, QuestionFolder>{for (final f in all) f.id: f};
  final chain = <QuestionFolder>[];
  final visited = <String>{};
  QuestionFolder? current = byId[folderId];
  while (current != null && visited.add(current.id)) {
    chain.insert(0, current);
    current = current.parentId == null ? null : byId[current.parentId!];
  }
  return chain;
}

/// 自身 + 所有后代文件夹的 id 集合。
Set<String> folderSubtreeIds(List<QuestionFolder> all, String rootId) {
  final ids = <String>{rootId};
  bool changed = true;
  while (changed) {
    changed = false;
    for (final f in all) {
      if (f.parentId != null && ids.contains(f.parentId) && ids.add(f.id)) {
        changed = true;
      }
    }
  }
  return ids;
}

/// 不含科目名的相对路径，如「第一讲 / 例题」。
String folderPathLabel(List<QuestionFolder> all, String folderId) {
  final chain = folderAncestors(all, folderId);
  if (chain.isEmpty) return '';
  return chain.map((f) => f.name).join(' / ');
}
