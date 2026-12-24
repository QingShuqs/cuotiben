import 'dart:async';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/data/remote/ai/ai_analysis_service.dart';
import 'package:smart_wrong_notebook/src/data/services/question_analysis_coordinator.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/shared/navigation/app_back.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_surface.dart';

class AnalysisLoadingScreen extends ConsumerStatefulWidget {
  const AnalysisLoadingScreen({super.key});

  @override
  ConsumerState<AnalysisLoadingScreen> createState() =>
      _AnalysisLoadingScreenState();
}

class _AnalysisLoadingScreenState extends ConsumerState<AnalysisLoadingScreen> {
  String? _errorMessage;
  String? _debugInfo;
  int _step = 0;
  String? _progressText;
  bool _canContinueInBackground = false;
  Timer? _stepTimer;

  final _steps = const ['正在识别题目...', '正在理解题意...', '正在生成解析...', '即将完成...'];

  @override
  void initState() {
    super.initState();
    _runAnalysis();
    _animateSteps();
  }

  void _animateSteps() {
    _stepTimer?.cancel();
    _stepTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_step < _steps.length - 1) {
        setState(() => _step++);
      } else {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _stepTimer?.cancel();
    super.dispose();
  }

  Future<void> _runAnalysis() async {
    final current = ref.read(currentQuestionProvider);
    if (current == null) {
      if (mounted) context.go('/');
      return;
    }

    // 检查配置并显示调试信息
    final settingsRepo = ref.read(settingsRepositoryProvider);
    final config = await settingsRepo.getAiProviderConfig();

    String debugInfo = '配置状态:\n';
    debugInfo += '- 配置对象: ${config != null ? "存在" : "为空"}\n';
    if (config != null) {
      debugInfo +=
          '- baseUrl: ${config.baseUrl.isNotEmpty ? config.baseUrl : "(空)"}\n';
      debugInfo +=
          '- model: ${config.model.isNotEmpty ? config.model : "(空)"}\n';
      debugInfo +=
          '- apiKey: ${config.apiKey.isNotEmpty ? "[已设置(${config.apiKey.length}字符)]" : "(空)"}\n';
    } else {
      debugInfo += '\n请到设置中配置 AI 服务';
    }

    if (!mounted) return;
    setState(() => _debugInfo = debugInfo);

    try {
      final coordinator = ref.read(questionAnalysisCoordinatorProvider);
      final QuestionRecord updated;
      if (coordinator is BackgroundQuestionAnalysisCoordinator) {
        final handle = await coordinator.enqueue(current);
        if (mounted) {
          setState(() => _canContinueInBackground = true);
        }
        updated = await coordinator.waitForResult(handle);
      } else {
        updated = await coordinator.analyze(
          current,
          onProgress: (completed, total, {int failed = 0}) {
            if (!mounted) return;
            setState(() {
              _stepTimer?.cancel();
              if (completed == 0) {
                _progressText = '正在依次分析 $total 道题...';
                return;
              }
              final suffix = failed > 0 ? '（$failed题失败）' : '';
              _progressText = '已完成 $completed/$total题分析$suffix';
            });
          },
        );
      }
      if (!mounted) return;
      final activeQuestion = ref.read(currentQuestionProvider);
      if (activeQuestion?.id != current.id) return;
      ref.read(currentQuestionProvider.notifier).state = updated;

      _stepTimer?.cancel();
      // 用 pushReplacement 把 loading 换成结果页，返回时回到处理页/来源页
      context.pushReplacement('/analysis/result');
    } on AiAnalysisException catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _debugInfo = debugInfo;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? previewPath = ref.watch(currentQuestionProvider)?.imagePath;
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 解析'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.chevron_left),
          onPressed: () => appGoBack(context),
        ),
      ),
      body: _errorMessage != null
          ? _buildErrorView(context)
          : _LoadingView(
              step: _step,
              steps: _steps,
              progressText: _progressText,
              previewPath: previewPath,
              onContinueInBackground:
                  _canContinueInBackground ? () => context.go('/') : null,
            ),
    );
  }

  Widget _buildErrorView(BuildContext context) {
    final bool isDark = context.isDarkMode;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: AppCard(
            padding: const EdgeInsets.all(24),
            shadow: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppPalette.tintOf(AppPalette.orange, isDark),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    CupertinoIcons.exclamationmark_circle_fill,
                    color: AppPalette.orange,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '解析没有完成',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: context.primaryText,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.tintOf(AppPalette.orange, isDark),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorMessage!,
                    textAlign: TextAlign.left,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: isDark
                          ? const Color(0xFFFDBA74)
                          : const Color(0xFF9A3412),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          setState(() {
                            _errorMessage = null;
                            _progressText = null;
                            _step = 0;
                            _canContinueInBackground = false;
                          });
                          _runAnalysis();
                          _animateSteps();
                        },
                        icon: const Icon(CupertinoIcons.refresh, size: 17),
                        label: const Text('重试'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => context.push('/settings/provider'),
                        child: const Text('检查 AI 配置'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () =>
                      context.pushReplacement('/capture/manual-save'),
                  icon: const Icon(CupertinoIcons.tray_arrow_down, size: 16),
                  label: const Text('先保存到错题本，稍后再解析'),
                  style: TextButton.styleFrom(
                    textStyle: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 8),
                Theme(
                  data: Theme.of(context).copyWith(
                    dividerColor: Colors.transparent,
                  ),
                  child: ExpansionTile(
                    dense: true,
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: EdgeInsets.zero,
                    shape: const Border(),
                    collapsedShape: const Border(),
                    title: Text(
                      '技术详情',
                      style: TextStyle(
                          fontSize: 12, color: context.secondaryText),
                    ),
                    children: <Widget>[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.softFill,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Text(
                            _debugInfo ?? '',
                            style: const TextStyle(
                                fontSize: 11, fontFamily: 'monospace'),
                          ),
                        ),
                      ),
                    ],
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

class _LoadingView extends StatefulWidget {
  const _LoadingView({
    required this.step,
    required this.steps,
    this.progressText,
    this.previewPath,
    this.onContinueInBackground,
  });

  final int step;
  final List<String> steps;
  final String? progressText;
  final String? previewPath;
  final VoidCallback? onContinueInBackground;

  @override
  State<_LoadingView> createState() => _LoadingViewState();
}

class _LoadingViewState extends State<_LoadingView>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1800),
      vsync: this,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final String headline = widget.progressText ?? widget.steps[widget.step];
    final String caption = widget.progressText != null
        ? '多题依次分析中，请稍候...'
        : 'AI 正在生成学习分析，请稍候...';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // 顶部扫描图：有题目图片就显示缩略图 + 呼吸光圈
              AnimatedBuilder(
                animation: _controller,
                builder: (_, Widget? child) {
                  final double t = _controller.value;
                  return Container(
                    width: 128,
                    height: 128,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppPalette.tintOf(AppPalette.brand, isDark),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: AppPalette.brand
                              .withValues(alpha: 0.10 + 0.12 * t),
                          blurRadius: 18 + 14 * t,
                          spreadRadius: 2 + 4 * t,
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: child,
                  );
                },
                child: _buildPreview(isDark),
              ),
              const SizedBox(height: 26),
              Text(
                headline,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: context.primaryText,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                caption,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: context.secondaryText),
              ),
              const SizedBox(height: 22),
              // 步骤清单：已完成的打勾、当前的高亮
              if (widget.progressText == null)
                AppCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  shadow: true,
                  child: Column(
                    children: List<Widget>.generate(widget.steps.length,
                        (int i) {
                      final bool done = i < widget.step;
                      final bool active = i == widget.step;
                      final Color fg = done
                          ? AppPalette.success
                          : active
                              ? context.colors.primary
                              : context.secondaryText.withValues(alpha: 0.65);
                      return Padding(
                        padding: EdgeInsets.only(
                            bottom: i == widget.steps.length - 1 ? 0 : 10),
                        child: Row(
                          children: <Widget>[
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: done
                                  ? const Icon(CupertinoIcons.checkmark_circle_fill,
                                      size: 17, color: AppPalette.success)
                                  : active
                                      ? const Padding(
                                          padding: EdgeInsets.all(2),
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2),
                                        )
                                      : Icon(CupertinoIcons.circle,
                                          size: 15, color: fg),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.steps[i],
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight:
                                      active ? FontWeight.w700 : FontWeight.w500,
                                  color: active
                                      ? context.primaryText
                                      : context.secondaryText,
                                ),
                              ),
                            ),
                            if (done)
                              Text('完成',
                                  style: TextStyle(
                                      fontSize: 11, color: fg)),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              if (widget.onContinueInBackground != null) ...<Widget>[
                const SizedBox(height: 22),
                OutlinedButton.icon(
                  onPressed: widget.onContinueInBackground,
                  icon: const Icon(CupertinoIcons.camera, size: 18),
                  label: const Text('继续录题'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(180, 48),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '解析会在后台继续，完成后可在首页查看',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: context.secondaryText),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(bool isDark) {
    final String path = widget.previewPath ?? '';
    if (path.isNotEmpty && File(path).existsSync()) {
      return ClipOval(
        child: Image.file(
          File(path),
          width: 104,
          height: 104,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallbackIcon(isDark),
        ),
      );
    }
    return _fallbackIcon(isDark);
  }

  Widget _fallbackIcon(bool isDark) {
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2547) : Colors.white,
        shape: BoxShape.circle,
      ),
      child: const Icon(CupertinoIcons.sparkles,
          size: 40, color: AppPalette.brand),
    );
  }
}
