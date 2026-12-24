import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/question_folder.dart';
import '../../domain/models/question_record.dart';
import '../../domain/models/review_log.dart';
import '../../domain/repositories/folder_repository.dart';
import '../../domain/repositories/review_log_repository.dart';
import '../repositories/question_repository.dart';
import '../services/answer_image_service.dart';
import 'image_storage_service.dart';

/// 导出结果：文件 + 各类资源的数量，便于在提示里说清楚打包了什么。
class QuestionBackupExport {
  const QuestionBackupExport({
    required this.file,
    required this.questionCount,
    required this.questionImageCount,
    required this.answerImageCount,
    required this.reviewLogCount,
  });

  final File file;
  final int questionCount;
  final int questionImageCount;
  final int answerImageCount;
  final int reviewLogCount;
}

/// 导入结果：新增 / 覆盖的题目数，以及恢复出来的图片数。
class QuestionBackupImport {
  const QuestionBackupImport({
    required this.added,
    required this.updated,
    required this.questionImageCount,
    required this.answerImageCount,
    required this.reviewLogCount,
    this.folderCount = 0,
  });

  final int added;
  final int updated;
  final int questionImageCount;
  final int answerImageCount;
  final int reviewLogCount;
  final int folderCount;

  int get total => added + updated;

  String get summary {
    final StringBuffer buffer = StringBuffer('导入 $total 道错题');
    if (updated > 0) buffer.write('（其中 $updated 道为覆盖）');
    buffer.write('，恢复题面图 $questionImageCount 张、答案图 $answerImageCount 张');
    if (folderCount > 0) buffer.write('、文件夹 $folderCount 个');
    if (reviewLogCount > 0) buffer.write('、复习记录 $reviewLogCount 条');
    return buffer.toString();
  }
}

/// 题库备份：把「题目记录 + 题面图 + 答案图 + 复习记录」打成一个 zip。
///
/// 包内结构：
/// ```
/// manifest.json              格式标记、导出时间、数量
/// questions.json             题目记录数组（imagePath / answerImagePath 为包内相对路径）
/// review_logs.json           复习记录（掌握状态的唯一来源，丢了掌握状态就回不来）
/// images/q_<questionId>.<ext> 题面图
/// images/a_<questionId>.<ext> 答案图
/// ```
///
/// 之所以不把图片 base64 塞进 JSON：一张 500KB 的图 base64 后约 670KB，
/// 几百道题会撑出上百 MB 的 JSON，解析和分享都会很难受。
class QuestionBackupService {
  QuestionBackupService({
    Directory? imagesDirectory,
    Uuid? uuid,
  })  : _imagesDirectoryOverride = imagesDirectory,
        _uuid = uuid ?? const Uuid();

  static const String formatTag = 'wrong-notebook-backup';
  static const int formatVersion = 1;

  static const String _questionsEntry = 'questions.json';
  static const String _manifestEntry = 'manifest.json';
  static const String _reviewLogsEntry = 'review_logs.json';
  static const String _foldersEntry = 'folders.json';
  static const String _imageDir = 'images';

  final Directory? _imagesDirectoryOverride;
  final Uuid _uuid;

  Future<Directory> _imagesDirectory() async {
    final Directory dir =
        _imagesDirectoryOverride ?? await ImageStorageService.resolveImagesDirectory();
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 打包导出。找不到图片文件的题目照样导出记录，只是 `imagePath` 置空。
  Future<QuestionBackupExport> export({
    required List<QuestionRecord> questions,
    required Map<String, String> answerImages,
    List<ReviewLog> reviewLogs = const <ReviewLog>[],
    List<QuestionFolder> folders = const <QuestionFolder>[],
    Directory? outputDirectory,
    String fileNamePrefix = 'wrong_notebook_',
  }) async {
    final Archive archive = Archive();
    final Set<String> addedEntries = <String>{};
    final List<Map<String, dynamic>> payload = <Map<String, dynamic>>[];
    int questionImageCount = 0;
    int answerImageCount = 0;

    for (final QuestionRecord question in questions) {
      final Map<String, dynamic> json =
          Map<String, dynamic>.from(question.toJson());

      final String? questionImage = await _appendImage(
        archive,
        addedEntries: addedEntries,
        sourcePath: question.imagePath,
        baseName: 'q_${question.id}',
      );
      json['imagePath'] = questionImage ?? '';
      if (questionImage != null) questionImageCount++;

      final String? answerImage = await _appendImage(
        archive,
        addedEntries: addedEntries,
        sourcePath: answerImages[question.id],
        baseName: 'a_${question.id}',
      );
      json['answerImagePath'] = answerImage;
      if (answerImage != null) answerImageCount++;

      payload.add(json);
    }

    archive.addFile(ArchiveFile.string(
      _questionsEntry,
      const JsonEncoder.withIndent('  ').convert(payload),
    ));
    if (reviewLogs.isNotEmpty) {
      archive.addFile(ArchiveFile.string(
        _reviewLogsEntry,
        const JsonEncoder.withIndent('  ')
            .convert(reviewLogs.map((ReviewLog log) => log.toJson()).toList()),
      ));
    }
    if (folders.isNotEmpty) {
      archive.addFile(ArchiveFile.string(
        _foldersEntry,
        const JsonEncoder.withIndent('  ')
            .convert(folders.map((QuestionFolder f) => f.toJson()).toList()),
      ));
    }
    archive.addFile(ArchiveFile.string(
      _manifestEntry,
      const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
        'format': formatTag,
        'version': formatVersion,
        'exportedAt': DateTime.now().toIso8601String(),
        'questionCount': questions.length,
        'questionImageCount': questionImageCount,
        'answerImageCount': answerImageCount,
        'reviewLogCount': reviewLogs.length,
        'folderCount': folders.length,
      }),
    ));

    final List<int> bytes = ZipEncoder().encode(archive);

    final Directory outDir = outputDirectory ??
        Directory('${(await getApplicationDocumentsDirectory()).path}/exports');
    if (!outDir.existsSync()) {
      await outDir.create(recursive: true);
    }
    final File file = File('${outDir.path}/${_fileName(fileNamePrefix)}');
    await file.writeAsBytes(bytes, flush: true);

    return QuestionBackupExport(
      file: file,
      questionCount: questions.length,
      questionImageCount: questionImageCount,
      answerImageCount: answerImageCount,
      reviewLogCount: reviewLogs.length,
    );
  }

  /// 导入备份。zip 走完整恢复（含图片和复习记录），旧版纯 JSON 仍然兼容。
  Future<QuestionBackupImport> import(
    File file, {
    required QuestionRepository repository,
    required AnswerImageService answerImages,
    ReviewLogRepository? reviewLogs,
    FolderRepository? folders,
  }) async {
    final List<int> bytes = await file.readAsBytes();
    if (_isZip(file.path, bytes)) {
      return _importZip(
        bytes,
        repository: repository,
        answerImages: answerImages,
        reviewLogs: reviewLogs,
        folders: folders,
      );
    }
    return _importLegacyJson(
      bytes,
      repository: repository,
      answerImages: answerImages,
    );
  }

  Future<QuestionBackupImport> _importZip(
    List<int> bytes, {
    required QuestionRepository repository,
    required AnswerImageService answerImages,
    ReviewLogRepository? reviewLogs,
    FolderRepository? folders,
  }) async {
    final Archive archive = ZipDecoder().decodeBytes(bytes);
    final ArchiveFile? entry = archive.find(_questionsEntry);
    if (entry == null) {
      throw const FormatException('备份包不完整：缺少 questions.json');
    }

    final Object? decoded = jsonDecode(utf8.decode(entry.content));
    if (decoded is! List) {
      throw const FormatException('备份包的 questions.json 格式不正确');
    }

    final Directory imagesDir = await _imagesDirectory();
    final Map<String, QuestionRecord> existingById = <String, QuestionRecord>{
      for (final QuestionRecord q in await repository.listAll()) q.id: q,
    };
    final Set<String> existingIds = existingById.keys.toSet();
    final Map<String, String> answerMap =
        Map<String, String>.from(await answerImages.loadAll());

    int added = 0;
    int updated = 0;
    int questionImageCount = 0;
    int answerImageCount = 0;

    for (final Object? item in decoded) {
      if (item is! Map) continue;
      final Map<String, dynamic> map = Map<String, dynamic>.from(item);
      final String id = (map['id'] as String?)?.trim() ?? '';
      if (id.isEmpty) continue;

      final String? oldQuestionImage = existingById[id]?.imagePath;
      final String? oldAnswerImage = answerMap[id];

      final String? questionImage = await _restoreImage(
        archive,
        map['imagePath'],
        imagesDir,
        'q_$id',
      );
      map['imagePath'] = questionImage ?? '';
      if (questionImage != null) questionImageCount++;

      final String? answerImage = await _restoreImage(
        archive,
        map['answerImagePath'],
        imagesDir,
        'a_$id',
      );
      map.remove('answerImagePath');
      if (answerImage != null) {
        answerMap[id] = answerImage;
        answerImageCount++;
      }

      await repository.saveDraft(QuestionRecord.fromJson(map));
      if (existingIds.contains(id)) {
        updated++;
      } else {
        added++;
      }

      // 覆盖旧记录后，把被替换下来的旧图删掉，避免重复导入堆积孤儿文件
      if (oldQuestionImage != null &&
          oldQuestionImage.isNotEmpty &&
          oldQuestionImage != questionImage) {
        await _deleteQuietly(oldQuestionImage, keepDir: imagesDir.path);
      }
      if (oldAnswerImage != null && oldAnswerImage != answerImage) {
        await _deleteQuietly(oldAnswerImage, keepDir: imagesDir.path);
      }
    }

    if (answerMap.isNotEmpty) {
      await answerImages.saveAll(answerMap);
    }

    final int restoredLogs = await _restoreReviewLogs(archive, reviewLogs);
    final int restoredFolders = await _restoreFolders(archive, folders);

    return QuestionBackupImport(
      added: added,
      updated: updated,
      questionImageCount: questionImageCount,
      answerImageCount: answerImageCount,
      reviewLogCount: restoredLogs,
      folderCount: restoredFolders,
    );
  }

  /// 文件夹按 id 覆盖写入，保证题目里的 folderId 能重新挂上。
  Future<int> _restoreFolders(
    Archive archive,
    FolderRepository? repository,
  ) async {
    if (repository == null) return 0;
    final ArchiveFile? entry = archive.find(_foldersEntry);
    if (entry == null) return 0;
    final Object? decoded = jsonDecode(utf8.decode(entry.content));
    if (decoded is! List) return 0;
    final Set<String> existing =
        (await repository.listAll()).map((QuestionFolder f) => f.id).toSet();
    int restored = 0;
    for (final Object? item in decoded) {
      if (item is! Map) continue;
      final QuestionFolder folder =
          QuestionFolder.fromJson(Map<String, dynamic>.from(item));
      if (folder.id.isEmpty || folder.name.isEmpty) continue;
      try {
        await repository.save(folder);
        if (!existing.contains(folder.id)) restored++;
      } catch (_) {
        // 单个文件夹损坏不影响整体导入
      }
    }
    return restored;
  }

  /// 复习记录按 id 去重后写入，重复导入不会把记录翻倍。
  Future<int> _restoreReviewLogs(
    Archive archive,
    ReviewLogRepository? repository,
  ) async {
    if (repository == null) return 0;
    final ArchiveFile? entry = archive.find(_reviewLogsEntry);
    if (entry == null) return 0;

    final Object? decoded = jsonDecode(utf8.decode(entry.content));
    if (decoded is! List) return 0;

    final Set<String> existingIds =
        (await repository.listAll()).map((ReviewLog log) => log.id).toSet();
    int restored = 0;
    for (final Object? item in decoded) {
      if (item is! Map) continue;
      final Map<String, dynamic> map = Map<String, dynamic>.from(item);
      final String id = (map['id'] as String?)?.trim() ?? '';
      if (id.isEmpty || existingIds.contains(id)) continue;
      try {
        await repository.insert(ReviewLog.fromJson(map));
        existingIds.add(id);
        restored++;
      } catch (_) {
        // 单条记录损坏不应中断整次恢复
      }
    }
    return restored;
  }

  Future<QuestionBackupImport> _importLegacyJson(
    List<int> bytes, {
    required QuestionRepository repository,
    required AnswerImageService answerImages,
  }) async {
    final Object? decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! List) {
      throw const FormatException('JSON 根节点应为数组');
    }

    final Set<String> existingIds =
        (await repository.listAll()).map((QuestionRecord q) => q.id).toSet();
    final Map<String, String> answerMap =
        Map<String, String>.from(await answerImages.loadAll());

    int added = 0;
    int updated = 0;
    int questionImageCount = 0;
    int answerImageCount = 0;

    for (final Object? item in decoded) {
      if (item is! Map) continue;
      final Map<String, dynamic> map = Map<String, dynamic>.from(item);
      final String id = (map['id'] as String?)?.trim() ?? '';
      if (id.isEmpty) continue;

      // 旧版导出的是设备上的绝对路径，重装后必然失效，这里做一次存在性校验。
      final String imagePath = (map['imagePath'] as String?) ?? '';
      if (imagePath.isNotEmpty && File(imagePath).existsSync()) {
        questionImageCount++;
      } else {
        map['imagePath'] = '';
      }

      final String answerPath = (map['answerImagePath'] as String?) ?? '';
      if (answerPath.isNotEmpty && File(answerPath).existsSync()) {
        answerMap[id] = answerPath;
        answerImageCount++;
      }
      map.remove('answerImagePath');

      await repository.saveDraft(QuestionRecord.fromJson(map));
      if (existingIds.contains(id)) {
        updated++;
      } else {
        added++;
      }
    }

    if (answerMap.isNotEmpty) {
      await answerImages.saveAll(answerMap);
    }

    return QuestionBackupImport(
      added: added,
      updated: updated,
      questionImageCount: questionImageCount,
      answerImageCount: answerImageCount,
      reviewLogCount: 0,
    );
  }

  /// 删除被覆盖下来的旧图片；只允许删应用图片目录内的文件，防止误删。
  Future<void> _deleteQuietly(String path, {String? keepDir}) async {
    try {
      if (keepDir != null && !path.startsWith(keepDir)) return;
      final File file = File(path);
      if (file.existsSync()) await file.delete();
    } catch (_) {}
  }

  /// 把源图写进包内，返回包内相对路径；文件不存在或为空则返回 null。
  Future<String?> _appendImage(
    Archive archive, {
    required Set<String> addedEntries,
    required String? sourcePath,
    required String baseName,
  }) async {
    if (sourcePath == null || sourcePath.isEmpty) return null;
    final File source = File(sourcePath);
    if (!source.existsSync()) return null;

    final List<int> data = await source.readAsBytes();
    if (data.isEmpty) return null;

    final String entryName = '$_imageDir/$baseName${_extension(sourcePath)}';
    if (!addedEntries.add(entryName)) return entryName;

    archive.addFile(ArchiveFile.noCompress(entryName, data.length, data));
    return entryName;
  }

  /// 从包里解出图片，落到本地图片目录，返回本地绝对路径。
  Future<String?> _restoreImage(
    Archive archive,
    Object? entryName,
    Directory imagesDir,
    String baseName,
  ) async {
    if (entryName is! String || entryName.isEmpty) return null;
    final ArchiveFile? entry = archive.find(entryName);
    if (entry == null) return null;

    final List<int> data = entry.content;
    if (data.isEmpty) return null;

    final File target = File(
      '${imagesDir.path}/${_uuid.v4()}${_extension(entryName)}',
    );
    await target.writeAsBytes(data, flush: true);
    return target.path;
  }

  bool _isZip(String path, List<int> bytes) {
    if (path.toLowerCase().endsWith('.zip')) return true;
    // PK\x03\x04
    return bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        bytes[2] == 0x03 &&
        bytes[3] == 0x04;
  }

  String _extension(String path) {
    final int dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return '.jpg';
    final String ext = path.substring(dot).toLowerCase();
    return ext.length > 6 ? '.jpg' : ext;
  }

  String _fileName(String prefix) {
    final DateTime now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '$prefix${now.year}${two(now.month)}${two(now.day)}'
        '_${two(now.hour)}${two(now.minute)}${two(now.second)}.zip';
  }
}
