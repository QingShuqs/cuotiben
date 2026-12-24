import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/widgets/capture_target_tile.dart';
import 'package:smart_wrong_notebook/src/shared/navigation/app_back.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_surface.dart';

/// 不解析直接保存：选择科目（可填出处/备注），把错题存入错题本。
/// 适用于未配置 AI 服务、或暂时不需要 AI 解析的场景。
class ManualSaveScreen extends ConsumerStatefulWidget {
  const ManualSaveScreen({super.key});

  @override
  ConsumerState<ManualSaveScreen> createState() => _ManualSaveScreenState();
}

class _ManualSaveScreenState extends ConsumerState<ManualSaveScreen> {
  Subject _selected = Subject.unknown;
  final _textController = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final target = ref.read(captureTargetProvider);
    if (target?.subject != null) _selected = target!.subject!;
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final current = ref.read(currentQuestionProvider);
    if (current == null) {
      context.go('/');
      return;
    }
    setState(() => _saving = true);
    try {
      final text = _textController.text.trim();
      final target = ref.read(captureTargetProvider);
      final Subject subject =
          _selected == Subject.unknown && target?.subject != null
              ? target!.subject!
              : _selected;
      final record = current.copyWith(
        subject: subject,
        folderId: target?.folderId,
        clearFolderId: target?.folderId == null,
        sourceNote: text,
        extractedQuestionText: '',
        normalizedQuestionText: '',
        contentStatus: ContentStatus.ready,
      );
      await ref.read(questionRepositoryProvider).saveDraft(record);
      invalidateQuestionList(ref);
      ref.read(captureTargetProvider.notifier).state = null;
      ref.read(currentQuestionProvider.notifier).state = record;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已保存到错题本')),
      );
      context.go('/notebook');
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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = context.isDarkMode;
    final current = ref.watch(currentQuestionProvider);
    final String imagePath = current?.imagePath ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('保存错题'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.chevron_left),
          onPressed: () => appGoBack(context),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
              children: <Widget>[
                // 图片预览
                if (imagePath.isNotEmpty && File(imagePath).existsSync())
                  Container(
                    constraints: const BoxConstraints(maxHeight: 240),
                    decoration: BoxDecoration(
                      color: context.softFill,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: context.hairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.file(
                      File(imagePath),
                      width: double.infinity,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => SizedBox(
                        height: 100,
                        child: Center(
                          child: Text(
                            '图片加载失败',
                            style: TextStyle(
                                fontSize: 13, color: context.secondaryText),
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpace.lg),
                // 保存目录
                const CaptureTargetTile(padding: EdgeInsets.zero),
                const SizedBox(height: AppSpace.xl),
                const AppSectionTitle('选择科目'),
                const SizedBox(height: AppSpace.md),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final subject in <Subject>[
                      Subject.unknown,
                      ...SubjectRegistry.selectables,
                    ])
                      Builder(builder: (_) {
                        final bool selected = _selected == subject;
                        return ChoiceChip(
                          label: Text(subject.label),
                          avatar: Icon(
                            subject.icon,
                            size: 15,
                            color: selected
                                ? (isDark
                                    ? const Color(0xFFC7D2FE)
                                    : AppPalette.brandDeep)
                                : subject.color,
                          ),
                          selected: selected,
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            setState(() => _selected = subject);
                          },
                        );
                      }),
                  ],
                ),
                const SizedBox(height: AppSpace.xl),
                const AppSectionTitle('题目（可选）'),
                const SizedBox(height: AppSpace.md),
                TextField(
                  controller: _textController,
                  maxLines: 3,
                  maxLength: 300,
                  style: const TextStyle(fontSize: 14, height: 1.5),
                  decoration: InputDecoration(
                    hintText: '如 A1.1、模拟卷三第 8 题',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF141A2E) : Colors.white,
                    alignLabelWithHint: true,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: context.hairline),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide:
                          BorderSide(color: colorScheme.primary, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(CupertinoIcons.checkmark_alt),
                  label: Text(_saving ? '保存中...' : '保存到错题本'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
