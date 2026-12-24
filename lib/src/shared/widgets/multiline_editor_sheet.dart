import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';

/// 多行内容编辑器：解题步骤、知识点、易错点这类动辄几行的内容，
/// 用 3 行的小弹窗根本改不动。
///
/// 高度不再一律顶到屏幕：先按内容实际行数算，再夹在
/// 「[minLines] 行的最小高度」和「屏幕剩余空间」之间，
/// 一行内容就只弹一个小窗，长篇大论才长到大半屏。
///
/// 返回 null 表示用户取消，返回字符串表示保存后的新内容（已 trim）。
Future<String?> showMultilineEditorSheet(
  BuildContext context, {
  required String title,
  required String initialValue,
  String? hintText,
  String? helper,
  int maxLines = 100,
  int minLines = 5,
  bool showLineCount = false,
  String confirmLabel = '保存',
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext ctx) => _MultilineEditorSheet(
      title: title,
      initialValue: initialValue,
      hintText: hintText,
      helper: helper,
      maxLines: maxLines,
      minLines: minLines,
      showLineCount: showLineCount,
      confirmLabel: confirmLabel,
    ),
  );
}

class _MultilineEditorSheet extends StatefulWidget {
  const _MultilineEditorSheet({
    required this.title,
    required this.initialValue,
    required this.maxLines,
    required this.minLines,
    required this.showLineCount,
    required this.confirmLabel,
    this.hintText,
    this.helper,
  });

  final String title;
  final String initialValue;
  final String? hintText;
  final String? helper;
  final int maxLines;
  final int minLines;
  final bool showLineCount;
  final String confirmLabel;

  @override
  State<_MultilineEditorSheet> createState() => _MultilineEditorSheetState();
}

class _MultilineEditorSheetState extends State<_MultilineEditorSheet> {
  /// 输入框单行高度：fontSize 15 * height 1.55。
  static const double _lineHeight = 15 * 1.55;

  /// 顶部把手 + 标题栏 + 底部统计 + 内外边距的估算高度，
  /// 宁可多估一点，多出来的空白比内容被挤掉好。
  static const double _chromeHeight = 168;

  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue);
  late final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    });
  }

  void _onChanged() => setState(() {});

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  int get _lineCount => _controller.text
      .split(RegExp(r'[\r\n]+'))
      .where((String line) => line.trim().isNotEmpty)
      .length;

  /// 输入框显示几行：够放当前内容，但不低于 [widget.minLines]，
  /// 也不超过屏幕还能容纳的行数。
  int _visibleLines(double availableHeight) {
    final int bySpace =
        ((availableHeight - _chromeHeight) / _lineHeight).floor();
    final int cap = bySpace.clamp(widget.minLines, widget.maxLines);
    // 内容换行即多给一行，打字时窗口跟着长，不用手动拉
    final int wanted = _lineCount + 1;
    return wanted.clamp(widget.minLines, cap).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = context.isDarkMode;
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double topInset = MediaQuery.paddingOf(context).top;

    // 键盘弹起后可用高度会被压掉一大截，这里按「屏幕上还剩多少」算。
    final double availableHeight =
        (screenHeight - keyboardInset - topInset - 12).clamp(200.0, screenHeight);

    final int visibleLines = _visibleLines(availableHeight);

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: availableHeight),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF141A2B) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(height: 8),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.hairline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              widget.title,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: context.primaryText,
                              ),
                            ),
                            if (widget.helper != null) ...<Widget>[
                              const SizedBox(height: 2),
                              Text(
                                widget.helper!,
                                style: TextStyle(
                                    fontSize: 11.5,
                                    color: context.secondaryText),
                              ),
                            ],
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text('取消',
                            style: TextStyle(color: context.secondaryText)),
                      ),
                      const SizedBox(width: 2),
                      FilledButton(
                        onPressed: () =>
                            Navigator.of(context).pop(_controller.text.trim()),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(64, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: Text(widget.confirmLabel),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: context.hairline),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark
                            ? colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.35)
                            : const Color(0xFFF7F8FC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: context.hairline),
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      child: CupertinoTextField.borderless(
                        controller: _controller,
                        focusNode: _focusNode,
                        // 行数固定成算好的值：内容少就矮，内容多就长，
                        // 超过可见行数时输入框内部自己滚动。
                        minLines: visibleLines,
                        maxLines: visibleLines,
                        placeholder: widget.hintText,
                        placeholderStyle: TextStyle(
                            fontSize: 14.5, color: context.secondaryText),
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.55,
                          color: context.primaryText,
                        ),
                        padding: EdgeInsets.zero,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Row(
                    children: <Widget>[
                      if (widget.showLineCount)
                        Text(
                          '$_lineCount 行',
                          style: TextStyle(
                              fontSize: 11.5, color: context.secondaryText),
                        ),
                      const Spacer(),
                      Text(
                        '${_controller.text.length} 字',
                        style: TextStyle(
                            fontSize: 11.5, color: context.secondaryText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}