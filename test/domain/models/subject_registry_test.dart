import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await SubjectRegistry.initialize();
  });

  test('默认状态：内置科目可解析，unknown 不在可选列表', () {
    expect(SubjectRegistry.parse('math'), Subject.math);
    expect(SubjectRegistry.parse('数学'), Subject.math); // 按中文标签也能解析
    expect(Subject.parse(null), Subject.unknown);
    expect(SubjectRegistry.selectables.contains(Subject.unknown), isFalse);
    expect(SubjectRegistry.selectables.length,
        Subject.builtins.length - 2); // 排除 unknown 与 custom 占位
  });

  test('重命名内置科目后按新名解析，旧 name 仍可寻址', () async {
    await SubjectRegistry.rename('math', '数学竞赛');
    expect(SubjectRegistry.parse('math').label, '数学竞赛');
    expect(SubjectRegistry.parse('数学竞赛'), Subject.parse('math'));
    // 恢复默认
    await SubjectRegistry.rename('math', '');
    expect(SubjectRegistry.parse('math').label, '数学');
  });

  test('隐藏与恢复科目', () async {
    await SubjectRegistry.setHidden('chemistry', true);
    expect(SubjectRegistry.selectables.contains(Subject.chemistry), isFalse);
    expect(SubjectRegistry.hiddenNames, contains('chemistry'));
    await SubjectRegistry.setHidden('chemistry', false);
    expect(SubjectRegistry.selectables.contains(Subject.chemistry), isTrue);
  });

  test('新增自定义科目：可解析、可持久化、重名拒绝', () async {
    final created = await SubjectRegistry.addCustom('生物竞赛',
        colorIndex: 2, iconIndex: 1);
    expect(created, isNotNull);
    expect(created!.name.startsWith('custom_'), isTrue);
    expect(SubjectRegistry.parse('生物竞赛'), created);
    expect(SubjectRegistry.selectables.contains(created), isTrue);

    // 重名（含内置）拒绝
    expect(await SubjectRegistry.addCustom('生物竞赛'), isNull);
    expect(await SubjectRegistry.addCustom('数学'), isNull);

    // 模拟重启后仍能恢复
    await SubjectRegistry.initialize();
    expect(SubjectRegistry.parse('生物竞赛'), created);
  });

  test('删除自定义科目后回落为 unknown', () async {
    final created = await SubjectRegistry.addCustom('音乐');
    expect(created, isNotNull);
    await SubjectRegistry.removeCustom(created!.name);
    expect(SubjectRegistry.parse('音乐'), Subject.unknown);
    expect(SubjectRegistry.selectables.contains(created), isFalse);
  });

  test('判等按 name：不同实例同 name 相等（数据库往返兼容）', () async {
    final created = await SubjectRegistry.addCustom('美术');
    await SubjectRegistry.initialize();
    final reloaded = SubjectRegistry.parse(created!.name);
    expect(reloaded, created);
    expect(reloaded.hashCode, created.hashCode);
  });

  test('持久化数据损坏时回落到默认内置列表', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'subject_registry_v1': '{broken json',
    });
    await SubjectRegistry.initialize();
    expect(SubjectRegistry.parse('math'), Subject.math);
    expect(SubjectRegistry.selectables.length, Subject.builtins.length - 2);
  });
}
