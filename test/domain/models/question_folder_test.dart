import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';

QuestionFolder _f(String id, String name,
    {String? parentId, String subjectName = 'math', int sortOrder = 0}) {
  return QuestionFolder(
    id: id,
    name: name,
    createdAt: DateTime(2026, 10, 17),
    sortOrder: sortOrder,
    parentId: parentId,
    subjectName: subjectName,
  );
}

void main() {
  final folders = <QuestionFolder>[
    _f('math-1', '第一讲'),
    _f('math-1-1', '例题', parentId: 'math-1'),
    _f('math-1-1-1', '压轴题', parentId: 'math-1-1'),
    _f('math-2', '第二讲'),
    _f('cs-1', '计算机网络', subjectName: 'custom_408'),
    _f('cs-2', '数据结构', subjectName: 'custom_408'),
  ];

  test('folderChildren 只返回直接子节点，并按科目区分顶层文件夹', () {
    expect(
      folderChildren(folders, null, subjectName: 'math').map((f) => f.id),
      <String>['math-1', 'math-2'],
    );
    expect(
      folderChildren(folders, null, subjectName: 'custom_408').map((f) => f.id),
      <String>['cs-1', 'cs-2'],
    );
    expect(
      folderChildren(folders, 'math-1').map((f) => f.id),
      <String>['math-1-1'],
    );
  });

  test('folderSubtreeIds 包含自身与所有后代', () {
    expect(folderSubtreeIds(folders, 'math-1'),
        <String>{'math-1', 'math-1-1', 'math-1-1-1'});
    expect(folderSubtreeIds(folders, 'cs-1'), <String>{'cs-1'});
  });

  test('folderPathLabel 返回从顶层到自身的路径', () {
    expect(folderPathLabel(folders, 'math-1-1-1'), '第一讲 / 例题 / 压轴题');
    expect(folderPathLabel(folders, 'cs-2'), '数据结构');
    expect(folderPathLabel(folders, 'missing'), '');
  });

  test('JSON 往返保留 parentId 与 subjectName', () {
    final QuestionFolder original = folders[1];
    final QuestionFolder restored =
        QuestionFolder.fromJson(original.toJson());
    expect(restored.parentId, 'math-1');
    expect(restored.subjectName, 'math');
    expect(restored.name, '例题');
  });
}
