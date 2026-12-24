import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'package:smart_wrong_notebook/src/data/files/image_storage_service.dart';

/// 图片处理模式
enum ImageProcessMode {
  /// 原图，不做处理
  original,

  /// 文档增强：灰度 + 亮度拉伸 + 锐化，适合光线暗/对比度低的试卷
  enhance,

  /// 去手写：取 RGB 最大通道消除红/蓝笔迹，再做自适应二值化，
  /// 得到干净的"扫描件"效果
  dehandwriting,
}

extension ImageProcessModeLabel on ImageProcessMode {
  String get label => switch (this) {
        ImageProcessMode.original => '原图',
        ImageProcessMode.enhance => '增强',
        ImageProcessMode.dehandwriting => '去手写',
      };

  String get description => switch (this) {
        ImageProcessMode.original => '保留拍摄原样',
        ImageProcessMode.enhance => '提亮灰度、锐化文字',
        ImageProcessMode.dehandwriting => '消除红蓝笔迹，黑白扫描风',
      };
}

class ImageEnhanceService {
  ImageEnhanceService({ImageStorageService? storage})
      : _storage = storage ?? ImageStorageService();

  final ImageStorageService _storage;

  /// 处理 [inputPath] 并保存为新文件，返回保存后的路径。
  /// [ImageProcessMode.original] 直接返回原路径。
  /// [dehandwritingStrength] 去手写力度（二值化阈值偏移，越大擦得越狠，
  /// 范围建议 20~60，默认 32）。
  Future<String> processAndSave(
    String inputPath,
    ImageProcessMode mode, {
    int dehandwritingStrength = 32,
  }) async {
    if (mode == ImageProcessMode.original) return inputPath;

    final bytes = await File(inputPath).readAsBytes();
    final Uint8List result = await compute(
      _processInIsolate,
      _ProcessRequest(
        bytes: bytes,
        mode: mode,
        strength: dehandwritingStrength,
      ),
    );
    return _storage.saveProcessedImage(result);
  }
}

class _ProcessRequest {
  _ProcessRequest({
    required this.bytes,
    required this.mode,
    this.strength = 32,
  });
  final Uint8List bytes;
  final ImageProcessMode mode;
  final int strength;
}

Uint8List _processInIsolate(_ProcessRequest request) {
  var image = img.decodeImage(request.bytes);
  if (image == null) {
    throw StateError('无法解码图片');
  }
  // 按 EXIF 方向烘焙像素，避免横拍照片在各处显示方向不一致
  image = img.bakeOrientation(image);

  // 超大图先降采样，保证处理速度和后续 AI 上传体积
  const maxSide = 2200;
  if (image.width > maxSide || image.height > maxSide) {
    image = img.copyResize(
      image,
      width: image.width >= image.height ? maxSide : null,
      height: image.height > image.width ? maxSide : null,
      interpolation: img.Interpolation.average,
    );
  }

  switch (request.mode) {
    case ImageProcessMode.original:
      return Uint8List.fromList(img.encodeJpg(image, quality: 90));
    case ImageProcessMode.enhance:
      return _encode(_enhance(image));
    case ImageProcessMode.dehandwriting:
      return _encode(_removeHandwriting(image, request.strength));
  }
}

Uint8List _encode(img.Image image) =>
    Uint8List.fromList(img.encodeJpg(image, quality: 92));

/// 文档增强：灰度 → 亮度拉伸 → 轻度锐化
img.Image _enhance(img.Image src) {
  var out = img.grayscale(src);
  out = img.normalize(out, min: 0, max: 255);
  out = img.convolution(
    out,
    filter: <num>[0, -1, 0, -1, 5, -1, 0, -1, 0],
    div: 1,
    offset: 0,
  );
  return out;
}

/// 去手写：
/// 1) 每个像素取 max(r, g, b) —— 红、蓝色笔迹在该通道上接近纸白，被抹掉；
///    黑色印刷字三个通道都暗，保留。
/// 2) 亮度拉伸。
/// 3) 局部自适应二值化（积分图加速），抗光照不均。
void _removeHandwritingInto(img.Image src, int offset, img.Image out) {
  final width = src.width;
  final height = src.height;

  final gray = Uint8List(width * height);
  var i = 0;
  for (final pixel in src) {
    final r = pixel.r.toInt();
    final g = pixel.g.toInt();
    final b = pixel.b.toInt();
    var m = r > g ? r : g;
    if (b > m) m = b;
    gray[i++] = m;
  }

  // 亮度拉伸到 0-255
  var minV = 255;
  var maxV = 0;
  for (final v in gray) {
    if (v < minV) minV = v;
    if (v > maxV) maxV = v;
  }
  final range = (maxV - minV).clamp(1, 255);
  for (i = 0; i < gray.length; i++) {
    gray[i] = ((gray[i] - minV) * 255) ~/ range;
  }

  // 积分图
  final stride = width + 1;
  final integral = Uint32List(stride * (height + 1));
  for (var y = 0; y < height; y++) {
    var rowSum = 0;
    final srcRow = y * width;
    final dstRow = (y + 1) * stride;
    final prevRow = y * stride;
    for (var x = 0; x < width; x++) {
      rowSum += gray[srcRow + x];
      integral[dstRow + x + 1] = integral[prevRow + x + 1] + rowSum;
    }
  }

  // 自适应二值化：局部均值 - offset 作为阈值
  const window = 21; // 半径
  for (var y = 0; y < height; y++) {
    final y1 = (y - window).clamp(0, height - 1);
    final y2 = (y + window).clamp(0, height - 1);
    final rowA = y1 * stride;
    final rowB = (y2 + 1) * stride;
    final srcRow = y * width;
    for (var x = 0; x < width; x++) {
      final x1 = (x - window).clamp(0, width - 1);
      final x2 = (x + window).clamp(0, width - 1);
      final sum = integral[rowB + x2 + 1] -
          integral[rowA + x2 + 1] -
          integral[rowB + x1] +
          integral[rowA + x1];
      final count = (y2 - y1 + 1) * (x2 - x1 + 1);
      final threshold = sum ~/ count - offset;
      final v = gray[srcRow + x] < threshold ? 0 : 255;
      out.setPixelRgb(x, y, v, v, v);
    }
  }
}

img.Image _removeHandwriting(img.Image src, int offset) {
  final out = img.Image(width: src.width, height: src.height);
  _removeHandwritingInto(src, offset.clamp(0, 120), out);
  return out;
}
