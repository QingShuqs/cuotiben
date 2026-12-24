import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wrong_notebook/src/data/services/pdf_export_service.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/pdf_export_dialog.dart';

void main() {
  Future<Future<PdfExportOptions?>> openDialog(WidgetTester tester) async {
    tester.view.physicalSize = const Size(2328, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    Future<PdfExportOptions?>? pending;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => Center(
            child: TextButton(
              onPressed: () {
                pending = showPdfExportOptionsDialog(
                  context,
                  questionCount: 3,
                );
              },
              child: const Text('OPEN_DIALOG'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('OPEN_DIALOG'));
    await tester.pumpAndSettle();
    return pending!;
  }

  testWidgets('export dialog uses unified style and returns selected options',
      (WidgetTester tester) async {
    final Future<PdfExportOptions?> future = await openDialog(tester);

    expect(find.text('导出 PDF'), findsOneWidget);
    expect(find.text('共 3 道错题'), findsOneWidget);
    expect(find.text('模板'), findsOneWidget);
    expect(find.text('卡片'), findsOneWidget);
    expect(find.text('简约'), findsOneWidget);
    expect(find.text('练习卷'), findsOneWidget);
    expect(find.text('仅题目'), findsOneWidget);
    expect(find.text('仅答案'), findsOneWidget);
    expect(find.text('题目 + 答案'), findsOneWidget);
    expect(find.text('答案位置'), findsOneWidget);
    expect(find.text('跟随题目'), findsOneWidget);
    expect(find.text('统一放最后'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 选「简约」+「仅题目」→ 出现留作答区
    await tester.tap(find.text('简约'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('仅题目'));
    await tester.pumpAndSettle();
    expect(find.text('留作答区'), findsOneWidget);

    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();
    expect(find.text('导出 PDF'), findsNothing);

    final PdfExportOptions? options = await future;
    expect(options, isNotNull);
    expect(options!.style, PdfTemplateStyle.simple);
    expect(options.content, PdfContentMode.questionOnly);
    expect(options.answerSpace, isTrue);
  });

  testWidgets('default export keeps card style with answers at end',
      (WidgetTester tester) async {
    final Future<PdfExportOptions?> future = await openDialog(tester);
    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();
    final PdfExportOptions? options = await future;
    expect(options, isNotNull);
    expect(options!.style, PdfTemplateStyle.card);
    expect(options.content, PdfContentMode.questionAndAnswer);
    expect(options.answerLayout, PdfAnswerLayout.end);
  });

  testWidgets('exam template shows fixed content note; cancel returns null',
      (WidgetTester tester) async {
    final Future<PdfExportOptions?> future = await openDialog(tester);

    await tester.tap(find.text('练习卷'));
    await tester.pumpAndSettle();
    expect(find.text('练习卷模板固定为「仅题目 + 作答区」'), findsOneWidget);
    expect(find.text('留作答区'), findsNothing);
    expect(find.text('答案位置'), findsNothing);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    final PdfExportOptions? options = await future;
    expect(options, isNull);
    expect(find.text('导出 PDF'), findsNothing);
  });
}
