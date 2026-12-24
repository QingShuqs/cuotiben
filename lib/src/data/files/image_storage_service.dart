import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// 题图最长边上限：3200px 足够看清最小字号，再大只是白占空间。
const int kQuestionImageMaxEdge = 3200;

/// JPEG 质量：92 在手机上肉眼看不出差别，体积却只有原图的三成左右。
const int kQuestionImageQuality = 92;

/// 压缩题图字节：超过 [maxEdge] 时长边缩到 maxEdge，再按 [quality] 重新编码。
///
/// 已经是小图或解码失败时原样返回，绝不因为压缩把图丢了。
/// 在 isolate 里跑（[compute]），避免卡住 UI。
Uint8List compressQuestionImage(
  Uint8List bytes, {
  int maxEdge = kQuestionImageMaxEdge,
  int quality = kQuestionImageQuality,
}) {
  try {
    final img.Image? decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;

    final int longest =
        decoded.width > decoded.height ? decoded.width : decoded.height;
    img.Image output = decoded;
    if (longest > maxEdge) {
      output = decoded.width >= decoded.height
          ? img.copyResize(decoded,
              width: maxEdge, interpolation: img.Interpolation.average)
          : img.copyResize(decoded,
              height: maxEdge, interpolation: img.Interpolation.average);
    }
    // 原图本身就是小尺寸 JPEG 且体积不大时，重编码反而可能变大
    if (longest <= maxEdge && bytes.length <= 400 * 1024) return bytes;

    final Uint8List encoded = Uint8List.fromList(
      img.encodeJpg(output, quality: quality),
    );
    return encoded.length < bytes.length ? encoded : bytes;
  } catch (_) {
    return bytes;
  }
}

class ImageStorageService {
  ImageStorageService();

  /// 图片存放目录。
  ///
  /// 保存图片和「同步解包」必须落在同一个目录，否则解包写进去的图片，
  /// 应用按 `imagePath` 是找不到的。所以这里收敛成唯一入口。
  static Future<Directory> resolveImagesDirectory() async {
    try {
      final Directory appDir = await getApplicationDocumentsDirectory().timeout(
        const Duration(seconds: 5),
        onTimeout: () => Directory.current,
      );
      final Directory dir = Directory('${appDir.path}/wrong_question_images');
      await dir.create(recursive: true).timeout(const Duration(seconds: 5));
      return dir;
    } catch (e) {
      // Fallback: save to temp directory
      final Directory dir =
          Directory('${Directory.systemTemp.path}/wrong_question_images');
      await dir.create(recursive: true);
      return dir;
    }
  }

  Future<String> saveImage(File source) async {
    final Directory dir = await resolveImagesDirectory();
    final String id = const Uuid().v4();
    // 保留原文件扩展名
    final String newPath = '${dir.path}/$id${_getExtension(source.path)}';
    await source.copy(newPath);
    return newPath;
  }

  String _getExtension(String path) {
    final lastDot = path.lastIndexOf('.');
    if (lastDot < 0) return '.jpg';
    return path.substring(lastDot);
  }

  /// 直接保存内存中的图片字节（如本地图像处理结果），返回保存路径。
  ///
  /// 默认会先压缩（长边 [kQuestionImageMaxEdge]、JPEG 质量 [kQuestionImageQuality]），
  /// 保证清晰度的同时避免一张图占几 MB。
  Future<String> saveProcessedImage(
    List<int> bytes, {
    String ext = '.jpg',
    bool compress = true,
  }) async {
    final Directory dir = await resolveImagesDirectory();
    final String newPath = '${dir.path}/${const Uuid().v4()}$ext';
    Uint8List payload = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    if (compress && ext.toLowerCase() != '.png') {
      try {
        payload = await compute(compressQuestionImage, payload);
      } catch (_) {
        // 压缩失败就用原图，宁可大一点也不能丢图
      }
    }
    await File(newPath).writeAsBytes(payload, flush: true);
    return newPath;
  }

  /// 原样保存（不压缩）：备份恢复、外部导入这类场景必须保持字节一致。
  Future<String> saveProcessedImageRaw(List<int> bytes,
      {String ext = '.jpg'}) async {
    return saveProcessedImage(bytes, ext: ext, compress: false);
  }

  Future<void> deleteImage(String imagePath) async {
    try {
      final File file = File(imagePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      // Ignore deletion errors
    }
  }
}
