import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/data/services/image_enhance_service.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/image_erase_screen.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/widgets/capture_target_tile.dart';
import 'package:smart_wrong_notebook/src/shared/navigation/app_back.dart';

/// 图片处理选择页：录题（question）与拍照添加答案（answer）共用。
///
/// question 模式：读取 currentQuestionProvider 的裁剪图，确认后进入解析。
/// answer 模式：通过 query 传入 questionId 与 src（图片路径），确认后
/// 将处理结果保存为该错题的答案图并返回上一页。
class ImageEnhanceScreen extends ConsumerStatefulWidget {
  const ImageEnhanceScreen({
    super.key,
    required this.purpose,
    this.questionId,
    this.sourcePath,
  });

  final String purpose; // 'question' | 'answer'
  final String? questionId;
  final String? sourcePath;

  @override
  ConsumerState<ImageEnhanceScreen> createState() =>
      _ImageEnhanceScreenState();
}

class _ImageEnhanceScreenState extends ConsumerState<ImageEnhanceScreen> {
  ImageProcessMode _mode = ImageProcessMode.enhance;
  final Map<ImageProcessMode, String> _processedCache = {};
  bool _processing = false;
  bool _confirming = false;
  String? _error;
  bool? _aiConfigured;

  /// 去手写力度（二值化阈值偏移）：越大擦得越狠
  double _handwritingStrength = 32;

  /// 是否在自动处理结果上做过手动擦除
  bool _manualErased = false;

  String? get _sourcePath {
    if (widget.purpose == 'answer' || widget.purpose == 'reattach') {
      return widget.sourcePath;
    }
    return ref.read(currentQuestionProvider)?.imagePath;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _process(_mode);
      _loadAiConfigured();
    });
  }

  Future<void> _loadAiConfigured() async {
    try {
      final config =
          await ref.read(settingsRepositoryProvider).getAiProviderConfig();
      final configured = ref.read(aiEnabledProvider) &&
          config != null &&
          config.baseUrl.isNotEmpty &&
          config.apiKey.isNotEmpty &&
          config.model.isNotEmpty;
      if (mounted) setState(() => _aiConfigured = configured);
    } catch (_) {
      if (mounted) setState(() => _aiConfigured = false);
    }
  }

  Future<void> _process(ImageProcessMode mode) async {
    final src = _sourcePath;
    if (src == null) return;
    if (mode == ImageProcessMode.original) {
      setState(() => _mode = mode);
      return;
    }
    if (_processedCache.containsKey(mode)) {
      setState(() => _mode = mode);
      return;
    }
    setState(() {
      _mode = mode;
      _processing = true;
      _error = null;
    });
    try {
      final service = ref.read(imageEnhanceServiceProvider);
      final path = await service.processAndSave(
        src,
        mode,
        dehandwritingStrength: _handwritingStrength.round(),
      );
      if (!mounted) return;
      setState(() {
        _processedCache[mode] = path;
        _processing = false;
        if (mode == ImageProcessMode.dehandwriting) _manualErased = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _processing = false;
        _error = '处理失败：$e';
      });
    }
  }

  /// 力度变化后重新生成去手写结果
  Future<void> _reprocessHandwriting() async {
    _processedCache.remove(ImageProcessMode.dehandwriting);
    await _process(ImageProcessMode.dehandwriting);
  }

  /// 手动擦除残留笔迹（对当前去手写结果）
  Future<void> _openEraser() async {
    final currentPath = _processedCache[ImageProcessMode.dehandwriting];
    if (currentPath == null) return;
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => ImageEraseScreen(imagePath: currentPath),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _processedCache[ImageProcessMode.dehandwriting] = result;
      _manualErased = true;
      _mode = ImageProcessMode.dehandwriting;
    });
  }

  String get _previewPath {
    if (_mode == ImageProcessMode.original) return _sourcePath ?? '';
    return _processedCache[_mode] ?? _sourcePath ?? '';
  }

  Future<void> _confirm({bool analyze = true}) async {
    if (_processing || _confirming) return;
    final src = _sourcePath;
    if (src == null) return;
    setState(() => _confirming = true);
    try {
      final finalPath = _mode == ImageProcessMode.original
          ? src
          : _processedCache[_mode] ?? src;

      if (widget.purpose == 'answer') {
        final questionId = widget.questionId;
        if (questionId == null) return;
        await ref
            .read(answerImagesProvider.notifier)
            .setAnswerImage(questionId, finalPath);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('答案已保存')),
          );
          // enhance 之下是裁剪页，再之下才是拍答案前的详情页：连退两层回到详情
          _popToOrigin(context);
        }
        return;
      }

      // reattach 模式：给已保存的错题补图，可选择随后重新解析
      if (widget.purpose == 'reattach') {
        final questionId = widget.questionId;
        final fallback = ref.read(currentQuestionProvider);
        if (questionId == null) return;
        final repository = ref.read(questionRepositoryProvider);
        final latest = await repository.getById(questionId) ?? fallback;
        if (latest == null) return;
        final analyzeNow = analyze && (_aiConfigured ?? false);
        final updated = latest.copyWith(
          imagePath: finalPath,
          contentStatus:
              analyzeNow ? ContentStatus.processing : ContentStatus.ready,
          analysisResult: analyzeNow ? null : latest.analysisResult,
        );
        await repository.update(updated);
        invalidateQuestionList(ref);
        ref.read(currentQuestionProvider.notifier).state = updated;
        if (!mounted) return;
        if (analyzeNow) {
          context.push('/analysis/loading');
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('已更新题目图片')),
          );
          _popToOrigin(context);
        }
        return;
      }

      // question 模式：更新当前错题草稿
      final current = ref.read(currentQuestionProvider);
      if (current == null) {
        if (mounted) context.go('/');
        return;
      }
      final newRecord = QuestionRecord.draft(
        id: current.id,
        imagePath: finalPath,
        subject: current.subject,
        recognizedText: '',
      ).copyWith(contentStatus: ContentStatus.processing);
      ref.read(currentQuestionProvider.notifier).state = newRecord;
      if (!mounted) return;
      if (analyze && (_aiConfigured ?? false)) {
        context.push('/analysis/loading');
      } else {
        context.push('/capture/manual-save');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  /// 从处理页（或答案/换图流程）退回进入拍照流程之前的页面。
  void _popToOrigin(BuildContext context) {
    final GoRouter? router = GoRouter.maybeOf(context);
    if (router == null) return;
    if (router.canPop()) router.pop(); // 处理页 → 裁剪页
    if (router.canPop()) router.pop(); // 裁剪页 → 来源页
  }

  /// question / reattach 模式的底部操作区：
  /// 已配置 AI → 主按钮「AI 解析并录入」（reattach 为「换图并解析」）+ 次按钮「仅保存 / 仅换图」；
  /// 未配置 AI → 主按钮「保存到错题本 / 仅换图」。
  Widget _buildQuestionActions() {
    final bool isDark = context.isDarkMode;
    final bool isReattach = widget.purpose == 'reattach';
    final bool aiConfigured = _aiConfigured ?? false;
    final bool busy = _processing || _confirming;

    final String primaryLabel;
    if (aiConfigured) {
      primaryLabel = isReattach ? '换图并解析' : 'AI 解析并录入';
    } else {
      primaryLabel = isReattach ? '仅换图' : '保存到错题本';
    }
    final String secondaryLabel = isReattach ? '仅换图' : '仅保存';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // 只在真的没配 AI 时才提示，正常情况不占版面
        if (!aiConfigured)
          Padding(
            padding: const EdgeInsets.only(bottom: 10, top: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(CupertinoIcons.info_circle,
                    size: 14,
                    color: context.secondaryText.withValues(alpha: 0.8)),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    isReattach
                        ? '未配置 AI 服务，将只更新题目图片'
                        : '未配置 AI 服务，可先保存题目，稍后再解析',
                    style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: context.secondaryText),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: <Widget>[
            Expanded(
              flex: aiConfigured ? 2 : 1,
              child: FilledButton.icon(
                onPressed: busy ? null : () => _confirm(analyze: aiConfigured),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                icon: Icon(
                  aiConfigured
                      ? CupertinoIcons.sparkles
                      : CupertinoIcons.checkmark_alt,
                  size: 18,
                ),
                label: Text(_confirming ? '处理中...' : primaryLabel),
              ),
            ),
            if (aiConfigured) ...<Widget>[
              const SizedBox(width: 10),
              Expanded(
                flex: 1,
                child: OutlinedButton(
                  onPressed: busy ? null : () => _confirm(analyze: false),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    backgroundColor: isDark ? null : Colors.white,
                  ),
                  child: Text(secondaryLabel),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isAnswer = widget.purpose == 'answer';
    final bool isReattach = widget.purpose == 'reattach';
    final bool aiConfigured = _aiConfigured ?? false;
    final bool busy = _processing || _confirming;

    final String pageTitle = isAnswer
        ? '处理答案图片'
        : isReattach
            ? '更换题图'
            : '图片处理';

    return Scaffold(
      appBar: AppBar(
        title: Text(pageTitle),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.chevron_left),
          onPressed: () => appGoBack(context),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              children: <Widget>[
                if (!isAnswer)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 2, 24, 10),
                    child: _CaptureSteps(
                      lastLabel: isReattach
                          ? '换图'
                          : (aiConfigured ? '解析并保存' : '保存'),
                    ),
                  ),
                // 图片预览区
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: context.softFill,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: context.hairline),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          if (_previewPath.isNotEmpty)
                            InteractiveViewer(
                              maxScale: 4,
                              child: Image.file(
                                File(_previewPath),
                                fit: BoxFit.contain,
                                key: ValueKey<String>(_previewPath),
                              ),
                            ),
                          if (!_processing)
                            Positioned(
                              left: 12,
                              top: 12,
                              child: _PreviewTag(
                                icon: _modeIcon(_mode),
                                label: _mode.label,
                              ),
                            ),
                          if (!_processing)
                            const Positioned(
                              right: 12,
                              bottom: 12,
                              child: _PreviewTag(
                                icon: CupertinoIcons.zoom_in,
                                label: '双指缩放看细节',
                              ),
                            ),
                          if (_processing)
                            Container(
                              color: context.colors.surface
                                  .withValues(alpha: 0.78),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    const SizedBox(
                                      width: 30,
                                      height: 30,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 3),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      '正在处理图片...',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: context.secondaryText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (_error != null)
                            Positioned(
                              left: 12,
                              right: 12,
                              bottom: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: AppPalette.tintOf(
                                      AppPalette.danger, context.isDarkMode),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: AppPalette.danger
                                          .withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    const Icon(
                                        CupertinoIcons.exclamationmark_triangle_fill,
                                        size: 15,
                                        color: AppPalette.danger),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: AppPalette.danger),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                // 底部控制面板
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    decoration: BoxDecoration(
                      color: context.colors.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: context.hairline),
                      boxShadow: context.cardShadow,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        // 处理模式分段控件 + 手动擦除入口
                        _BuildModeBar(
                          mode: _mode,
                          canErase: !_processing &&
                              (_processedCache[ImageProcessMode.dehandwriting] !=
                                  null),
                          onSelect: (ImageProcessMode mode) {
                            HapticFeedback.selectionClick();
                            _process(mode);
                          },
                          onErase: () {
                            HapticFeedback.selectionClick();
                            _openEraser();
                          },
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  _mode.description,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.secondaryText,
                                  ),
                                ),
                              ),
                              if (_mode == ImageProcessMode.dehandwriting &&
                                  _manualErased)
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                        CupertinoIcons.checkmark_circle_fill,
                                        size: 13,
                                        color: AppPalette.success),
                                    SizedBox(width: 4),
                                    Text(
                                      '已手动擦除残留',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppPalette.success,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        // 去手写力度
                        if (_mode == ImageProcessMode.dehandwriting)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Row(
                              children: <Widget>[
                                Text(
                                  '擦除强度',
                                  style: TextStyle(
                                      fontSize: 12, color: context.secondaryText),
                                ),
                                Expanded(
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 4,
                                      overlayShape: const RoundSliderOverlayShape(
                                          overlayRadius: 16),
                                    ),
                                    child: Slider(
                                      value: _handwritingStrength,
                                      min: 20,
                                      max: 60,
                                      divisions: 8,
                                      label:
                                          _handwritingStrength.round().toString(),
                                      onChanged: (double v) => setState(
                                          () => _handwritingStrength = v),
                                      onChangeEnd: (_) => _reprocessHandwriting(),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 34,
                                  alignment: Alignment.center,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppPalette.tintOf(AppPalette.brand,
                                        context.isDarkMode),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${_handwritingStrength.round()}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppPalette.brand,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 4),
                        if (isAnswer)
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: busy ? null : _confirm,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 50),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14)),
                              ),
                              icon: const Icon(CupertinoIcons.checkmark_alt),
                              label: Text(_confirming ? '保存中...' : '保存答案'),
                            ),
                          )
                        else ...<Widget>[
                          const CaptureTargetTile(
                            padding: EdgeInsets.only(bottom: 10),
                          ),
                          _buildQuestionActions(),
                        ],
                      ],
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
}

/// 处理页顶部的流程条：框选 → 处理 → 保存 / 解析。
class _CaptureSteps extends StatelessWidget {
  const _CaptureSteps({required this.lastLabel});

  final String lastLabel;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final List<(String, bool, bool)> steps = <(String, bool, bool)>[
      ('框选题目', true, false),
      ('调整图片', true, true),
      (lastLabel, false, false),
    ];
    return Row(
      children: <Widget>[
        Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (int i = 0; i < steps.length; i++) ...<Widget>[
                _StepPill(
                  label: steps[i].$1,
                  done: steps[i].$2,
                  active: steps[i].$3,
                ),
                if (i < steps.length - 1)
                  Expanded(
                    child: Container(
                      height: 1.5,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      color: steps[i].$2
                          ? AppPalette.brand.withValues(alpha: 0.35)
                          : (isDark
                              ? const Color(0xFF232B45)
                              : const Color(0xFFE7EAF2)),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.label,
    required this.done,
    required this.active,
  });

  final String label;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final Color color = done || active
        ? AppPalette.brand
        : context.secondaryText.withValues(alpha: 0.7);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: done
                ? AppPalette.brand
                : active
                    ? AppPalette.tintOf(AppPalette.brand, isDark)
                    : context.softFill,
            shape: BoxShape.circle,
            border: Border.all(
              color: done || active
                  ? AppPalette.brand
                  : context.secondaryText.withValues(alpha: 0.35),
            ),
          ),
          child: done
              ? const Icon(CupertinoIcons.checkmark,
                  size: 10, color: Colors.white)
              : active
                  ? Center(
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: AppPalette.brand,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active
                ? context.primaryText
                : (done ? color : context.secondaryText),
          ),
        ),
      ],
    );
  }
}

class _PreviewTag extends StatelessWidget {
  const _PreviewTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.56),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

IconData _modeIcon(ImageProcessMode mode) {
  return switch (mode) {
    ImageProcessMode.original => CupertinoIcons.photo,
    ImageProcessMode.enhance => CupertinoIcons.sparkles,
    ImageProcessMode.dehandwriting => CupertinoIcons.pencil,
  };
}

/// 处理模式栏：原图 / 增强 / 去手写 / 手动擦除（入口动作）。
class _BuildModeBar extends StatelessWidget {
  const _BuildModeBar({
    required this.mode,
    required this.canErase,
    required this.onSelect,
    required this.onErase,
  });

  final ImageProcessMode mode;
  final bool canErase;
  final ValueChanged<ImageProcessMode> onSelect;
  final VoidCallback onErase;

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final Color selectedBg = isDark
        ? AppPalette.brand.withValues(alpha: 0.24)
        : AppPalette.brandTint;
    final Color selectedFg =
        isDark ? const Color(0xFFC7D2FE) : AppPalette.brandDeep;

    Widget item({
      required IconData icon,
      required String label,
      required bool selected,
      required bool enabled,
      required VoidCallback onTap,
    }) {
      final Color fg = !enabled
          ? context.secondaryText.withValues(alpha: 0.4)
          : selected
              ? selectedFg
              : context.secondaryText;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? onTap : null,
            child: Container(
              height: 46,
              // 同其它分段控件：选中底色不做补间，换肤时一帧到位
              decoration: BoxDecoration(
                color: selected ? selectedBg : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(icon, size: 17, color: fg),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.softFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.hairline),
      ),
      child: Row(
        children: <Widget>[
          for (final ImageProcessMode m in ImageProcessMode.values)
            item(
              icon: _modeIcon(m),
              label: m.label,
              selected: mode == m,
              enabled: true,
              onTap: () => onSelect(m),
            ),
          item(
            icon: CupertinoIcons.paintbrush,
            label: '手动擦除',
            selected: false,
            enabled: canErase,
            onTap: onErase,
          ),
        ],
      ),
    );
  }
}
