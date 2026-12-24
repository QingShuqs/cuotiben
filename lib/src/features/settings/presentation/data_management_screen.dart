import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/data/files/question_backup_service.dart';
import 'package:smart_wrong_notebook/src/data/services/analysis_failure_log_service.dart';
import 'package:smart_wrong_notebook/src/data/services/backup_housekeeping.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/apple_action_sheet.dart';

final FutureProvider<StorageUsage?> _storageUsageProvider =
    FutureProvider<StorageUsage?>((ref) async {
  ref.watch(questionListProvider);
  try {
    return await ref.read(backupHousekeepingProvider).storageUsage();
  } catch (_) {
    // 存储目录不可用（如测试环境无 path_provider）时不影响其他数据操作
    return null;
  }
});

final FutureProvider<bool> _autoBackupEnabledProvider = FutureProvider<bool>(
  (ref) async {
    try {
      return await ref.read(backupHousekeepingProvider).isAutoBackupEnabled();
    } catch (_) {
      return true;
    }
  },
);

class DataManagementScreen extends ConsumerWidget {
  const DataManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questionsAsync = ref.watch(questionListProvider);
    final reviewLogsAsync = ref.watch(reviewLogListProvider);
    final scanTaskCountAsync = ref.watch(scanTaskCountProvider);
    final failedTaskCountAsync = ref.watch(failedAnalysisTaskCountProvider);
    final bool aiEnabled = ref.watch(aiEnabledProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('数据管理'),
        leading: IconButton(
            icon: const Icon(CupertinoIcons.chevron_left),
            onPressed: () => Navigator.of(context).pop()),
      ),
      body: questionsAsync.when(
        data: (questions) => ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            _DataCard(
              icon: CupertinoIcons.tray,
              title: '题库总量',
              trailing: '${questions.length} 题',
            ),
            const SizedBox(height: 8),
            _DataCard(
              icon: CupertinoIcons.clock,
              title: '复习记录总量',
              trailingWidget: reviewLogsAsync.when(
                data: (logs) =>
                    Text('${logs.length} 条', style: _trailingStyle(context)),
                loading: () => const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                error: (_, __) => Text('加载失败', style: _subtitleStyle(context)),
              ),
            ),
            const SizedBox(height: 8),
            _DataCard(
              icon: CupertinoIcons.doc_text_search,
              title: '扫题任务总量',
              trailingWidget: scanTaskCountAsync.when(
                data: (count) =>
                    Text('$count 条', style: _trailingStyle(context)),
                loading: () => const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (_, __) => Text('加载失败', style: _subtitleStyle(context)),
              ),
            ),
            const SizedBox(height: 8),
            if (aiEnabled) ...<Widget>[
              _DataCard(
                icon: CupertinoIcons.exclamationmark_triangle,
                iconColor: Colors.orange,
                title: 'AI 失败任务',
                subtitle: '导出脱敏日志，便于定位问题',
                trailingWidget: failedTaskCountAsync.when(
                  data: (count) => Text(
                    '$count 条',
                    style: _trailingStyle(context),
                  ),
                  loading: () => const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  error: (_, __) =>
                      Text('加载失败', style: _subtitleStyle(context)),
                ),
                onTap: failedTaskCountAsync.valueOrNull == null ||
                        failedTaskCountAsync.valueOrNull == 0
                    ? null
                    : () => _exportFailureLogs(context, ref),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 16),
            _AutoBackupCard(enabledAsync: ref.watch(_autoBackupEnabledProvider)),
            const SizedBox(height: 8),
            _StorageUsageCard(usageAsync: ref.watch(_storageUsageProvider)),
            const SizedBox(height: 8),
            _DataCard(
              icon: CupertinoIcons.clear_circled,
              title: '清理导出文件',
              subtitle: '只保留最近 3 个导出文件，其余删除',
              onTap: () => _cleanupExports(context, ref),
            ),
            const SizedBox(height: 16),
            _DataCard(
              icon: CupertinoIcons.arrow_up,
              title: '导入错题',
              subtitle: '从备份 zip 恢复题目、图片和复习记录',
              onTap: () => _importQuestions(context, ref),
            ),
            const SizedBox(height: 8),
            _DataCard(
              icon: CupertinoIcons.arrow_down,
              title: '导出当前题库',
              subtitle: '题目 + 题面图 + 答案图 + 文件夹，存到 Documents/exports 并弹出分享',
              onTap: questions.isEmpty
                  ? null
                  : () => _exportQuestions(context, ref, questions),
            ),
            const SizedBox(height: 8),
            _DataCard(
              icon: CupertinoIcons.trash,
              iconColor: Colors.red,
              title: '清空所有数据',
              titleColor: Colors.red,
              subtitle: '删除错题、复习记录和扫题任务，不可恢复',
              onTap: () => _confirmClearAll(context, ref, questions.length),
            ),
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败: $e')),
      ),
    );
  }

  Future<void> _exportFailureLogs(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      final repository = ref.read(analysisJobRepositoryProvider);
      if (repository == null) {
        throw StateError('任务存储尚未初始化');
      }
      final jobs = await repository.listAll();
      const service = AnalysisFailureLogService();
      final failures = service.failedJobs(jobs);
      if (failures.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('当前没有可导出的失败任务')),
          );
        }
        return;
      }

      final dir = await getApplicationDocumentsDirectory();
      final exportDir = Directory('${dir.path}/exports');
      await exportDir.create(recursive: true);
      final timestamp = DateTime.now()
          .toIso8601String()
          .replaceAll(RegExp(r'[:.]'), '-')
          .replaceFirst('Z', '');
      final file = File('${exportDir.path}/ai-failure-logs-$timestamp.json');
      final payload = service.buildExportPayload(
        jobs,
        exportedAt: DateTime.now(),
      );
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(payload),
      );

      if (!context.mounted) return;
      await Share.shareXFiles(
        [XFile(file.path)],
        text: '导出 ${failures.length} 条 AI 失败日志（已脱敏）',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败日志失败: $e')),
        );
      }
    }
  }

  Future<void> _exportQuestions(
    BuildContext context,
    WidgetRef ref,
    List<QuestionRecord> questions,
  ) async {
    try {
      final QuestionBackupExport exported = await _withProgress(
        context,
        '正在打包 ${questions.length} 道题…',
        () async {
          final answerImages =
              await ref.read(answerImageServiceProvider).loadAll();
          final reviewLogs =
              await ref.read(reviewLogRepositoryProvider).listAll();
          final folders =
              await ref.read(folderRepositoryProvider).listAll();
          return QuestionBackupService().export(
            questions: questions,
            answerImages: answerImages,
            reviewLogs: reviewLogs,
            folders: folders,
          );
        },
      );

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已导出到：${exported.file.path}'),
          duration: const Duration(seconds: 4),
        ),
      );
      await Share.shareXFiles(
        [XFile(exported.file.path)],
        text: '导出 ${exported.questionCount} 道错题'
            '（题面图 ${exported.questionImageCount} 张、'
            '答案图 ${exported.answerImageCount} 张、'
            '复习记录 ${exported.reviewLogCount} 条）',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败: $e')),
        );
      }
    }
  }

  Future<void> _importQuestions(BuildContext context, WidgetRef ref) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip', 'json'],
      );
      if (result == null || result.files.isEmpty) return;
      final path = result.files.first.path;
      if (path == null) return;
      if (!context.mounted) return;

      final QuestionBackupImport imported = await _withProgress(
        context,
        '正在导入备份…',
        () => QuestionBackupService().import(
          File(path),
          repository: ref.read(questionRepositoryProvider),
          answerImages: ref.read(answerImageServiceProvider),
          reviewLogs: ref.read(reviewLogRepositoryProvider),
          folders: ref.read(folderRepositoryProvider),
        ),
      );

      invalidateQuestionList(ref);
      ref.invalidate(answerImagesProvider);
      ref.invalidate(reviewLogListProvider);

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(imported.summary)),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入失败: $e')),
        );
      }
    }
  }

  /// 打包 / 解包可能耗时数秒，用不可关闭的进度框挡住重复点击。
  Future<T> _withProgress<T>(
    BuildContext context,
    String message,
    Future<T> Function() action,
  ) async {
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: <Widget>[
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 16),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    ));

    try {
      return await action();
    } finally {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
  }

  Future<void> _cleanupExports(BuildContext context, WidgetRef ref) async {
    try {
      final removed =
          await ref.read(backupHousekeepingProvider).cleanupExports();
      ref.invalidate(_storageUsageProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(removed == 0 ? '导出目录已经很干净了' : '已清理 $removed 个旧导出文件'),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('清理失败: $e')),
        );
      }
    }
  }

  Future<void> _confirmClearAll(
      BuildContext context, WidgetRef ref, int questionCount) async {
    final taskCount =
        await ref.read(scanTaskLifecycleServiceProvider).countTasks();
    if (!context.mounted) return;
    if (questionCount == 0 && taskCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('没有可清空的数据')),
      );
      return;
    }
    final bool confirmed = await showAppleConfirmDialog(
      context,
      title: '确认清空',
      message: '确定要删除 $questionCount 道错题和 $taskCount 条扫题记录吗？此操作不可恢复。',
      confirmLabel: '清空',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await _clearAllData(ref, context, taskCount: taskCount);
  }

  Future<void> _clearAllData(
    WidgetRef ref,
    BuildContext context, {
    required int taskCount,
  }) async {
    final repo = ref.read(questionRepositoryProvider);
    final all = await repo.listAll();
    await ref.read(scanTaskLifecycleServiceProvider).clearAllTasks();
    for (final q in all) {
      await repo.delete(q.id);
    }
    await ref.read(reviewLogRepositoryProvider).clear();
    invalidateQuestionList(ref);
    ref.invalidate(scanTaskCountProvider);
    ref.read(currentQuestionProvider.notifier).state = null;
    ref.read(currentQuestionSplitSessionProvider.notifier).state = null;

    try {
      final answerImageService = ref.read(answerImageServiceProvider);
      final answerImages = await answerImageService.loadAll();
      for (final path in answerImages.values) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
      await answerImageService.saveAll(<String, String>{});
    } catch (_) {}
    ref.invalidate(answerImagesProvider);

    try {
      for (final q in all) {
        final file = File(q.imagePath);
        if (await file.exists()) await file.delete();
      }
    } catch (_) {}

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已清空 ${all.length} 道错题和 $taskCount 条扫题记录'),
        ),
      );
    }
  }
}

class _AutoBackupCard extends ConsumerStatefulWidget {
  const _AutoBackupCard({required this.enabledAsync});

  final AsyncValue<bool> enabledAsync;

  @override
  ConsumerState<_AutoBackupCard> createState() => _AutoBackupCardState();
}

class _AutoBackupCardState extends ConsumerState<_AutoBackupCard> {
  bool _busy = false;

  Future<void> _backupNow() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final File? file = await ref.read(backupHousekeepingProvider).runNow();
      if (!mounted) return;
      ref.invalidate(_storageUsageProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(file == null
              ? '当前还没有错题，无需备份'
              : '已备份到：${file.path}'),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('备份失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreLatest() async {
    if (_busy) return;
    final hk = ref.read(backupHousekeepingProvider);
    final List<File> files = await hk.listAutoBackups();
    if (!mounted) return;
    if (files.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('还没有自动备份，先点「立即备份」生成一份')),
      );
      return;
    }
    final File latest = files.first;
    final DateTime modified = latest.statSync().modified;
    final String stamp = '${modified.year}-${modified.month.toString().padLeft(2, '0')}-'
        '${modified.day.toString().padLeft(2, '0')} '
        '${modified.hour.toString().padLeft(2, '0')}:${modified.minute.toString().padLeft(2, '0')}';
    final bool confirmed = await showAppleConfirmDialog(
      context,
      title: '恢复备份',
      message: '将用 $stamp 的备份覆盖同 id 的题目、图片、文件夹和复习记录，确定恢复吗？',
      confirmLabel: '恢复',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final imported = await hk.restoreBackup(latest);
      if (!mounted) return;
      invalidateQuestionList(ref);
      ref.invalidate(answerImagesProvider);
      ref.invalidate(reviewLogListProvider);
      ref.invalidate(scanTaskCountProvider);
      ref.invalidate(_storageUsageProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text('恢复完成：${imported.summary}'),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('恢复失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final enabledAsync = widget.enabledAsync;
    final enabled = enabledAsync.valueOrNull ?? true;
    final usage = ref.watch(_storageUsageProvider).valueOrNull;
    final last = usage?.lastAutoBackupAt;
    final lastLabel = last == null
        ? '尚未备份'
        : '上次备份 ${last.year}-${last.month.toString().padLeft(2, '0')}-'
            '${last.day.toString().padLeft(2, '0')} '
            '${last.hour.toString().padLeft(2, '0')}:${last.minute.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(CupertinoIcons.cloud_upload,
                  size: 24, color: colorScheme.onSurfaceVariant),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('自动备份', style: _titleStyle(context)),
                    const SizedBox(height: 4),
                    Text('每 7 天保留最近 1 份，存于 Documents/backups',
                        style: _subtitleStyle(context)),
                    const SizedBox(height: 4),
                    Text(lastLabel, style: _subtitleStyle(context)),
                  ],
                ),
              ),
              Switch(
                value: enabled,
                onChanged: (bool value) async {
                  await ref
                      .read(backupHousekeepingProvider)
                      .setAutoBackupEnabled(value);
                  ref.invalidate(_autoBackupEnabledProvider);
                },
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: _busy ? null : _backupNow,
                child: Text(_busy ? '处理中…' : '立即备份'),
              ),
              TextButton(
                onPressed: _busy ? null : _restoreLatest,
                child: const Text('恢复上次备份'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StorageUsageCard extends StatelessWidget {
  const _StorageUsageCard({required this.usageAsync});

  final AsyncValue<StorageUsage?> usageAsync;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: usageAsync.when(
        data: (usage) => usage == null
            ? Row(
                children: <Widget>[
                  Icon(CupertinoIcons.archivebox,
                      size: 24, color: colorScheme.onSurfaceVariant),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('存储占用', style: _titleStyle(context)),
                        const SizedBox(height: 4),
                        Text('暂时无法读取存储占用', style: _subtitleStyle(context)),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(CupertinoIcons.archivebox,
                    size: 24, color: colorScheme.onSurfaceVariant),
                const SizedBox(width: 16),
                Text('存储占用', style: _titleStyle(context)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: _usageItem(context, '图片', formatBytes(usage.imageBytes)),
                ),
                Expanded(
                  child: _usageItem(context, '导出文件', formatBytes(usage.exportBytes)),
                ),
                Expanded(
                  child: _usageItem(
                    context,
                    '自动备份',
                    '${usage.autoBackupCount} 份 · ${formatBytes(usage.backupBytes)}',
                  ),
                ),
              ],
            ),
          ],
        ),
        loading: () => Row(
          children: <Widget>[
            Icon(CupertinoIcons.archivebox,
                size: 24, color: colorScheme.onSurfaceVariant),
            const SizedBox(width: 16),
            Text('统计存储占用…', style: _subtitleStyle(context)),
          ],
        ),
        error: (_, __) => Text('存储占用读取失败', style: _subtitleStyle(context)),
      ),
    );
  }

  Widget _usageItem(BuildContext context, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: _subtitleStyle(context)),
        const SizedBox(height: 2),
        Text(value, style: _titleStyle(context)),
      ],
    );
  }
}

class _DataCard extends StatelessWidget {
  const _DataCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.trailingWidget,
    this.iconColor,
    this.titleColor,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? trailing;
  final Widget? trailingWidget;
  final Color? iconColor;
  final Color? titleColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final effectiveIconColor = iconColor ?? colorScheme.onSurfaceVariant;

    return Material(
      color: colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 24, color: effectiveIconColor),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: _titleStyle(context, color: titleColor)),
                    if (subtitle != null) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(subtitle!, style: _subtitleStyle(context)),
                    ],
                  ],
                ),
              ),
              if (trailingWidget != null)
                trailingWidget!
              else if (trailing != null)
                Text(trailing!, style: _trailingStyle(context))
              else if (onTap != null)
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 22,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle _titleStyle(BuildContext context, {Color? color}) {
  final colorScheme = Theme.of(context).colorScheme;
  return TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: color ?? colorScheme.onSurface);
}

TextStyle _subtitleStyle(BuildContext context) {
  final colorScheme = Theme.of(context).colorScheme;
  return TextStyle(
      fontSize: 12, color: colorScheme.onSurfaceVariant, height: 1.35);
}

TextStyle _trailingStyle(BuildContext context) {
  final colorScheme = Theme.of(context).colorScheme;
  return TextStyle(
      fontSize: 16, fontWeight: FontWeight.w600, color: colorScheme.onSurface);
}
