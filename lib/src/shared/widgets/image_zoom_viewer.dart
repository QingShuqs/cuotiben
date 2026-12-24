import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// 全屏查看图片，支持双指缩放与拖动。
Future<void> showImageZoomViewer(
  BuildContext context,
  String imagePath, {
  String? title,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ImageZoomViewer(imagePath: imagePath, title: title),
    ),
  );
}

class ImageZoomViewer extends StatelessWidget {
  const ImageZoomViewer({super.key, required this.imagePath, this.title});

  final String imagePath;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final bool exists = imagePath.isNotEmpty && File(imagePath).existsSync();
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          title ?? '查看图片',
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
        actions: <Widget>[
          IconButton(
            icon: const Icon(CupertinoIcons.xmark, color: Colors.white),
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: exists
          ? InteractiveViewer(
              minScale: 1.0,
              maxScale: 6.0,
              boundaryMargin: const EdgeInsets.all(48),
              child: SizedBox.expand(
                child: Center(
                  child: Image.file(
                    File(imagePath),
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Text(
                      '图片加载失败',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              ),
            )
          : const Center(
              child: Text('图片不存在', style: TextStyle(color: Colors.white70)),
            ),
    );
  }
}
