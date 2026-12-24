import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_wrong_notebook/src/data/files/question_backup_service.dart';
import 'package:smart_wrong_notebook/src/data/repositories/question_repository.dart';
import 'package:smart_wrong_notebook/src/data/services/answer_image_service.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';
import 'package:smart_wrong_notebook/src/domain/models/review_log.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/folder_repository.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/review_log_repository.dart';

QuestionRecord _question(String id, String imagePath) {
  final DateTime now = DateTime(2026, 10, 17);
  return QuestionRecord(
    id: id,
    imagePath: imagePath,
    subject: Subject.math,
    extractedQuestionText: '求 $id 的导数',
    normalizedQuestionText: '求 $id 的导数',
    contentFormat: QuestionContentFormat.plain,
    tags: const <String>['函数'],
    createdAt: now,
    updatedAt: now,
    lastReviewedAt: null,
    reviewCount: 2,
    isFavorite: true,
    contentStatus: ContentStatus.ready,
    masteryLevel: MasteryLevel.mastered,
    analysisResult: null,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory workDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    workDir = await Directory.systemTemp.createTemp('backup_test_');
  });

  tearDown(() async {
    if (workDir.existsSync()) {
      await workDir.delete(recursive: true);
    }
  });

  Future<File> writeImage(String name, List<int> bytes) async {
    final File file = File('${workDir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  test('导出再导入后，题目、题面图、答案图、复习记录都能恢复', () async {
    final File questionImage = await writeImage('q1.jpg', <int>[1, 2, 3, 4]);
    final File answerImage = await writeImage('a1.jpg', <int>[9, 8, 7]);

    final QuestionBackupService service = QuestionBackupService(
      imagesDirectory: Directory('${workDir.path}/images'),
    );
    final QuestionBackupExport exported = await service.export(
      questions: <QuestionRecord>[
        _question('q-1', questionImage.path),
        _question('q-2', ''), // 没有题面图也要能导出
      ],
      answerImages: <String, String>{'q-1': answerImage.path},
      reviewLogs: <ReviewLog>[
        ReviewLog(
          id: 'log-1',
          questionRecordId: 'q-1',
          reviewedAt: DateTime(2026, 10, 16),
          result: ReviewResult.familiar,
        ),
      ],
      outputDirectory: Directory('${workDir.path}/out'),
    );

    expect(exported.file.existsSync(), isTrue);
    expect(exported.questionCount, 2);
    expect(exported.questionImageCount, 1);
    expect(exported.answerImageCount, 1);
    expect(exported.reviewLogCount, 1);

    // 模拟「重装后再导入」：目标图片目录是空的，原图路径已失效
    final Directory restoredImages = Directory('${workDir.path}/restored');
    await restoredImages.create(recursive: true);
    final InMemoryQuestionRepository repository = InMemoryQuestionRepository();
    final InMemoryReviewLogRepository reviewLogs =
        InMemoryReviewLogRepository();
    final AnswerImageService answerImages = AnswerImageService();

    final QuestionBackupImport imported = await QuestionBackupService(
      imagesDirectory: restoredImages,
    ).import(
      exported.file,
      repository: repository,
      answerImages: answerImages,
      reviewLogs: reviewLogs,
    );

    expect(imported.added, 2);
    expect(imported.updated, 0);
    expect(imported.questionImageCount, 1);
    expect(imported.answerImageCount, 1);
    expect(imported.reviewLogCount, 1);

    final List<QuestionRecord> records = await repository.listAll();
    expect(records, hasLength(2));

    final QuestionRecord first =
        records.firstWhere((QuestionRecord q) => q.id == 'q-1');
    expect(first.imagePath, startsWith(restoredImages.path));
    expect(File(first.imagePath).readAsBytesSync(), <int>[1, 2, 3, 4]);
    expect(first.extractedQuestionText, '求 q-1 的导数');
    expect(first.reviewCount, 2);
    expect(first.isFavorite, isTrue);

    final Map<String, String> restoredAnswer = await answerImages.loadAll();
    expect(restoredAnswer['q-1'], isNotNull);
    expect(File(restoredAnswer['q-1']!).readAsBytesSync(), <int>[9, 8, 7]);

    final List<ReviewLog> restoredLogs = await reviewLogs.listAll();
    expect(restoredLogs, hasLength(1));
    expect(restoredLogs.single.questionRecordId, 'q-1');
    expect(restoredLogs.single.result, ReviewResult.familiar);

    final QuestionRecord second =
        records.firstWhere((QuestionRecord q) => q.id == 'q-2');
    expect(second.imagePath, '');
  });

  test('重复导入同一份备份时按 id 覆盖，不产生重复题目', () async {
    final File questionImage = await writeImage('q1.jpg', <int>[1, 1, 1]);
    final QuestionBackupExport exported =
        await QuestionBackupService().export(
      questions: <QuestionRecord>[_question('q-1', questionImage.path)],
      answerImages: const <String, String>{},
      outputDirectory: Directory('${workDir.path}/out'),
    );

    final Directory restoredImages = Directory('${workDir.path}/restored');
    await restoredImages.create(recursive: true);
    final InMemoryQuestionRepository repository = InMemoryQuestionRepository();
    final QuestionBackupService service =
        QuestionBackupService(imagesDirectory: restoredImages);

    await service.import(
      exported.file,
      repository: repository,
      answerImages: AnswerImageService(),
    );
    final QuestionBackupImport second = await service.import(
      exported.file,
      repository: repository,
      answerImages: AnswerImageService(),
    );

    expect(second.added, 0);
    expect(second.updated, 1);
    expect(await repository.listAll(), hasLength(1));
  });

  test('备份包含树状文件夹，导入后题目的 folderId 能重新挂上', () async {
    final DateTime now = DateTime(2026, 10, 17);
    final QuestionFolder parent = QuestionFolder(
      id: 'f-1',
      name: '第一讲',
      createdAt: now,
      subjectName: 'math',
    );
    final QuestionFolder child = QuestionFolder(
      id: 'f-2',
      name: '例题',
      createdAt: now,
      parentId: 'f-1',
      subjectName: 'math',
    );

    final QuestionBackupExport exported = await QuestionBackupService().export(
      questions: <QuestionRecord>[
        _question('q-1', '').copyWith(folderId: 'f-2'),
      ],
      answerImages: const <String, String>{},
      folders: <QuestionFolder>[parent, child],
      outputDirectory: Directory('${workDir.path}/out'),
    );

    final InMemoryQuestionRepository repository = InMemoryQuestionRepository();
    final InMemoryFolderRepository folders = InMemoryFolderRepository();
    final QuestionBackupImport imported = await QuestionBackupService(
      imagesDirectory: Directory('${workDir.path}/restored'),
    ).import(
      exported.file,
      repository: repository,
      answerImages: AnswerImageService(),
      folders: folders,
    );

    expect(imported.folderCount, 2);
    final List<QuestionFolder> restored = await folders.listAll();
    expect(restored, hasLength(2));
    final QuestionFolder restoredChild =
        restored.firstWhere((QuestionFolder f) => f.id == 'f-2');
    expect(restoredChild.parentId, 'f-1');
    expect(restoredChild.subjectName, 'math');
    expect(restoredChild.name, '例题');
    expect((await repository.listAll()).single.folderId, 'f-2');
  });

  test('兼容旧版纯 JSON 导出，失效的图片路径会被清空', () async {
    final File legacy = File('${workDir.path}/legacy.json');
    await legacy.writeAsString(jsonEncode(<Map<String, dynamic>>[
      _question('q-1', '/data/user/0/gone/q1.jpg').toJson(),
    ]));

    final InMemoryQuestionRepository repository = InMemoryQuestionRepository();
    final QuestionBackupImport imported = await QuestionBackupService(
      imagesDirectory: Directory('${workDir.path}/restored'),
    ).import(
      legacy,
      repository: repository,
      answerImages: AnswerImageService(),
    );

    expect(imported.added, 1);
    expect(imported.questionImageCount, 0);
    final QuestionRecord record = (await repository.listAll()).single;
    expect(record.imagePath, '');
    expect(record.extractedQuestionText, '求 q-1 的导数');
  });
}
