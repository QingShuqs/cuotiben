import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:webview_flutter/webview_flutter.dart';

/// KaTeX 兜底排版（flutter_math_fork 解析失败时使用）。
///
/// 资源（模板 / CSS / JS / woff2 字体）全部在 preload 时内联成一份自包含 HTML，
/// 不再依赖 WebView 通过 asset:// 相对路径加载；离线可用，也不再出现
/// “Unable to load asset” 报错。
class KatexMathView extends StatefulWidget {
  const KatexMathView(this.formula, {super.key, this.fallback});

  final String formula;
  final Widget? fallback;

  static bool enabled = true;
  static const _maxConcurrent = 3;
  static int _activeCount = 0;
  static String? _templateHtml;

  /// 资源内联完成后才可用（main 启动时异步 preload）。
  static bool get isReady => _templateHtml != null;

  static Future<void> preload() async {
    if (_templateHtml != null) return;
    try {
      final String template =
          await rootBundle.loadString('assets/katex/katex_template.html');
      final String css =
          await rootBundle.loadString('assets/katex/katex.min.css');
      final String js =
          await rootBundle.loadString('assets/katex/katex.min.js');
      final ByteData regular = await rootBundle
          .load('assets/katex/fonts/KaTeX_Main-Regular.woff2');
      final ByteData bold = await rootBundle
          .load('assets/katex/fonts/KaTeX_Main-Bold.woff2');

      String dataUri(ByteData data) {
        final List<int> bytes =
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        return 'data:font/woff2;base64,${base64Encode(bytes)}';
      }

      final String regularUri = dataUri(regular);
      final String boldUri = dataUri(bold);

      // 现有字体只有 Main Regular/Bold；其余字体族先用 Main 顶上，避免去请求不存在的文件
      var inlinedCss = css.replaceAllMapped(
        RegExp(r'url\(fonts/([^)]+?)\.woff2\)'),
        (Match m) {
          final String name = m.group(1)!.toLowerCase();
          final String uri = name.contains('bold') ? boldUri : regularUri;
          return 'url($uri)';
        },
      );
      // 只保留 woff2 的 data URI，去掉指向不存在 woff/ttf 的备用 url
      inlinedCss = inlinedCss.replaceAll(
        RegExp(r',url\(fonts/[^)]+\)\s*format\("(?:woff|truetype|opentype)"\)'),
        '',
      );

      var html = template;
      html = html.replaceAll(
        RegExp(r"@import url\('fonts/[^']+'\) format\('woff2'\);\s*"),
        '',
      );
      html = _replaceOnce(
        html,
        '<link rel="stylesheet" href="katex.min.css">',
        '<style>$inlinedCss</style>',
      );
      html = _replaceOnce(
        html,
        '<script src="katex.min.js"></script>',
        '<script>$js</script>',
      );
      _templateHtml = html;
    } catch (e) {
      debugPrint('[KatexMathView] preload failed: $e');
    }
  }

  static String _replaceOnce(String source, String marker, String replacement) {
    final int index = source.indexOf(marker);
    if (index < 0) return source;
    // 不用 replaceFirst：CSS/JS 中可能含 $，会被当成替换组引用
    return source.substring(0, index) +
        replacement +
        source.substring(index + marker.length);
  }

  @override
  State<KatexMathView> createState() => _KatexMathViewState();
}

class _KatexMathViewState extends State<KatexMathView> {
  WebViewController? _controller;
  double _height = 40;
  bool _ready = false;
  bool _acquired = false;

  @override
  void initState() {
    super.initState();
    if (KatexMathView._activeCount >= KatexMathView._maxConcurrent) return;
    final template = KatexMathView._templateHtml;
    if (template == null) return;
    KatexMathView._activeCount++;
    _acquired = true;
    _initWebView(template);
  }

  void _initWebView(String template) {
    final String escaped = widget.formula
        .replaceAll('\\', '\\\\')
        .replaceAll("'", "\\'")
        .replaceAll('\n', '\\n')
        .replaceAll('\r', '\\r');

    final bool isDisplay = widget.formula.contains(r'\begin{') ||
        widget.formula.contains(r'\\');

    final String html = template
        .replaceFirst('FORMULA_PLACEHOLDER', escaped)
        .replaceFirst('DISPLAY_MODE', isDisplay.toString());

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'HeightChannel',
        onMessageReceived: (msg) {
          final h = double.tryParse(msg.message) ?? 40;
          if (mounted) {
            setState(() {
              _height = h.clamp(20, 600) + 12;
              _ready = true;
            });
          }
        },
      )
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (mounted && !_ready) setState(() => _ready = true);
        },
      ))
      ..loadHtmlString(html);
  }

  @override
  void dispose() {
    if (_acquired) KatexMathView._activeCount--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget? fallback = widget.fallback;
    if (_controller == null) {
      return fallback ?? const SizedBox.shrink();
    }
    return SizedBox(
      height: _height,
      child: Stack(
        children: <Widget>[
          if (!_ready && fallback != null) fallback,
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: _ready ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: WebViewWidget(controller: _controller!),
            ),
          ),
        ],
      ),
    );
  }
}
