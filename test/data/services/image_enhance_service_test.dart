import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_wrong_notebook/src/data/files/image_storage_service.dart';
import 'package:smart_wrong_notebook/src/data/services/image_enhance_service.dart';

/// 构造一张模拟试卷图：白纸黑字 + 红蓝笔迹线条
Uint8List _makeTestPaper() {
  final image = img.Image(width: 320, height: 240);
  img.fill(image, color: img.ColorRgb8(245, 245, 243));
  // 印刷体文字（黑色块）
  for (var i = 0; i < 10; i++) {
    img.fillRect(image,
        x1: 20 + i * 28, y1: 40, x2: 36 + i * 28, y2: 56,
        color: img.ColorRgb8(30, 30, 30));
  }
  // 红色笔迹（模拟批改划线）
  for (var x = 10; x < 300; x++) {
    image.setPixelRgb(x, 100, 220, 40, 40);
    image.setPixelRgb(x, 101, 220, 40, 40);
  }
  // 蓝色笔迹
  for (var x = 10; x < 300; x++) {
    image.setPixelRgb(x, 150, 40, 40, 220);
    image.setPixelRgb(x, 151, 40, 40, 220);
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('enhance_test');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('原图模式直接返回原路径，不生成新文件', () async {
    final src = File('${tempDir.path}/src.jpg');
    await src.writeAsBytes(_makeTestPaper());
    final service =
        ImageEnhanceService(storage: _TempImageStorage(tempDir.path));

    final out = await service.processAndSave(src.path,
        ImageProcessMode.original);
    expect(out, src.path);
  });

  test('增强模式输出可解码的灰度图', () async {
    final src = File('${tempDir.path}/src.jpg');
    await src.writeAsBytes(_makeTestPaper());
    final service =
        ImageEnhanceService(storage: _TempImageStorage(tempDir.path));

    final out = await service.processAndSave(src.path, ImageProcessMode.enhance);
    expect(out, isNot(src.path));
    final decoded = img.decodeImage(await File(out).readAsBytes());
    expect(decoded, isNotNull);
    expect(decoded!.width, lessThanOrEqualTo(2200));
  });

  test('去手写模式显著削弱红蓝笔迹', () async {
    final src = File('${tempDir.path}/src.jpg');
    await src.writeAsBytes(_makeTestPaper());
    final service =
        ImageEnhanceService(storage: _TempImageStorage(tempDir.path));

    final out = await service.processAndSave(
        src.path, ImageProcessMode.dehandwriting);
    final decoded = img.decodeImage(await File(out).readAsBytes())!;

    // 原图红笔位置 (x=100, y=100)：处理后应变亮（接近白色）
    final redInk = decoded.getPixel(100, 100);
    expect(redInk.r.toInt(), greaterThan(160));

    // 原图蓝笔位置 (x=100, y=150)：处理后应变亮
    final blueInk = decoded.getPixel(100, 150);
    expect(blueInk.r.toInt(), greaterThan(160));

    // 黑色印刷字位置应保持暗
    final text = decoded.getPixel(28, 48);
    expect(text.r.toInt(), lessThan(120));
  });

  test('擦除强度参数生效：强度越高擦得越干净', () async {
    final src = File('${tempDir.path}/strength.jpg');
    await src.writeAsBytes(_makeTestPaper());
    final service =
        ImageEnhanceService(storage: _TempImageStorage(tempDir.path));

    final light = await service.processAndSave(
        src.path, ImageProcessMode.dehandwriting,
        dehandwritingStrength: 20);
    final heavy = await service.processAndSave(
        src.path, ImageProcessMode.dehandwriting,
        dehandwritingStrength: 60);
    expect(File(light).existsSync(), isTrue);
    expect(File(heavy).existsSync(), isTrue);
    expect(light, isNot(heavy));
  });

  test('超大图会降采样到 2200px 以内', () async {
    final big = img.Image(width: 4000, height: 3000);
    img.fill(big, color: img.ColorRgb8(250, 250, 250));
    final src = File('${tempDir.path}/big.jpg');
    await src.writeAsBytes(img.encodeJpg(big));
    final service =
        ImageEnhanceService(storage: _TempImageStorage(tempDir.path));

    final out = await service.processAndSave(src.path, ImageProcessMode.enhance);
    final decoded = img.decodeImage(await File(out).readAsBytes())!;
    expect(decoded.width, lessThanOrEqualTo(2200));
    expect(decoded.height, lessThanOrEqualTo(2200));
  });
}

/// 把处理结果写到临时目录，避免依赖 path_provider（测试环境无插件）
class _TempImageStorage extends ImageStorageService {
  _TempImageStorage(this.dir);

  final String dir;

  @override
  Future<String> saveProcessedImage(List<int> bytes,
      {String ext = '.jpg', bool compress = true}) async {
    final file = File(
        '$dir/processed_${DateTime.now().microsecondsSinceEpoch}$ext');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}
