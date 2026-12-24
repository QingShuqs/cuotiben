import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:smart_wrong_notebook/src/domain/models/mastery_level.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/shared/utils/latex_utils.dart';

/// PDF 导出模板样式
enum PdfTemplateStyle {
  /// 简约：无边框，题号 + 内容 + 细分隔线，最紧凑，适合归档收藏
  simple,

  /// 卡片：每题一张带边框的卡片，含信息头/复习打卡/知识点/易错点，适合复习
  card,

  /// 练习卷：题号 + 题目 + 作答留白，适合打印重做
  exam,
}

extension PdfTemplateStyleLabel on PdfTemplateStyle {
  String get label => switch (this) {
        PdfTemplateStyle.simple => '简约',
        PdfTemplateStyle.card => '卡片',
        PdfTemplateStyle.exam => '练习卷',
      };

  String get description => switch (this) {
        PdfTemplateStyle.simple => '无边框紧凑排版，信息密度高',
        PdfTemplateStyle.card => '每题一张卡片，含打卡与题目',
        PdfTemplateStyle.exam => '题目 + 作答留白，打印后重做',
      };
}

/// 导出内容
enum PdfContentMode {
  /// 仅题目（可配合作答区）
  questionOnly,

  /// 仅答案（答案页，可单独打印）
  answerOnly,

  /// 题目 + 答案
  questionAndAnswer,
}

extension PdfContentModeLabel on PdfContentMode {
  String get label => switch (this) {
        PdfContentMode.questionOnly => '仅题目',
        PdfContentMode.answerOnly => '仅答案',
        PdfContentMode.questionAndAnswer => '题目 + 答案',
      };
}

/// 题目+答案时的答案位置
enum PdfAnswerLayout {
  /// 答案紧跟题目
  inline,

  /// 答案统一放在文档最后（参考答案页）
  end,
}

extension PdfAnswerLayoutLabel on PdfAnswerLayout {
  String get label => switch (this) {
        PdfAnswerLayout.inline => '跟随题目',
        PdfAnswerLayout.end => '统一放最后',
      };
}

/// 归一化一张图片（EXIF 方向烘焙 + 缩放 + 统一 JPEG 编码）。
///
/// 顶层函数，方便直接丢给 [compute] 在后台 isolate 执行；
/// 返回 null 表示文件不存在或解码失败。
Uint8List? _normalizeImageBytesSync(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  try {
    var decoded = img.decodeImage(file.readAsBytesSync());
    if (decoded == null) return null;
    decoded = img.bakeOrientation(decoded);
    const maxSide = 1600;
    if (decoded.width > maxSide || decoded.height > maxSide) {
      decoded = img.copyResize(
        decoded,
        width: decoded.width >= decoded.height ? maxSide : null,
        height: decoded.height > decoded.width ? maxSide : null,
        interpolation: img.Interpolation.average,
      );
    }
    return Uint8List.fromList(img.encodeJpg(decoded, quality: 86));
  } catch (_) {
    return null;
  }
}

/// 错题 PDF 模板化导出。
///
/// 三种模板（简约/卡片/练习卷）× 三种内容（仅题目/仅答案/题目+答案），
/// 「仅题目」可留作答区，「题目+答案」的答案可跟随题目或统一放文末。
/// 所有图片统一先烘焙 EXIF 方向、限定尺寸后再嵌入，观感一致。
class PdfExportService {
  PdfExportService({String? outputDirectory})
      : _outputDirectory = outputDirectory;

  /// 指定导出目录（测试用）；为 null 时使用应用文档目录
  final String? _outputDirectory;

  static const _fontAssetPath = 'assets/fonts/AppCJK.ttf';
  static const double _contentWidth = 515; // A4 宽度 - 左右边距
  static const double _questionImageMaxHeight = 250;
  static const double _answerImageMaxHeight = 200;

  pw.Font? _font;
  final Map<String, Uint8List> _imageCache = <String, Uint8List>{};

  Future<pw.Font> _loadFont() async {
    final cached = _font;
    if (cached != null) return cached;
    final data = await rootBundle.load(_fontAssetPath);
    final font = pw.Font.ttf(data);
    _font = font;
    return font;
  }

  /// 归一化图片：EXIF 方向烘焙 + 统一编码，避免横拍照片导出后转向、
  /// 以及尺寸失控。
  ///
  /// 导出前已经通过 [_warmImageCache] 在后台 isolate 里算好并塞进缓存，
  /// 这里命中缓存直接返回；未命中（例如单测直接调私有方法）才同步兜底。
  Uint8List? _normalizedImageBytes(String path) {
    final cached = _imageCache[path];
    if (cached != null) return cached;
    final bytes = _normalizeImageBytesSync(path);
    if (bytes != null) _imageCache[path] = bytes;
    return bytes;
  }

  /// 导出前把本次要用的图片丢到后台 isolate 逐张处理，避免主线程卡顿。
  Future<void> _warmImageCache(
    List<QuestionRecord> questions,
    Map<String, String> answerImages, {
    required bool includeAnswerImages,
  }) async {
    final paths = <String>{
      for (final q in questions)
        if (q.imagePath.isNotEmpty) q.imagePath,
      if (includeAnswerImages)
        for (final q in questions)
          if ((answerImages[q.id] ?? '').isNotEmpty) answerImages[q.id]!,
    };
    for (final path in paths) {
      if (_imageCache.containsKey(path)) continue;
      final bytes = await compute(_normalizeImageBytesSync, path);
      if (bytes != null) _imageCache[path] = bytes;
    }
  }

  /// 统一的题目/答案图片：等宽盒子内 contain，保证各题图片观感一致
  pw.Widget? _imageWidget(String path, {required double maxHeight}) {
    final bytes = _normalizedImageBytes(path);
    if (bytes == null) return null;
    return pw.Container(
      width: _contentWidth,
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Center(
        child: pw.ConstrainedBox(
          constraints: pw.BoxConstraints(
            maxWidth: _contentWidth,
            maxHeight: maxHeight,
          ),
          child: pw.Image(
            pw.MemoryImage(bytes),
            fit: pw.BoxFit.contain,
          ),
        ),
      ),
    );
  }

  /// 导出 [questions] 为 PDF，返回生成的文件路径。
  /// [answerImages] 为 questionId → 答案图路径（手写作答照片）。
  Future<String> exportQuestions(
    List<QuestionRecord> questions, {
    Map<String, String> answerImages = const <String, String>{},
    String title = '错题本',
    PdfTemplateStyle style = PdfTemplateStyle.card,
    PdfContentMode content = PdfContentMode.questionAndAnswer,
    bool answerSpace = false,
    PdfAnswerLayout answerLayout = PdfAnswerLayout.end,
  }) async {
    if (questions.isEmpty) {
      throw ArgumentError('没有可导出的错题');
    }
    _imageCache.clear();
    final font = await _loadFont();
    final bold = pw.Font.ttf(await rootBundle.load(_fontAssetPath));

    final doc = pw.Document(
      title: title,
      author: 'AI错题本',
      creator: 'AI错题本',
    );

    // 练习卷模板 = 仅题目 + 作答区
    final effectiveContent = style == PdfTemplateStyle.exam
        ? PdfContentMode.questionOnly
        : content;
    final effectiveAnswerSpace =
        style == PdfTemplateStyle.exam ? true : answerSpace;

    // 图片解码/编码比较重，先放后台 isolate 处理完再进同步的页面构建。
    await _warmImageCache(
      questions,
      answerImages,
      includeAnswerImages: effectiveContent != PdfContentMode.questionOnly,
    );

    const pageTheme = pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.symmetric(horizontal: 40, vertical: 36),
    );

    doc.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        footer: (context) => _buildFooter(context, font),
        build: (context) {
          final widgets = <pw.Widget>[
            _buildTitle(
              title,
              questions.length,
              font,
              bold,
              subtitle: _subtitleFor(effectiveContent, effectiveAnswerSpace,
                  answerLayout, style),
            ),
            pw.SizedBox(height: 10),
          ];

          switch (effectiveContent) {
            case PdfContentMode.questionOnly:
              for (var i = 0; i < questions.length; i++) {
                widgets.add(_questionBlock(
                  questions[i],
                  index: i + 1,
                  style: style,
                  font: font,
                  bold: bold,
                  withAnswerSpace: effectiveAnswerSpace,
                ));
                widgets.add(pw.SizedBox(
                    height:
                        style == PdfTemplateStyle.simple ? 10 : 14));
              }
            case PdfContentMode.answerOnly:
              for (var i = 0; i < questions.length; i++) {
                widgets.add(_answerBlock(
                  questions[i],
                  index: i + 1,
                  answerImagePath: answerImages[questions[i].id],
                  font: font,
                  bold: bold,
                  style: style,
                ));
                widgets.add(pw.SizedBox(height: 12));
              }
            case PdfContentMode.questionAndAnswer:
              final useInline = style == PdfTemplateStyle.card ||
                  answerLayout == PdfAnswerLayout.inline;
              for (var i = 0; i < questions.length; i++) {
                widgets.add(_questionBlock(
                  questions[i],
                  index: i + 1,
                  style: style,
                  font: font,
                  bold: bold,
                  withAnswerSpace: false,
                ));
                if (useInline) {
                  widgets.add(pw.SizedBox(height: 6));
                  widgets.add(_answerBlock(
                    questions[i],
                    index: i + 1,
                    answerImagePath: answerImages[questions[i].id],
                    font: font,
                    bold: bold,
                    style: style,
                    showIndex: false,
                  ));
                  widgets.add(pw.SizedBox(height: 16));
                } else {
                  widgets.add(pw.SizedBox(
                      height:
                          style == PdfTemplateStyle.simple ? 10 : 14));
                }
              }
              if (!useInline) {
                widgets.add(pw.NewPage());
                widgets.add(_buildTitle(
                    '参考答案', questions.length, font, bold));
                widgets.add(pw.SizedBox(height: 10));
                for (var i = 0; i < questions.length; i++) {
                  widgets.add(_answerBlock(
                    questions[i],
                    index: i + 1,
                    answerImagePath: answerImages[questions[i].id],
                    font: font,
                    bold: bold,
                    style: style,
                  ));
                  widgets.add(pw.SizedBox(height: 12));
                }
              }
          }
          return widgets;
        },
      ),
    );

    final bytes = await doc.save();
    // 导出结束后释放图片缓存，避免大题库导出后内存长期占用
    _imageCache.clear();

    final exportDir = Directory(_outputDirectory ??
        '${(await getApplicationDocumentsDirectory()).path}/exports');
    await exportDir.create(recursive: true);
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final suffix = switch (effectiveContent) {
      PdfContentMode.questionOnly => '题目',
      PdfContentMode.answerOnly => '答案',
      PdfContentMode.questionAndAnswer => '错题本',
    };
    final file = File('${exportDir.path}/${suffix}_$stamp.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  String _subtitleFor(PdfContentMode content, bool answerSpace,
      PdfAnswerLayout answerLayout, PdfTemplateStyle style) {
    return switch (content) {
      PdfContentMode.questionOnly =>
        '${style.label}模板 · 仅题目${answerSpace ? ' · 含作答区' : ''}',
      PdfContentMode.answerOnly => '${style.label}模板 · 仅答案',
      PdfContentMode.questionAndAnswer => style == PdfTemplateStyle.card
          ? '${style.label}模板 · 答案解析跟随题目'
          : '${style.label}模板 · ${answerLayout == PdfAnswerLayout.inline ? '答案解析跟随题目' : '答案统一在文末'}',
    };
  }

  pw.Widget _buildTitle(String title, int count, pw.Font font, pw.Font bold,
      {String? subtitle}) {
    final date = DateFormat('yyyy年M月d日').format(DateTime.now());
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: <pw.Widget>[
            pw.Text(
              title,
              style: pw.TextStyle(font: bold, fontSize: 20),
            ),
            pw.Text(
              '$date · 共 $count 题',
              style: pw.TextStyle(
                font: font,
                fontSize: 10,
                color: PdfColors.grey700,
              ),
            ),
          ],
        ),
        if (subtitle != null) ...<pw.Widget>[
          pw.SizedBox(height: 2),
          pw.Text(
            subtitle,
            style: pw.TextStyle(
                font: font, fontSize: 10, color: PdfColors.grey600),
          ),
        ],
        pw.SizedBox(height: 6),
        pw.Divider(thickness: 1.2, color: PdfColors.grey800),
      ],
    );
  }

  pw.Widget _buildFooter(pw.Context context, pw.Font font) {
    return pw.Container(
      alignment: pw.Alignment.center,
      margin: const pw.EdgeInsets.only(top: 8),
      child: pw.Text(
        '第 ${context.pageNumber} 页 / 共 ${context.pagesCount} 页',
        style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey600),
      ),
    );
  }

  // ---------- 题目块 ----------

  pw.Widget _questionBlock(
    QuestionRecord question, {
    required int index,
    required PdfTemplateStyle style,
    required pw.Font font,
    required pw.Font bold,
    required bool withAnswerSpace,
  }) {
    final metaStyle =
        pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700);
    final headerStyle = pw.TextStyle(font: bold, fontSize: 12);
    final bodyStyle = pw.TextStyle(font: font, fontSize: 11, lineSpacing: 3.5);

    final children = <pw.Widget>[];

    // 头部信息行
    children.add(pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: <pw.Widget>[
        pw.Text('第 $index 题', style: headerStyle),
        pw.SizedBox(width: 10),
        pw.Text(
          '${question.subject.label}  ·  '
          '${DateFormat('yyyy/M/d').format(question.createdAt)}  ·  '
          '${_masteryLabel(question.masteryLevel)}',
          style: metaStyle,
        ),
        if (style == PdfTemplateStyle.card) ...<pw.Widget>[
          pw.Spacer(),
          ..._reviewCheckboxes(font),
        ],
      ],
    ));

    if (style == PdfTemplateStyle.card) {
      children.add(pw.SizedBox(height: 4));
      children.add(pw.Divider(thickness: 0.5, color: PdfColors.grey400));
      children.add(pw.SizedBox(height: 6));
    } else {
      children.add(pw.SizedBox(height: 4));
    }

    // 题目图
    final image = _imageWidget(
      question.imagePath,
      maxHeight: _questionImageMaxHeight,
    );
    if (image != null) {
      children.add(image);
      children.add(pw.SizedBox(height: 4));
    }

    // 人工填写的题目出处（不再输出文字识别结果，题面以图片为准）
    final note = latexToPlainText(question.sourceNote.trim());
    if (note.isNotEmpty) {
      children.add(pw.SizedBox(height: 2));
      children.add(pw.Text('题目：$note', style: bodyStyle));
    }

    // 不再输出 AI 解析内容（知识点/易错点/学习建议）：导出只保留
    // 题面图 + 题目描述 + 答案图，避免把孩子没学过的推断结论印在卷子上。

    // 作答区（纯留白，无横线）
    if (withAnswerSpace) {
      children.add(pw.SizedBox(height: 6));
      children.addAll(_answerBlank(style == PdfTemplateStyle.exam ? 7 : 5));
    }

    switch (style) {
      case PdfTemplateStyle.card:
        return pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          padding: const pw.EdgeInsets.all(12),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: children,
          ),
        );
      case PdfTemplateStyle.simple:
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            ...children,
            pw.SizedBox(height: 8),
            pw.Divider(thickness: 0.4, color: PdfColors.grey300),
          ],
        );
      case PdfTemplateStyle.exam:
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            ...children,
            pw.SizedBox(height: 8),
            pw.Divider(thickness: 0.5, color: PdfColors.grey400),
          ],
        );
    }
  }

  // ---------- 答案块 ----------

  pw.Widget _answerBlock(
    QuestionRecord question, {
    required int index,
    required String? answerImagePath,
    required pw.Font font,
    required pw.Font bold,
    required PdfTemplateStyle style,
    bool showIndex = true,
  }) {
    final labelStyle = pw.TextStyle(
      font: bold,
      fontSize: 10.5,
      color: PdfColors.grey800,
    );
    final bodyStyle = pw.TextStyle(font: font, fontSize: 10.5, lineSpacing: 3);
    final metaStyle =
        pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey700);
    final analysis = question.analysisResult;

    final children = <pw.Widget>[];

    children.add(pw.Text(
      showIndex
          ? '第 $index 题'
          : (style == PdfTemplateStyle.card ? '答案' : '答案'),
      style: labelStyle,
    ));
    children.add(pw.SizedBox(height: 4));

    // 题目出处，方便对着卷子找原题
    final note = latexToPlainText(question.sourceNote.trim());
    if (note.isNotEmpty) {
      children.add(pw.Text('题目：$note', style: bodyStyle));
      children.add(pw.SizedBox(height: 4));
    }

    // 手写作答照片
    final answerImage = answerImagePath == null
        ? null
        : _imageWidget(answerImagePath, maxHeight: _answerImageMaxHeight);
    if (answerImage != null) {
      children.add(pw.Text('我的作答：', style: metaStyle));
      children.add(answerImage);
      children.add(pw.SizedBox(height: 4));
    }

    // 导出不含 AI 解析：答案区只放标准答案图 + 手写作答，
    // 没有答案图时给一行提示，不再回落到 finalAnswer / 解题步骤。
    if (analysis == null) {
      if (answerImage == null) {
        children.add(pw.Text('（暂无答案）', style: metaStyle));
      }
    }

    if (style == PdfTemplateStyle.card && showIndex) {
      return pw.Container(
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        padding: const pw.EdgeInsets.all(12),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: children,
        ),
      );
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: children,
    );
  }

  List<pw.Widget> _reviewCheckboxes(pw.Font font) {
    final style =
        pw.TextStyle(font: font, fontSize: 8.5, color: PdfColors.grey700);
    pw.Widget box(String label) {
      return pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: <pw.Widget>[
          pw.Container(
            width: 9,
            height: 9,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey600, width: 0.8),
              borderRadius: pw.BorderRadius.circular(2),
            ),
          ),
          pw.SizedBox(width: 3),
          pw.Text(label, style: style),
        ],
      );
    }

    return <pw.Widget>[
      pw.Text(
        '复习打卡 ',
        style:
            pw.TextStyle(font: font, fontSize: 8.5, color: PdfColors.grey600),
      ),
      box('第1天'),
      pw.SizedBox(width: 6),
      box('第3天'),
      pw.SizedBox(width: 6),
      box('第7天'),
    ];
  }

  /// 作答留白：纯空白区域，不画横线
  List<pw.Widget> _answerBlank(int count) {
    return <pw.Widget>[
      pw.SizedBox(height: count * 26),
    ];
  }

  String _masteryLabel(MasteryLevel level) {
    return switch (level) {
      MasteryLevel.newQuestion => '新增',
      MasteryLevel.reviewing => '复习中',
      MasteryLevel.mastered => '已掌握',
    };
  }
}
