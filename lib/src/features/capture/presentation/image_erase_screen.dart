import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';

/// 手动擦除：在已处理的图片上用「白色画笔」涂掉残留的黑色手写笔迹。
/// 保存时按图片原始分辨率重新渲染，返回新文件路径（pop 结果）。
class ImageEraseScreen extends ConsumerStatefulWidget {
  const ImageEraseScreen({super.key, required this.imagePath});

  final String imagePath;

  @override
  ConsumerState<ImageEraseScreen> createState() => _ImageEraseScreenState();
}

class _ImageEraseScreenState extends ConsumerState<ImageEraseScreen> {
  /// 一笔 = 一个坐标点序列（图片像素坐标系，原点左上）
  final List<List<Offset>> _strokes = <List<Offset>>[];
  List<Offset>? _currentStroke;
  double _brushSize = 24; // 画笔直径（图片像素）
  bool _saving = false;
  ui.Image? _uiImage;
  int _imgWidth = 0;
  int _imgHeight = 0;

  /// 缩放/平移控制器（双指缩放 + 移动模式）
  final TransformationController _transformController =
      TransformationController();

  /// true = 画笔模式（单指涂抹）；false = 移动模式（拖动/缩放查看）
  bool _drawMode = true;

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  Future<void> _loadImage() async {
    final bytes = await File(widget.imagePath).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return;
    _imgWidth = decoded.width;
    _imgHeight = decoded.height;
    final uiCodec = await ui.instantiateImageCodec(bytes);
    final frame = await uiCodec.getNextFrame();
    if (!mounted) return;
    setState(() => _uiImage = frame.image);
  }

  Offset _toImageCoords(Offset local, Size displaySize) {
    final scaleX = _imgWidth / displaySize.width;
    final scaleY = _imgHeight / displaySize.height;
    return Offset(local.dx * scaleX, local.dy * scaleY);
  }

  Future<void> _save() async {
    final uiImage = _uiImage;
    if (uiImage == null || _saving) return;
    setState(() => _saving = true);
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImage(uiImage, Offset.zero, Paint());
      final erasePaint = Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = _brushSize;
      final dotPaint = Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.fill;
      for (final stroke in _strokes) {
        if (stroke.length == 1) {
          canvas.drawCircle(stroke.first, _brushSize / 2, dotPaint);
          continue;
        }
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (var i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx, stroke[i].dy);
        }
        canvas.drawPath(path, erasePaint);
      }
      final picture = recorder.endRecording();
      final rendered =
          await picture.toImage(_imgWidth, _imgHeight);
      final byteData =
          await rendered.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      rendered.dispose();
      if (byteData == null) throw StateError('渲染失败');

      final path = await ref
          .read(imageStorageServiceProvider)
          .saveProcessedImage(byteData.buffer.asUint8List());
      if (!mounted) return;
      Navigator.of(context).pop(path);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color actionColor = context.primaryText;
    final Color disabledColor = context.secondaryText.withValues(alpha: 0.35);
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          '手动擦除',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: context.primaryText,
          ),
        ),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.xmark, size: 22),
          tooltip: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: <Widget>[
          IconButton(
            icon: Icon(CupertinoIcons.arrow_counterclockwise,
                size: 21,
                color: _strokes.isEmpty ? disabledColor : actionColor),
            tooltip: '撤销',
            onPressed: _strokes.isEmpty
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    setState(() => _strokes.removeLast());
                  },
          ),
          IconButton(
            icon: Icon(CupertinoIcons.trash,
                size: 20,
                color: _strokes.isEmpty ? disabledColor : actionColor),
            tooltip: '清空',
            onPressed: _strokes.isEmpty
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    setState(() => _strokes.clear());
                  },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Column(
              children: <Widget>[
                // 画布
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: context.softFill,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: context.hairline),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _uiImage == null
                          ? const Center(
                              child: SizedBox(
                                width: 26,
                                height: 26,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              ),
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final displaySize = _fitSize(
                                  Size(_imgWidth.toDouble(),
                                      _imgHeight.toDouble()),
                                  Size(constraints.maxWidth,
                                      constraints.maxHeight),
                                );
                                return Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    InteractiveViewer(
                                      transformationController:
                                          _transformController,
                                      minScale: 1,
                                      maxScale: 8,
                                      // 画笔模式下禁用单指平移（让单指用于涂抹），
                                      // 双指缩放始终有效；移动模式下可自由拖动
                                      panEnabled: !_drawMode,
                                      scaleEnabled: true,
                                      child: Center(
                                        child: SizedBox(
                                          width: displaySize.width,
                                          height: displaySize.height,
                                          child: GestureDetector(
                                            onPanStart: _drawMode
                                                ? (d) {
                                                    setState(() {
                                                      _currentStroke =
                                                          <Offset>[
                                                        _toImageCoords(
                                                            d.localPosition,
                                                            displaySize)
                                                      ];
                                                      _strokes
                                                          .add(_currentStroke!);
                                                    });
                                                  }
                                                : null,
                                            onPanUpdate: _drawMode
                                                ? (d) {
                                                    if (_currentStroke ==
                                                        null) {
                                                      return;
                                                    }
                                                    setState(() {
                                                      _currentStroke!.add(
                                                          _toImageCoords(
                                                              d.localPosition,
                                                              displaySize));
                                                    });
                                                  }
                                                : null,
                                            onPanEnd: _drawMode
                                                ? (_) => setState(() =>
                                                    _currentStroke = null)
                                                : null,
                                            child: CustomPaint(
                                              painter: _ErasePainter(
                                                image: _uiImage!,
                                                strokes: _strokes,
                                                brushSize: _brushSize,
                                                displayWidth:
                                                    displaySize.width,
                                                imageWidth:
                                                    _imgWidth.toDouble(),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 10,
                                      left: 0,
                                      right: 0,
                                      child: IgnorePointer(
                                        child: Center(
                                          child: Container(
                                            padding: const EdgeInsets
                                                .symmetric(
                                                horizontal: 10, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: Colors.black
                                                  .withValues(alpha: 0.45),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                      AppRadius.pill),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                const Icon(
                                                    CupertinoIcons.hand_draw,
                                                    size: 12,
                                                    color: Colors.white70),
                                                const SizedBox(width: 5),
                                                Text(
                                                  _drawMode
                                                      ? '单指涂抹擦除 · 双指缩放查看'
                                                      : '拖动移动画布 · 双指缩放查看',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: Colors.white70,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                    ),
                  ),
                ),
                // 底部控制面板
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                        decoration: BoxDecoration(
                          color: context.colors.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: context.hairline),
                          boxShadow: context.cardShadow,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: context.softFill,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                          color: context.hairline),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: _EraseModeChip(
                                            icon: CupertinoIcons.paintbrush,
                                            label: '画笔',
                                            selected: _drawMode,
                                            onTap: () => setState(
                                                () => _drawMode = true),
                                          ),
                                        ),
                                        Expanded(
                                          child: _EraseModeChip(
                                            icon: CupertinoIcons.move,
                                            label: '移动',
                                            selected: !_drawMode,
                                            onTap: () => setState(
                                                () => _drawMode = false),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _EraseTool(
                                  icon: CupertinoIcons.arrow_counterclockwise,
                                  label: '重置视图',
                                  onTap: () =>
                                      _transformController.value =
                                          Matrix4.identity(),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: <Widget>[
                                Icon(CupertinoIcons.paintbrush,
                                    size: 14, color: context.secondaryText),
                                const SizedBox(width: 6),
                                Text(
                                  '画笔',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: context.secondaryText,
                                  ),
                                ),
                                Expanded(
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 4,
                                      activeTrackColor: context.colors.primary,
                                      inactiveTrackColor: context.hairline,
                                      thumbColor: context.colors.primary,
                                      overlayColor: context.colors.primary
                                          .withValues(alpha: 0.12),
                                      thumbShape:
                                          const RoundSliderThumbShape(
                                              enabledThumbRadius: 8),
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                              overlayRadius: 16),
                                    ),
                                    child: Slider(
                                      value: _brushSize,
                                      min: 8,
                                      max: 64,
                                      onChanged: (v) =>
                                          setState(() => _brushSize = v),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 34,
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppPalette.tintOf(
                                        AppPalette.brand, context.isDarkMode),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${_brushSize.round()}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: context.isDarkMode
                                          ? const Color(0xFFC7D2FE)
                                          : AppPalette.brandDeep,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _saving ? null : _save,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 50),
                                  backgroundColor: AppPalette.brand,
                                  foregroundColor: Colors.white,
                                  disabledBackgroundColor: AppPalette.brand
                                      .withValues(alpha: 0.45),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  textStyle: const TextStyle(
                                      fontSize: 15, fontWeight: FontWeight.w700),
                                ),
                                icon: _saving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(CupertinoIcons.checkmark_alt,
                                        size: 19),
                                label: Text(_saving ? '保存中...' : '完成擦除'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Size _fitSize(Size content, Size box) {
    final ratio = content.width / content.height;
    var w = box.width;
    var h = w / ratio;
    if (h > box.height) {
      h = box.height;
      w = h * ratio;
    }
    return Size(w, h);
  }
}

class _EraseModeChip extends StatelessWidget {
  const _EraseModeChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final Color fg = selected
        ? context.colors.primary
        : context.secondaryText.withValues(alpha: 0.95);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 34,
          alignment: Alignment.center,
          // 同裁剪页：选中底色跟主题走，不做补间（避免换肤时反复重启 + 重算阴影）
          decoration: BoxDecoration(
            color: selected ? context.colors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: Colors.black
                          .withValues(alpha: isDark ? 0.32 : 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EraseTool extends StatelessWidget {
  const _EraseTool({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color fg = context.primaryText;
    return Material(
      color: context.softFill,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErasePainter extends CustomPainter {
  _ErasePainter({
    required this.image,
    required this.strokes,
    required this.brushSize,
    required this.displayWidth,
    required this.imageWidth,
  });

  final ui.Image image;
  final List<List<Offset>> strokes;
  final double brushSize;
  final double displayWidth;
  final double imageWidth;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint(),
    );
    final scale = displayWidth / imageWidth;
    final erasePaint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = brushSize * scale;
    final dotPaint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill;
    for (final stroke in strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first * scale, brushSize * scale / 2, dotPaint);
        continue;
      }
      final path = Path()
        ..moveTo(stroke.first.dx * scale, stroke.first.dy * scale);
      for (var i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx * scale, stroke[i].dy * scale);
      }
      canvas.drawPath(path, erasePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ErasePainter oldDelegate) => true;
}
