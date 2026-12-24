import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wrong_notebook/src/data/local/app_database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// 模拟「老版本升级到当前版本」的数据库迁移。
///
/// 目的：确认老用户的错题、解析结果、文件夹、复习记录、标签等**一条都不丢**，
/// 且原来误存在 corrected_text 里的题号会正确搬到 source_note。
///
/// 做法：用当前 schema 建库并塞数据 → 用原生 sqlite 删掉高版本才有的列、
/// 把 user_version 退回老版本号 → 重新打开触发真实的 onUpgrade
/// → 断言数据完整性。删列这一步很关键：否则 addColumn 不会真的执行，
/// 测试就成了走过场。
void main() {
  late Directory tempDir;
  late File dbFile;
  final DateTime now = DateTime(2026, 10, 16, 10, 30);

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('db_migration_');
    dbFile = File('${tempDir.path}/migrate.db');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {
        // 文件句柄偶尔还没释放，测试不以清理失败为准
      }
    }
  });

  /// 用当前版本建库并写入一批「老用户典型数据」。
  Future<void> seed() async {
    final AppDatabase db = AppDatabase.forTesting(NativeDatabase(dbFile));
    await db.customStatement('SELECT 1'); // 触发建表

    // 老版本里「题号」存在 corrected_text，source_note 是空的
    await db.into(db.questionRecords).insert(
          QuestionRecordsCompanion.insert(
            id: 'q_old_note',
            subject: 'math',
            originalText: '',
            correctedText: 'A1.1',
            masteryLevel: 'reviewing',
            contentStatus: 'ready',
            folderId: const Value<String>('f1'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.questionRecords).insert(
          QuestionRecordsCompanion.insert(
            id: 'q_long',
            subject: 'math',
            originalText: '',
            correctedText: '求函数 f(x)=x^2 在区间 [0,1] 上的最大值。',
            masteryLevel: 'newQuestion',
            contentStatus: 'ready',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.questionRecords).insert(
          QuestionRecordsCompanion.insert(
            id: 'q_has_note',
            subject: 'physics',
            originalText: '',
            correctedText: '题干文字',
            sourceNote: const Value<String>('B2.3'),
            masteryLevel: 'mastered',
            contentStatus: 'ready',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.folders).insert(
          FoldersCompanion.insert(
            id: 'f1',
            name: '第一讲',
            createdAt: now,
            subjectName: const Value<String>('math'),
          ),
        );
    await db.into(db.reviewLogEntries).insert(
          ReviewLogEntriesCompanion.insert(
            id: 'r1',
            questionId: 'q_old_note',
            reviewedAt: now,
            result: 'familiar',
          ),
        );
    await db.into(db.settingsEntries).insert(
          SettingsEntriesCompanion.insert(
            key: 'theme_mode',
            value: 'dark',
            updatedAt: now,
          ),
        );
    await db.close();
  }

  /// 把库退回老版本：删掉高版本新增的列，再改 user_version。
  void downgrade({
    required int version,
    List<String> droppedColumns = const <String>[],
  }) {
    final sqlite.Database raw = sqlite.sqlite3.open(dbFile.path);
    for (final String column in droppedColumns) {
      final int dot = column.indexOf('.');
      final String table = column.substring(0, dot);
      final String name = column.substring(dot + 1);
      raw.execute('ALTER TABLE $table DROP COLUMN $name;');
    }
    // 老库里 source_note 是空的（题号只在 corrected_text 里）
    if (!droppedColumns.contains('question_records.source_note')) {
      raw.execute(
          "UPDATE question_records SET source_note = '' WHERE id = 'q_old_note'");
    }
    raw.execute('PRAGMA user_version = $version;');
    raw.dispose();
  }

  /// 升级后共用的完整性断言。
  ///
  /// [expectedHasNote] 因版本而异：v12 起就有 source_note 列，用户填的值
  /// 必须原样保留；v11 及更早根本没有这一列，只能由 v13 从 corrected_text
  /// 回填，所以拿到的是当时那行文字。
  Future<void> expectDataIntact(
    AppDatabase migrated, {
    required int version,
    required String expectedHasNote,
  }) async {
    final List<QuestionRecord> rows =
        await migrated.select(migrated.questionRecords).get();
    expect(rows.length, 3, reason: '三道题都要在');

    final QuestionRecord oldNote =
        rows.firstWhere((QuestionRecord r) => r.id == 'q_old_note');
    expect(oldNote.sourceNote, 'A1.1', reason: '老题号要搬进 source_note');
    expect(oldNote.subject, 'math');
    expect(oldNote.masteryLevel, 'reviewing', reason: '掌握度不能被覆盖');

    final QuestionRecord longText =
        rows.firstWhere((QuestionRecord r) => r.id == 'q_long');
    expect(longText.sourceNote, isEmpty,
        reason: '完整题干不应被当成题号搬进 source_note');
    expect(longText.correctedText, contains('最大值'), reason: '题干原文不能动');

    final QuestionRecord hasNote =
        rows.firstWhere((QuestionRecord r) => r.id == 'q_has_note');
    expect(hasNote.sourceNote, expectedHasNote,
        reason: version >= 12 ? '已有出处不能被覆盖' : '老库没有该列，只能由回填决定');

    final List<Folder> folders = await migrated.select(migrated.folders).get();
    expect(folders.length, 1, reason: '文件夹不能丢');
    expect(folders.first.name, '第一讲');
    expect(folders.first.subjectName, 'math', reason: '文件夹科目不能丢');

    final List<ReviewLogEntry> logs =
        await migrated.select(migrated.reviewLogEntries).get();
    expect(logs.length, 1, reason: '复习记录不能丢');

    final List<SettingsEntry> settings =
        await migrated.select(migrated.settingsEntries).get();
    expect(settings.length, 1, reason: '设置不能丢');
    expect(settings.first.value, 'dark');

    expect(version, lessThanOrEqualTo(migrated.schemaVersion));
  }

  test('从 2.4.4（v12）升级：数据一条不丢，题号回填 source_note', () async {
    await seed();
    // v12 已经有 source_note 列，只是老数据里没填（题号留在 corrected_text）
    downgrade(version: 12);

    final AppDatabase migrated = AppDatabase.forTesting(NativeDatabase(dbFile));
    addTearDown(migrated.close);
    await migrated.customStatement('SELECT 1'); // 触发 onUpgrade

    await expectDataIntact(migrated, version: 12, expectedHasNote: 'B2.3');
  });

  test('从更早版本（v10，没有 source_note / 文件夹层级）升级：数据一条不丢',
      () async {
    await seed();
    downgrade(
      version: 10,
      droppedColumns: <String>[
        'question_records.source_note',
        'folders.parent_id',
        'folders.subject_name',
      ],
    );

    final AppDatabase migrated = AppDatabase.forTesting(NativeDatabase(dbFile));
    addTearDown(migrated.close);
    await migrated.customStatement('SELECT 1');

    // v11 及更早没有 source_note 列，'题干文字' 只能由 v13 回填得到
    await expectDataIntact(
      migrated,
      version: 10,
      expectedHasNote: '题干文字',
    );
  });
}