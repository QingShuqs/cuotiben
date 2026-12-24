import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:smart_wrong_notebook/src/data/files/question_backup_service.dart';
import 'package:smart_wrong_notebook/src/data/repositories/question_repository.dart';
import 'package:smart_wrong_notebook/src/data/repositories/settings_repository.dart';
import 'package:smart_wrong_notebook/src/data/services/answer_image_service.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/folder_repository.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/review_log_repository.dart';

/// 存储占用快照（数据管理页展示用）。
class StorageUsage {
  const StorageUsage({
    required this.questionCount,
    required this.imageBytes,
    required this.exportBytes,
    required this.backupBytes,
    required this.autoBackupCount,
    required this.lastAutoBackupAt,
  });

  final int questionCount;
  final int imageBytes;
  final int exportBytes;
  final int backupBytes;
  final int autoBackupCount;
  final DateTime? lastAutoBackupAt;
}

/// 自动备份与存储清理。
///
/// - 自动备份：默认每 7 天导出一份完整 zip 到 `Documents/backups/`，只保留最近 3 份；
/// - 导出清理：`Documents/exports/` 只保留最近 N 个文件，其余删掉；
/// - 占用统计：给数据管理页显示图片 / 导出 / 备份各占多少。
class BackupHousekeeping {
  BackupHousekeeping({
    required this.settingsRepository,
    required this.questionRepository,
    required this.reviewLogRepository,
    required this.answerImageService,
    this.folderRepository,
  });

  static const String autoBackupEnabledKey = 'auto_backup_enabled';
  static const String autoBackupLastAtKey = 'auto_backup_last_at';
  static const int autoBackupIntervalDays = 7;
  static const int autoBackupKeepCount = 1;
  static const int exportKeepCount = 3;

  final SettingsRepository settingsRepository;
  final QuestionRepository questionRepository;
  final ReviewLogRepository reviewLogRepository;
  final AnswerImageService answerImageService;
  final FolderRepository? folderRepository;

  Future<bool> isAutoBackupEnabled() async {
    final value = await settingsRepository.getString(autoBackupEnabledKey);
    return value != '0'; // 默认开启
  }

  Future<void> setAutoBackupEnabled(bool enabled) async {
    await settingsRepository.setString(autoBackupEnabledKey, enabled ? '1' : '0');
  }

  Future<DateTime?> lastAutoBackupAt() async {
    final raw = await settingsRepository.getString(autoBackupLastAtKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  /// 到期（或从未备份过）时自动导出，返回生成的文件；未到期返回 null。
  Future<File?> runIfDue() async {
    try {
      if (!await isAutoBackupEnabled()) return null;
      final last = await lastAutoBackupAt();
      if (last != null &&
          DateTime.now().difference(last).inDays < autoBackupIntervalDays) {
        return null;
      }
      return await runNow();
    } catch (_) {
      // 自动备份失败不能影响正常使用
      return null;
    }
  }

  /// 立即备份一份（手动或到期触发）。
  Future<File?> runNow() async {
    final questions = await questionRepository.listAll();
    if (questions.isEmpty) return null;
    final answerImages = await answerImageService.loadAll();
    final reviewLogs = await reviewLogRepository.listAll();
    final folders = folderRepository == null
        ? const <QuestionFolder>[]
        : await folderRepository!.listAll();
    final Directory dir = await backupsDirectory();
    final QuestionBackupExport export = await QuestionBackupService().export(
      questions: questions,
      answerImages: answerImages,
      reviewLogs: reviewLogs,
      folders: folders,
      outputDirectory: dir,
      fileNamePrefix: 'auto_backup_',
    );
    await settingsRepository.setString(
      autoBackupLastAtKey,
      DateTime.now().toIso8601String(),
    );
    await _rotateAutoBackups(dir);
    return export.file;
  }

  /// 按修改时间倒序列出自动备份文件（最新在前）。
  Future<List<File>> listAutoBackups() async {
    try {
      final Directory dir = await backupsDirectory();
      return dir
          .listSync()
          .whereType<File>()
          .where((File f) =>
              f.path.contains('auto_backup_') && f.path.endsWith('.zip'))
          .toList()
        ..sort((File a, File b) =>
            b.statSync().modified.compareTo(a.statSync().modified));
    } catch (_) {
      return const <File>[];
    }
  }

  /// 从备份 zip 恢复题目、图片、文件夹与复习记录（同 id 覆盖）。
  Future<QuestionBackupImport> restoreBackup(File file) {
    return QuestionBackupService().import(
      file,
      repository: questionRepository,
      answerImages: answerImageService,
      reviewLogs: reviewLogRepository,
      folders: folderRepository,
    );
  }

  Future<Directory> backupsDirectory() async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory dir = Directory('${docs.path}/backups');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> exportsDirectory() async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory dir = Directory('${docs.path}/exports');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _rotateAutoBackups(Directory dir) async {
    final List<File> files = dir
        .listSync()
        .whereType<File>()
        .where((File f) =>
            f.path.contains('auto_backup_') && f.path.endsWith('.zip'))
        .toList()
      ..sort((File a, File b) =>
          b.statSync().modified.compareTo(a.statSync().modified));
    for (final File file in files.skip(autoBackupKeepCount)) {
      try {
        file.deleteSync();
      } catch (_) {}
    }
  }

  /// 清理导出目录，只保留最近 [keep] 个文件，返回删除的文件数。
  Future<int> cleanupExports({int keep = exportKeepCount}) async {
    final Directory dir = await exportsDirectory();
    final List<File> files = dir.listSync().whereType<File>().toList()
      ..sort((File a, File b) =>
          b.statSync().modified.compareTo(a.statSync().modified));
    int removed = 0;
    for (final File file in files.skip(keep)) {
      try {
        file.deleteSync();
        removed++;
      } catch (_) {}
    }
    return removed;
  }

  Future<StorageUsage> storageUsage() async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final int questions = (await questionRepository.listAll()).length;

    int dirBytes(String path) {
      final Directory dir = Directory(path);
      if (!dir.existsSync()) return 0;
      int total = 0;
      for (final FileSystemEntity entity in dir.listSync(recursive: true)) {
        if (entity is File) {
          try {
            total += entity.lengthSync();
          } catch (_) {}
        }
      }
      return total;
    }

    final Directory backupDir = Directory('${docs.path}/backups');
    final List<File> autoBackups = backupDir.existsSync()
        ? backupDir
            .listSync()
            .whereType<File>()
            .where((File f) =>
                f.path.contains('auto_backup_') && f.path.endsWith('.zip'))
            .toList()
        : <File>[];

    return StorageUsage(
      questionCount: questions,
      imageBytes: dirBytes('${docs.path}/wrong_question_images'),
      exportBytes: dirBytes('${docs.path}/exports'),
      backupBytes: dirBytes(backupDir.path),
      autoBackupCount: autoBackups.length,
      lastAutoBackupAt: await lastAutoBackupAt(),
    );
  }
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}
