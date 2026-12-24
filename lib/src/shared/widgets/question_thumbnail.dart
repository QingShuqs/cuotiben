import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 题面缩略图：**完整展示整道题**，不裁切也不放大填充。
///
/// 固定高度、按图片真实宽高比算宽度——横版题图更宽、竖版题图更瘦，
/// 都能一眼看出是哪道题，而不是只看到题目中间一截。
class QuestionThumbnail extends StatefulWidget {
  const QuestionThumbnail({
    super.key,
    required this.imagePath,
    this.height = 96,
    this.minWidth = 60,
    this.maxWidth = 150,
    this.borderRadius = 12,
    this.background,
    this.fallback,
  });

  final String imagePath;
  final double height;
  final double minWidth;
  final double maxWidth;
  final double borderRadius;
  final Color? background;

  /// 加载失败时的占位（通常是科目图标）。
  final Widget? fallback;

  /// 已解析过的宽高比缓存，避免列表滚动时反复解码图片头。
  static final Map<String, double> _ratioCache = <String, double>{};

  @override
  State<QuestionThumbnail> createState() => _QuestionThumbnailState();
}

class _QuestionThumbnailState extends State<QuestionThumbnail> {
  double? _ratio;

  @override
  void initState() {
    super.initState();
    _ratio = QuestionThumbnail._ratioCache[widget.imagePath];
    if (_ratio == null) _resolveRatio();
  }

  @override
  void didUpdateWidget(QuestionThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imagePath != widget.imagePath) {
      _ratio = QuestionThumbnail._ratioCache[widget.imagePath];
      if (_ratio == null) _resolveRatio();
    }
  }

  Future<void> _resolveRatio() async {
    final double? ratio = await _readRatio(widget.imagePath);
    if (ratio == null || !mounted) return;
    QuestionThumbnail._ratioCache[widget.imagePath] = ratio;
    setState(() => _ratio = ratio);
  }

  /// 只读图片头拿宽高比，不整图解码，代价很低。
  static Future<double?> _readRatio(String path) async {
    try {
      final File file = File(path);
      if (!file.existsSync()) return null;
      final ui.ImmutableBuffer buffer =
          await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
      final ui.ImageDescriptor descriptor =
          await ui.ImageDescriptor.encoded(buffer);
      final int width = descriptor.width;
      final int height = descriptor.height;
      descriptor.dispose();
      buffer.dispose();
      if (width <= 0 || height <= 0) return null;
      return width / height;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final double ratio = _ratio ?? 0.75;
    final double width = (widget.height * ratio)
        .clamp(widget.minWidth, widget.maxWidth)
        .toDouble();

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: Container(
        width: width,
        height: widget.height,
        color: widget.background,
        child: Image.file(
          File(widget.imagePath),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          // 按显示尺寸解码，列表里几十张图也不吃内存
          cacheWidth: (width * 3).round(),
          errorBuilder: (_, __, ___) =>
              widget.fallback ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}