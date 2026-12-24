import 'package:flutter/material.dart';

/// 裁剪选区遮罩：选区外压暗、三分构图网格、白色描边与四角 L 形手柄。
class CropSelectionOverlay extends StatelessWidget {
  const CropSelectionOverlay({
    super.key,
    required this.imageRect,
    required this.cropRect,
  });

  final Rect imageRect;
  final Rect cropRect;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CropOverlayPainter(imageRect, cropRect),
      size: Size.infinite,
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  _CropOverlayPainter(this.imageRect, this.cropRect);

  final Rect imageRect;
  final Rect cropRect;

  @override
  void paint(Canvas canvas, Size size) {
    if (cropRect.isEmpty || imageRect.isEmpty) return;

    // 只在图片范围内压暗选区外（浅色页面里图片外的留白保持干净）
    final Paint dim = Paint()..color = const Color(0x99000000);
    canvas.drawRect(
      Rect.fromLTRB(imageRect.left, imageRect.top, imageRect.right, cropRect.top),
      dim,
    );
    canvas.drawRect(
      Rect.fromLTRB(imageRect.left, cropRect.bottom, imageRect.right, imageRect.bottom),
      dim,
    );
    canvas.drawRect(
      Rect.fromLTRB(imageRect.left, cropRect.top, cropRect.left, cropRect.bottom),
      dim,
    );
    canvas.drawRect(
      Rect.fromLTRB(cropRect.right, cropRect.top, imageRect.right, cropRect.bottom),
      dim,
    );

    // 三分构图网格
    final Paint grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.38)
      ..strokeWidth = 1;
    for (int i = 1; i <= 2; i++) {
      final double x = cropRect.left + cropRect.width * i / 3;
      final double y = cropRect.top + cropRect.height * i / 3;
      canvas.drawLine(Offset(x, cropRect.top), Offset(x, cropRect.bottom), grid);
      canvas.drawLine(Offset(cropRect.left, y), Offset(cropRect.right, y), grid);
    }

    // 细描边：先画一层半透明黑底，保证在浅色试卷上也看得清
    final Paint borderShadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8;
    canvas.drawRect(cropRect, borderShadow);
    final Paint border = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRect(cropRect, border);

    // 四角 L 形手柄
    final double len = (cropRect.shortestSide * 0.16).clamp(12.0, 22.0);
    final double l = cropRect.left, t = cropRect.top, r = cropRect.right, b = cropRect.bottom;
    final Path path = Path()
      // 左上
      ..moveTo(l, t + len)
      ..lineTo(l, t)
      ..lineTo(l + len, t)
      // 右上
      ..moveTo(r - len, t)
      ..lineTo(r, t)
      ..lineTo(r, t + len)
      // 右下
      ..moveTo(r, b - len)
      ..lineTo(r, b)
      ..lineTo(r - len, b)
      // 左下
      ..moveTo(l + len, b)
      ..lineTo(l, b)
      ..lineTo(l, b - len);
    final Paint cornerShadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, cornerShadow);
    final Paint corner = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, corner);
  }

  @override
  bool shouldRepaint(_CropOverlayPainter oldDelegate) =>
      oldDelegate.imageRect != imageRect || oldDelegate.cropRect != cropRect;
}
