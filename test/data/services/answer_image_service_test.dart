import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_wrong_notebook/src/data/services/answer_image_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('answer_img_test');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('空存储返回空映射', () async {
    final service = AnswerImageService();
    expect(await service.loadAll(), isEmpty);
  });

  test('保存后能读回（仅保留文件仍存在的条目）', () async {
    final f1 = File('${tempDir.path}/a1.jpg');
    final f2 = File('${tempDir.path}/a2.jpg');
    await f1.writeAsBytes(<int>[1]);
    await f2.writeAsBytes(<int>[2]);
    final service = AnswerImageService();
    await service.saveAll(<String, String>{'q1': f1.path, 'q2': f2.path});
    final loaded = await service.loadAll();
    expect(loaded['q1'], f1.path);
    expect(loaded['q2'], f2.path);
  });

  test('文件已不存在的脏数据会被清理', () async {
    final real = File('${tempDir.path}/real.jpg');
    await real.writeAsBytes(<int>[1, 2, 3]);
    final service = AnswerImageService();
    await service.saveAll(<String, String>{
      'good': real.path,
      'bad': '${tempDir.path}/missing.jpg',
    });
    final loaded = await service.loadAll();
    expect(loaded.containsKey('good'), isTrue);
    expect(loaded.containsKey('bad'), isFalse);
  });

  test('损坏的 JSON 返回空映射而不是抛异常', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'answer_images_v1': '{not valid json',
    });
    final service = AnswerImageService();
    expect(await service.loadAll(), isEmpty);
  });
}
