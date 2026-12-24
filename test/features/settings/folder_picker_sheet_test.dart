import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/data/repositories/question_repository.dart';
import 'package:smart_wrong_notebook/src/domain/models/content_status.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/domain/repositories/folder_repository.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/folder_picker_sheet.dart';

void main() {
  testWidgets('folder picker shows grouped tree and returns picked folder',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2328, 1120);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final InMemoryQuestionRepository questionRepo = InMemoryQuestionRepository();
    final InMemoryFolderRepository folderRepo = InMemoryFolderRepository();
    await folderRepo.save(QuestionFolder(
      id: 'f1',
      name: '第一讲',
      createdAt: DateTime(2026, 9, 1),
      sortOrder: 0,
      parentId: null,
      subjectName: Subject.math.name,
    ));
    await folderRepo.save(QuestionFolder(
      id: 'f2',
      name: '第二讲',
      createdAt: DateTime(2026, 9, 2),
      sortOrder: 1,
      parentId: 'f1',
      subjectName: Subject.math.name,
    ));
    await questionRepo.saveDraft(
      QuestionRecord.draft(
        id: 'q1',
        imagePath: '/tmp/none.jpg',
        subject: Subject.math,
        recognizedText: '数学题',
      ).copyWith(contentStatus: ContentStatus.ready, folderId: 'f2'),
    );

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        questionRepositoryProvider.overrideWithValue(questionRepo),
        folderRepositoryProvider.overrideWithValue(folderRepo),
      ],
    );
    addTearDown(container.dispose);
    // 预热列表 provider，让选择器拿到数据
    await container.read(questionListProvider.future);
    await container.read(folderListProvider.future);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: _PickerHost()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    expect(find.text('移动「第二讲」到'), findsOneWidget);
    // 右上角「新建文件夹」已去掉，新建只走长按与行内「+」
    expect(find.text('新建文件夹'), findsNothing);
    expect(find.text('未分类'), findsOneWidget);
    expect(find.text('数学'), findsOneWidget);
    // 默认展开：能看到「第一讲」和它的子文件夹「第二讲」
    expect(find.text('第一讲'), findsOneWidget);
    expect(find.text('第二讲'), findsOneWidget);
    // 树形列表里显示题目数量
    expect(find.text('1 题'), findsWidgets);

    // 点一下只选中，不直接确认
    expect(find.text('先点选一个位置，再确认'), findsOneWidget);
    await tester.tap(find.text('第一讲'));
    await tester.pumpAndSettle();

    expect(find.text('移动「第二讲」到'), findsOneWidget);
    expect(find.text('PICKED: f1 / 数学'), findsNothing);
    expect(find.text('确认移动到「第一讲」'), findsOneWidget);

    await tester.tap(find.text('确认移动到「第一讲」'));
    await tester.pumpAndSettle();

    expect(find.text('移动「第二讲」到'), findsNothing);
    expect(find.text('PICKED: f1 / 数学'), findsOneWidget);
  });

  testWidgets('folder picker marks current folder', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2328, 1120);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final InMemoryFolderRepository folderRepo = InMemoryFolderRepository();
    await folderRepo.save(QuestionFolder(
      id: 'f1',
      name: '第一讲',
      createdAt: DateTime(2026, 9, 1),
      sortOrder: 0,
      parentId: null,
      subjectName: Subject.math.name,
    ));
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        questionRepositoryProvider.overrideWithValue(InMemoryQuestionRepository()),
        folderRepositoryProvider.overrideWithValue(folderRepo),
      ],
    );
    addTearDown(container.dispose);
    await container.read(questionListProvider.future);
    await container.read(folderListProvider.future);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: _PickerHost(currentFolderId: 'f1')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    expect(find.text('当前'), findsOneWidget);
    // 当前文件夹只是标记，不会被预先当成已选目标
    expect(find.text('先点选一个位置，再确认'), findsOneWidget);

    // 选科目后确认：返回只归到科目的结果
    await tester.tap(find.text('数学'));
    await tester.pumpAndSettle();
    expect(find.text('确认移动到「数学」'), findsOneWidget);
    await tester.tap(find.text('确认移动到「数学」'));
    await tester.pumpAndSettle();
    expect(find.text('PICKED: null / 数学'), findsOneWidget);
  });

  testWidgets('long press subject is still the create-folder entry',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2328, 1120);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final InMemoryFolderRepository folderRepo = InMemoryFolderRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        questionRepositoryProvider
            .overrideWithValue(InMemoryQuestionRepository()),
        folderRepositoryProvider.overrideWithValue(folderRepo),
      ],
    );
    addTearDown(container.dispose);
    await container.read(questionListProvider.future);
    await container.read(folderListProvider.future);

    // 长按菜单用了 BackButtonListener，需要 Router 环境（与真实 App 一致）
    final GoRouter router = GoRouter(
      initialLocation: '/',
      routes: <RouteBase>[
        GoRoute(path: '/', builder: (_, __) => const _PickerHost()),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    expect(find.text('新建文件夹'), findsNothing);
    await tester.longPress(find.text('数学'));
    await tester.pumpAndSettle();
    expect(find.text('在「数学」下新建文件夹'), findsOneWidget);

    // 点菜单外空白关闭菜单，弹层还在
    await tester.tapAt(const Offset(40, 40));
    await tester.pumpAndSettle();
    expect(find.text('在「数学」下新建文件夹'), findsNothing);
    expect(find.text('移动「第二讲」到'), findsOneWidget);
  });
}

class _PickerHost extends ConsumerStatefulWidget {
  const _PickerHost({this.currentFolderId});

  final String? currentFolderId;

  @override
  ConsumerState<_PickerHost> createState() => _PickerHostState();
}

class _PickerHostState extends ConsumerState<_PickerHost> {
  String _label = 'NONE';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            FilledButton(
              onPressed: () async {
                final FolderPickResult? result = await showFolderPickerSheet(
                  context,
                  ref,
                  title: '移动「第二讲」到',
                  currentFolderId: widget.currentFolderId ?? '__none__',
                );
                if (!mounted || result == null) return;
                setState(() => _label =
                    'PICKED: ${result.folderId} / ${result.subject?.label ?? '无'}');
              },
              child: const Text('OPEN'),
            ),
            Text(_label),
          ],
        ),
      ),
    );
  }
}
