import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/widgets/crop_overlay.dart';
import 'package:smart_wrong_notebook/src/shared/navigation/app_back.dart';

/// 裁剪页：录新题（question）、拍答案（answer）、换题图（reattach）共用。
/// 使用内置裁剪器（深色画布 + 四角手柄 + 比例预设），与 App 其余界面同一套视觉，
/// 裁完直接进入图片处理页。
class ImageCropScreen extends ConsumerStatefulWidget {
  const ImageCropScreen({
    super.key,
    this.purpose = 'question',
    this.questionId,
    this.sourcePath,
  });

  final String purpose;
  final String? questionId;
  final String? sourcePath;

  @override
  ConsumerState<ImageCropScreen> createState() => _ImageCropScreenState();
}

enum _AspectKind { free, original, square, fourThree, sixteenNine }

extension _AspectKindLabel on _AspectKind {
  String get label => switch (this) {
        _AspectKind.free => '自由',
        _AspectKind.original => '原图',
        _AspectKind.square => '1:1',
        _AspectKind.fourThree => '4:3',
        _AspectKind.sixteenNine => '16:9',
      };
}

enum _DragHandle { tl, tr, bl, br, move }

class _CropJob {
  const _CropJob(
    this.path,
    this.quarterTurns,
    this.left,
    this.top,
    this.right,
    this.bottom,
  );

  final String path;
  final int quarterTurns;
  final double left;
  final double top;
  final double right;
  final double bottom;
}

/// 在后台 isolate 里完成解码 → EXIF 方向修正 → 旋转 → 裁剪 → 高质量 JPG 编码。
Uint8List _cropImageBytes(_CropJob job) {
  final Uint8List raw = File(job.path).readAsBytesSync();
  final img.Image? decoded = img.decodeImage(raw);
  if (decoded == null) throw StateError('无法解析图片文件');
  img.Image image = img.bakeOrientation(decoded);
  final int turns = job.quarterTurns % 4;
  if (turns != 0) {
    image = img.copyRotate(image, angle: 90.0 * turns);
  }
  final int iw = image.width;
  final int ih = image.height;
  final int x = (job.left * iw).round().clamp(0, iw - 1);
  final int y = (job.top * ih).round().clamp(0, ih - 1);
  final int w = ((job.right - job.left) * iw).round().clamp(1, iw - x);
  final int h = ((job.bottom - job.top) * ih).round().clamp(1, ih - y);
  final img.Image cropped =
      img.copyCrop(image, x: x, y: y, width: w, height: h);
  return Uint8List.fromList(img.encodeJpg(cropped, quality: 90));
}

class _ImageCropScreenState extends ConsumerState<ImageCropScreen> {
  static const Rect _defaultCrop = Rect.fromLTRB(0.03, 0.03, 0.97, 0.97);
  static const double _minSide = 0.06;
  Rect _crop = _defaultCrop;
  _AspectKind _aspectKind = _AspectKind.free;
  double? _aspect;
  int _turns = 0;
  Size? _naturalSize;
  bool _applying = false;
  String? _sourcePath;

  Rect _imageRect = Rect.zero;

  _DragHandle? _drag;
  Offset? _dragStart;
  Rect? _dragStartRect;

  ImageStream? _stream;
  ImageStreamListener? _listener;

  String get _title => widget.purpose == 'answer' ? '框选答案' : '框选题目';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadSource());
  }

  @override
  void dispose() {
    final ImageStream? stream = _stream;
    final ImageStreamListener? listener = _listener;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
    super.dispose();
  }

  void _loadSource() {
    // 录题流程始终从本次拍摄的原图开始裁剪（从处理页返回重裁也不会越裁越小）
    final String? src = widget.purpose == 'question'
        ? (ref.read(captureSourcePathProvider) ??
            ref.read(currentQuestionProvider)?.imagePath)
        : widget.sourcePath;
    if (src == null || src.isEmpty || !File(src).existsSync()) {
      _leaveSilently();
      return;
    }
    _sourcePath = src;
    final ImageStream stream =
        FileImage(File(src)).resolve(const ImageConfiguration());
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        stream.removeListener(listener);
        _stream = null;
        _listener = null;
        if (!mounted) return;
        setState(() => _naturalSize = Size(
              info.image.width.toDouble(),
              info.image.height.toDouble(),
            ));
      },
      onError: (Object error, StackTrace? stack) {
        stream.removeListener(listener);
        _stream = null;
        _listener = null;
        if (!mounted) return;
        _handleFailure('图片读取失败：$error');
      },
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _leaveSilently() {
    if (!mounted) return;
    // 返回上一页（主页/详情等）；没有上一页时才回主页，而不是退到应用外
    appGoBack(context);
  }

  void _handleFailure(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
    if (!mounted) return;
    _leaveSilently();
  }

  void _cancel() {
    HapticFeedback.selectionClick();
    _leaveSilently();
  }

  /// 应用当前 EXIF 方向并旋转 [_turns] 个 90° 后的显示尺寸（逻辑尺寸，仅用于比例）。
  Size _rotatedSize() {
    final Size? s = _naturalSize;
    if (s == null) return Size.zero;
    return _turns.isOdd ? Size(s.height, s.width) : s;
  }

  Rect _fitImageRect(Size viewport) {
    final Size image = _rotatedSize();
    if (image.isEmpty) return Rect.zero;
    final double boxW = (viewport.width - 40).clamp(1.0, double.infinity);
    final double boxH = (viewport.height - 28).clamp(1.0, double.infinity);
    final double ratio = image.width / image.height;
    double w = boxW;
    double h = w / ratio;
    if (h > boxH) {
      h = boxH;
      w = h * ratio;
    }
    return Rect.fromCenter(
      center: Offset(viewport.width / 2, viewport.height / 2),
      width: w,
      height: h,
    );
  }

  Rect _cropPx() {
    final Rect r = _imageRect;
    return Rect.fromLTRB(
      r.left + _crop.left * r.width,
      r.top + _crop.top * r.height,
      r.left + _crop.right * r.width,
      r.top + _crop.bottom * r.height,
    );
  }

  Rect _normFromPx(Rect px) {
    final Rect r = _imageRect;
    double nx(double x) => ((x - r.left) / r.width).clamp(0.0, 1.0);
    double ny(double y) => ((y - r.top) / r.height).clamp(0.0, 1.0);
    return Rect.fromLTRB(nx(px.left), ny(px.top), nx(px.right), ny(px.bottom));
  }

  double _orient(double base) {
    final Size image = _rotatedSize();
    return image.height > image.width ? 1 / base : base;
  }

  double? _ratioForKind(_AspectKind kind) {
    final Size image = _rotatedSize();
    if (image.isEmpty) return null;
    final double imgRatio = image.width / image.height;
    return switch (kind) {
      _AspectKind.free => null,
      _AspectKind.original => imgRatio,
      _AspectKind.square => 1.0,
      _AspectKind.fourThree => _orient(4 / 3),
      _AspectKind.sixteenNine => _orient(16 / 9),
    };
  }

  /// 按给定宽高比在图片内居中放一张最大选区（归一化坐标）。
  Rect _fittedNormCrop(double? aspect) {
    final Size image = _rotatedSize();
    if (aspect == null || image.isEmpty) return _defaultCrop;
    final double imgRatio = image.width / image.height;
    double w;
    double h;
    if (aspect >= imgRatio) {
      w = 1.0;
      h = imgRatio / aspect;
    } else {
      h = 1.0;
      w = aspect / imgRatio;
    }
    final double l = (1 - w) / 2;
    final double t = (1 - h) / 2;
    return Rect.fromLTRB(l, t, l + w, t + h);
  }

  void _chooseAspect(_AspectKind kind) {
    if (_applying) return;
    HapticFeedback.selectionClick();
    setState(() {
      _aspectKind = kind;
      _aspect = _ratioForKind(kind);
      if (kind != _AspectKind.free) {
        _crop = _fittedNormCrop(_aspect);
      }
    });
  }

  void _rotate() {
    if (_applying) return;
    HapticFeedback.selectionClick();
    setState(() {
      _turns = (_turns + 1) % 4;
      _aspect = _ratioForKind(_aspectKind);
      _crop = _aspectKind == _AspectKind.free
          ? _defaultCrop
          : _fittedNormCrop(_aspect);
    });
  }

  void _reset() {
    if (_applying) return;
    HapticFeedback.selectionClick();
    setState(() {
      _turns = 0;
      _aspectKind = _AspectKind.free;
      _aspect = null;
      _crop = _defaultCrop;
    });
  }

  _DragHandle? _hitTest(Offset pos) {
    final Rect r = _cropPx();
    const double touch = 34;
    final List<(_DragHandle, Offset)> corners = <(_DragHandle, Offset)>[
      (_DragHandle.tl, r.topLeft),
      (_DragHandle.tr, r.topRight),
      (_DragHandle.bl, r.bottomLeft),
      (_DragHandle.br, r.bottomRight),
    ];
    _DragHandle? best;
    double bestDist = touch;
    for (final (_DragHandle handle, Offset point) in corners) {
      final double d = (pos - point).distance;
      if (d <= bestDist) {
        best = handle;
        bestDist = d;
      }
    }
    if (best != null) return best;
    if (r.contains(pos)) return _DragHandle.move;
    return null;
  }

  void _onPanStart(DragStartDetails details) {
    final _DragHandle? handle = _hitTest(details.localPosition);
    if (handle == null) return;
    _drag = handle;
    _dragStart = details.localPosition;
    _dragStartRect = _cropPx();
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final _DragHandle? handle = _drag;
    final Offset? start = _dragStart;
    final Rect? startRect = _dragStartRect;
    if (handle == null || start == null || startRect == null) return;
    final Offset delta = details.localPosition - start;
    final Rect img = _imageRect;
    final double minW = (img.width * _minSide).clamp(24.0, double.infinity);
    final double minH = (img.height * _minSide).clamp(24.0, double.infinity);

    Rect next;
    if (handle == _DragHandle.move) {
      final double left =
          (startRect.left + delta.dx).clamp(img.left, img.right - startRect.width);
      final double top =
          (startRect.top + delta.dy).clamp(img.top, img.bottom - startRect.height);
      next = Rect.fromLTWH(left, top, startRect.width, startRect.height);
    } else {
      final bool moveLeft =
          handle == _DragHandle.tl || handle == _DragHandle.bl;
      final bool moveTop = handle == _DragHandle.tl || handle == _DragHandle.tr;
      double left = startRect.left;
      double top = startRect.top;
      double right = startRect.right;
      double bottom = startRect.bottom;
      if (moveLeft) {
        left = (startRect.left + delta.dx).clamp(img.left, startRect.right - minW);
      } else {
        right =
            (startRect.right + delta.dx).clamp(startRect.left + minW, img.right);
      }
      if (moveTop) {
        top = (startRect.top + delta.dy).clamp(img.top, startRect.bottom - minH);
      } else {
        bottom =
            (startRect.bottom + delta.dy).clamp(startRect.top + minH, img.bottom);
      }
      next = Rect.fromLTRB(left, top, right, bottom);

      final double? aspect = _aspect;
      if (aspect != null) {
        final Offset anchor = switch (handle) {
          _DragHandle.tl => startRect.bottomRight,
          _DragHandle.tr => startRect.bottomLeft,
          _DragHandle.bl => startRect.topRight,
          _DragHandle.br => startRect.topLeft,
          _DragHandle.move => startRect.center,
        };
        final double sx = (handle == _DragHandle.tr || handle == _DragHandle.br)
            ? 1
            : -1;
        final double sy = (handle == _DragHandle.bl || handle == _DragHandle.br)
            ? 1
            : -1;
        final double maxW = sx > 0 ? img.right - anchor.dx : anchor.dx - img.left;
        final double maxH = sy > 0 ? img.bottom - anchor.dy : anchor.dy - img.top;
        double w = next.width;
        double h = w / aspect;
        if (next.height > h) {
          h = next.height;
          w = h * aspect;
        }
        w = w.clamp(minW, maxW);
        h = w / aspect;
        if (h > maxH) {
          h = maxH;
          w = h * aspect;
        }
        if (h < minH && minH <= maxH) {
          h = minH;
          w = h * aspect;
        }
        next = Rect.fromPoints(
          anchor,
          anchor + Offset(sx * w, sy * h),
        );
      }
    }
    setState(() => _crop = _normFromPx(next));
  }

  void _onPanEnd() {
    _drag = null;
    _dragStart = null;
    _dragStartRect = null;
  }

  Future<void> _apply() async {
    if (_applying) return;
    final String? src = _sourcePath;
    if (src == null) return;
    HapticFeedback.lightImpact();
    setState(() => _applying = true);
    try {
      final Uint8List bytes = await compute(
        _cropImageBytes,
        _CropJob(src, _turns, _crop.left, _crop.top, _crop.right, _crop.bottom),
      );
      final String savedPath = await ref
          .read(imageStorageServiceProvider)
          .saveProcessedImage(bytes);
      if (!mounted) return;

      if (widget.purpose == 'question') {
        final current = ref.read(currentQuestionProvider);
        if (current != null) {
          final newRecord = QuestionRecord.draft(
            id: current.id,
            imagePath: savedPath,
            subject: current.subject,
            recognizedText: '',
          ).copyWith(contentStatus: ContentStatus.processing);
          ref.read(currentQuestionProvider.notifier).state = newRecord;
        }
        // push 保留裁剪页：处理页返回时回到这里重新框选
        context.push('/capture/enhance');
        return;
      }

      // answer / reattach：携带参数继续到处理页，保留裁剪页在栈里
      final String encodedSrc = Uri.encodeComponent(savedPath);
      if (widget.purpose == 'answer') {
        context.push(
            '/capture/enhance?for=answer&questionId=${Uri.encodeComponent(widget.questionId ?? '')}&src=$encodedSrc');
      } else {
        context.push(
            '/capture/enhance?for=reattach&questionId=${Uri.encodeComponent(widget.questionId ?? '')}&src=$encodedSrc');
      }
    } catch (e) {
      if (!mounted) return;
      _handleFailure('裁剪失败: $e');
    } finally {
      // 处理页返回时裁剪页要恢复可操作（否则停在“正在裁剪...”遮罩）
      if (mounted) setState(() => _applying = false);
    }
  }

  Widget _buildLoading(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(height: 14),
          Text(
            '正在加载图片...',
            style: TextStyle(fontSize: 13, color: context.secondaryText),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Size? natural = _naturalSize;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(CupertinoIcons.xmark, size: 22),
          tooltip: '取消',
          onPressed: _applying ? null : _cancel,
        ),
        title: Text(
          _title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: context.primaryText,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: natural == null
            ? _buildLoading(context)
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                          child: Container(
                            decoration: BoxDecoration(
                              color: context.colors.surface,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: context.hairline),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: LayoutBuilder(
                              builder:
                                  (BuildContext context, BoxConstraints c) {
                                final Size viewport =
                                    Size(c.maxWidth, c.maxHeight);
                                _imageRect = _fitImageRect(viewport);
                                final Rect cropPx = _cropPx();
                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onPanStart: _applying ? null : _onPanStart,
                                  onPanUpdate: _applying ? null : _onPanUpdate,
                                  onPanEnd: (_) => _onPanEnd(),
                                  onPanCancel: _onPanEnd,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: <Widget>[
                                      Positioned.fromRect(
                                        rect: _imageRect,
                                        child: RotatedBox(
                                          quarterTurns: _turns,
                                          child: SizedBox.expand(
                                            child: Image.file(
                                              File(_sourcePath!),
                                              fit: BoxFit.fill,
                                              gaplessPlayback: true,
                                              errorBuilder: (_, __, ___) =>
                                                  ColoredBox(
                                                color: context.softFill,
                                                child: Center(
                                                  child: Icon(
                                                    CupertinoIcons
                                                        .exclamationmark_triangle,
                                                    color: context
                                                        .secondaryText,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Positioned.fill(
                                        child: IgnorePointer(
                                          child: CropSelectionOverlay(
                                            imageRect: _imageRect,
                                            cropRect: cropPx,
                                          ),
                                        ),
                                      ),
                                      if (_applying)
                                        Positioned.fill(
                                          child: ColoredBox(
                                            color: context.colors.surface
                                                .withValues(alpha: 0.62),
                                            child: const Center(
                                              child: SizedBox(
                                                width: 28,
                                                height: 28,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.5,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      _buildPanel(context),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildPanel(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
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
                // 比例预设（iOS 分段样式：浅底轨道 + 选中白块）
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: context.softFill,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: context.hairline),
                  ),
                  child: Row(
                    children: <Widget>[
                      for (final _AspectKind kind in _AspectKind.values)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: _AspectChip(
                              label: kind.label,
                              selected: _aspectKind == kind,
                              onTap: () => _chooseAspect(kind),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // 工具行：旋转 / 重置 + 操作提示
                Row(
                  children: <Widget>[
                    _PanelTool(
                      icon: CupertinoIcons.crop_rotate,
                      label: '旋转',
                      onTap: _applying ? null : _rotate,
                    ),
                    const SizedBox(width: 8),
                    _PanelTool(
                      icon: CupertinoIcons.arrow_counterclockwise,
                      label: '重置',
                      onTap: _applying ? null : _reset,
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(CupertinoIcons.hand_draw,
                              size: 12,
                              color: context.secondaryText
                                  .withValues(alpha: 0.7)),
                          const SizedBox(width: 5),
                          Text(
                            '拖四角裁剪 · 拖选区移动',
                            style: TextStyle(
                              fontSize: 11,
                              color: context.secondaryText
                                  .withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // 主按钮
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _applying ? null : _apply,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      textStyle: const TextStyle(
                          fontSize: 15.5, fontWeight: FontWeight.w700),
                    ),
                    icon: _applying
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(CupertinoIcons.checkmark_alt, size: 20),
                    label: Text(_applying ? '正在裁剪...' : '完成裁剪'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AspectChip extends StatelessWidget {
  const _AspectChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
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
          // 选中态瞬时切换：底色取自 context.colors.surface（跟主题走），
          // 做补间的话换肤时目标色每帧都在变，补间被反复重启还会重算
          // 模糊阴影，不如一帧到位干净。
          decoration: BoxDecoration(
            color: selected ? context.colors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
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
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? context.colors.primary : context.secondaryText,
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelTool extends StatelessWidget {
  const _PanelTool({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onTap != null;
    final Color fg = enabled
        ? context.primaryText
        : context.secondaryText.withValues(alpha: 0.4);
    return Material(
      color: context.softFill,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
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
