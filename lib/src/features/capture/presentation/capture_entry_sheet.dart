import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';

class CaptureEntrySheet extends ConsumerStatefulWidget {
  const CaptureEntrySheet({super.key});

  @override
  ConsumerState<CaptureEntrySheet> createState() => _CaptureEntrySheetState();
}

class _CaptureEntrySheetState extends ConsumerState<CaptureEntrySheet> {
  bool _isLoading = false;
  String? _errorMessage;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const orange = Color(0xFFEA580C);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '添加错题',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '选择一种方式录入你的错题',
              style: TextStyle(
                  fontSize: 13, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            if (_isLoading)
              Container(
                padding: const EdgeInsets.all(40),
                child: Column(
                  children: <Widget>[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text('正在打开相机...',
                        style: TextStyle(color: colorScheme.onSurfaceVariant)),
                  ],
                ),
              )
            else ...<Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: _EntryOption(
                      icon: CupertinoIcons.camera,
                      iconColor: const Color(0xFF6366F1),
                      iconBg: isDark
                          ? const Color(0xFF6366F1).withValues(alpha: 0.16)
                          : const Color(0xFFEEF2FF),
                      label: '拍照',
                      description: '使用相机拍摄错题',
                      onTap: () => _pickAndNavigate(fromCamera: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _EntryOption(
                      icon: CupertinoIcons.photo,
                      iconColor: const Color(0xFFD97706),
                      iconBg: isDark
                          ? const Color(0xFFD97706).withValues(alpha: 0.16)
                          : const Color(0xFFFFFBEB),
                      label: '相册',
                      description: '从相册选择图片',
                      onTap: () => _pickAndNavigate(fromCamera: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // 流程预告：拍完还要做什么，降低不确定感
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  _FlowDot(index: '1', label: '拍照 / 选图'),
                  _FlowArrow(),
                  _FlowDot(index: '2', label: '框选题目'),
                  _FlowArrow(),
                  _FlowDot(index: '3', label: '保存或解析'),
                ],
              ),
            ],
            if (_errorMessage != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? orange.withValues(alpha: 0.14)
                      : const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: isDark
                          ? orange.withValues(alpha: 0.35)
                          : const Color(0xFFFED7AA)),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(CupertinoIcons.exclamationmark_triangle,
                        size: 18, color: orange),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_errorMessage!,
                          style: TextStyle(
                              fontSize: 12,
                              color:
                                  isDark ? orange : const Color(0xFF9A3412))),
                    ),
                    IconButton(
                      icon: const Icon(CupertinoIcons.xmark, size: 16),
                      onPressed: () => setState(() => _errorMessage = null),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndNavigate({required bool fromCamera}) async {
    final router = GoRouter.of(context);
    HapticFeedback.selectionClick();

    // 不再强制要求 AI 配置：未配置时可在处理页选择「不解析直接保存」
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final capture = ref.read(captureServiceProvider);
      final result = fromCamera
          ? await capture.pickFromCamera()
          : await capture.pickFromGallery();

      if (!mounted) return;

      setState(() => _isLoading = false);

      if (result.isCancelled) {
        // User cancelled - just close the sheet silently
        Navigator.pop(context);
        return;
      }

      if (result.errorMessage != null) {
        // Show error message
        String message;
        if (result.errorMessage!.contains('permission')) {
          message = '相机权限被拒绝，请在系统设置中开启';
        } else {
          message = '打开失败: ${result.errorMessage}';
        }
        setState(() => _errorMessage = message);
        return;
      }

      if (result.record != null) {
        // 新的拍照流程：清空上一次的保存目录，并记住原图供返回裁剪页重裁
        ref.read(captureTargetProvider.notifier).state = null;
        ref.read(captureSourcePathProvider.notifier).state =
            result.record!.imagePath;
        ref.read(currentQuestionProvider.notifier).state = result.record;
        Navigator.pop(context);
        debugPrint('[CaptureEntrySheet] Navigating to /capture/crop');
        router.push('/capture/crop');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = '操作失败: $e';
      });
    }
  }
}

class _FlowDot extends StatelessWidget {
  const _FlowDot({required this.index, required this.label});

  final String index;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppPalette.tintOf(AppPalette.brand, context.isDarkMode),
            shape: BoxShape.circle,
          ),
          child: Text(
            index,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: AppPalette.brand,
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: context.secondaryText,
          ),
        ),
      ],
    );
  }
}

class _FlowArrow extends StatelessWidget {
  const _FlowArrow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Icon(
        CupertinoIcons.chevron_right,
        size: 11,
        color: context.secondaryText.withValues(alpha: 0.5),
      ),
    );
  }
}

class _EntryOption extends StatelessWidget {
  const _EntryOption({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String label;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: context.hairline),
          boxShadow: context.cardShadow,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Icon(icon, size: 27, color: iconColor),
            ),
            const SizedBox(height: 12),
            Text(label,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface)),
            const SizedBox(height: 4),
            Text(description,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12, color: colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
