/// LaTeX → 可读纯文本（用于 PDF 导出、公式渲染失败/KaTeX 不可用时的兜底）。
///
/// 目标不是完整 TeX 引擎，而是把 AI 常见的数理化公式转成可读、不露反斜杠
/// 的文本，例如：
///   \frac{\sqrt{2}}{2} → (√(2))/(2)
///   x^{2}+2x+1 → x²+2x+1
///   \begin{cases} x+y=5 \\ x-y=1 \end{cases} → x+y=5 \n x-y=1
///   \ce{H2O} → H2O
library;

const Map<String, String> _symbols = <String, String>{
  'angle': '∠', 'triangle': '△', 'circ': '°', 'degree': '°',
  'pm': '±', 'mp': '∓', 'times': '×', 'div': '÷', 'cdot': '·',
  'leq': '≤', 'le': '≤', 'geq': '≥', 'ge': '≥', 'neq': '≠', 'ne': '≠',
  'approx': '≈', 'equiv': '≡', 'sim': '∼', 'simeq': '≃',
  'infty': '∞', 'perp': '⊥', 'parallel': '∥', 'mid': '|',
  'rightarrow': '→', 'to': '→', 'gets': '←', 'leftarrow': '←',
  'Rightarrow': '⇒', 'Leftarrow': '⇐', 'iff': '⇔', 'implies': '⇒',
  'longrightarrow': '→', 'longleftarrow': '←',
  'therefore': '∴', 'because': '∵',
  'in': '∈', 'notin': '∉', 'subset': '⊂', 'supset': '⊃',
  'subseteq': '⊆', 'supseteq': '⊇', 'cup': '∪', 'cap': '∩',
  'setminus': '∖', 'emptyset': '∅', 'varnothing': '∅',
  'forall': '∀', 'exists': '∃', 'neg': '¬', 'land': '∧', 'lor': '∨',
  'oplus': '⊕', 'otimes': '⊗', 'partial': '∂', 'nabla': '∇',
  'propto': '∝', 'ldots': '…', 'dots': '…', 'cdots': '⋯',
  'sum': '∑', 'prod': '∏', 'int': '∫', 'iint': '∬', 'oint': '∮',
  'alpha': 'α', 'beta': 'β', 'gamma': 'γ', 'delta': 'δ',
  'epsilon': 'ε', 'varepsilon': 'ε', 'zeta': 'ζ', 'eta': 'η',
  'theta': 'θ', 'vartheta': 'ϑ', 'iota': 'ι', 'kappa': 'κ',
  'lambda': 'λ', 'mu': 'μ', 'nu': 'ν', 'xi': 'ξ', 'pi': 'π',
  'varpi': 'π', 'rho': 'ρ', 'varrho': 'ρ', 'sigma': 'σ', 'varsigma': 'σ',
  'tau': 'τ', 'upsilon': 'υ', 'phi': 'φ', 'varphi': 'ϕ', 'chi': 'χ',
  'psi': 'ψ', 'omega': 'ω',
  'Gamma': 'Γ', 'Delta': 'Δ', 'Theta': 'Θ', 'Lambda': 'Λ', 'Xi': 'Ξ',
  'Pi': 'Π', 'Sigma': 'Σ', 'Upsilon': 'Υ', 'Phi': 'Φ', 'Psi': 'Ψ',
  'Omega': 'Ω',
  'sin': 'sin', 'cos': 'cos', 'tan': 'tan', 'cot': 'cot', 'sec': 'sec',
  'csc': 'csc', 'log': 'log', 'ln': 'ln', 'lg': 'lg', 'exp': 'exp',
  'lim': 'lim', 'max': 'max', 'min': 'min', 'sup': 'sup', 'inf': 'inf',
  'arcsin': 'arcsin', 'arccos': 'arccos', 'arctan': 'arctan',
  'left': '', 'right': '', 'big': '', 'Big': '', 'bigg': '', 'Bigg': '',
  'displaystyle': '', 'textstyle': '', 'limits': '', 'nolimits': '',
};

const Set<String> _oneArgTextCommands = <String>{
  'text', 'textrm', 'textbf', 'textit', 'textup', 'textsf', 'texttt',
  'mathrm', 'mathbf', 'mathit', 'mathsf', 'mathtt', 'mathcal', 'mathbb',
  'mathfrak', 'operatorname', 'mbox', 'hbox', 'overbrace', 'underbrace',
  'overline', 'underline', 'vec', 'hat', 'widehat', 'bar', 'tilde',
  'widetilde', 'dot', 'ddot', 'overrightarrow', 'overleftarrow',
  'boldsymbol', 'pmb',
};


const Map<String, String> _supMap = <String, String>{
  '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴',
  '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹',
  '+': '⁺', '-': '⁻', '−': '⁻', '=': '⁼', '(': '⁽', ')': '⁾',
  'n': 'ⁿ', 'i': 'ⁱ',
};

const Map<String, String> _subMap = <String, String>{
  '0': '₀', '1': '₁', '2': '₂', '3': '₃', '4': '₄',
  '5': '₅', '6': '₆', '7': '₇', '8': '₈', '9': '₉',
  '+': '₊', '-': '₋', '−': '₋', '=': '₌', '(': '₍', ')': '₎',
  'n': 'ₙ', 'a': 'ₐ', 'e': 'ₑ', 'x': 'ₓ',
};

/// 把含 LaTeX 的文本转成可读纯文本。
String latexToPlainText(String input) {
  if (input.trim().isEmpty) return '';
  var s = input;

  s = _replaceChemistry(s);

  // 需要取花括号参数的命令（递归处理嵌套）
  s = _expandStructuredCommands(s, passes: 4);

  // 间距与转义
  s = s
      .replaceAll(r'\quad', ' ')
      .replaceAll(r'\qquad', '  ')
      .replaceAll(r'\,', ' ')
      .replaceAll(r'\;', ' ')
      .replaceAll(r'\:', ' ')
      .replaceAll(r'\!', '')
      .replaceAll(r'\ ', ' ')
      .replaceAll(r'\%', '%')
      .replaceAll(r'\$', r'$')
      .replaceAll(r'\&', '&')
      .replaceAll(r'\#', '#')
      .replaceAll(r'\_', '_');

  // 环境
  s = s
      .replaceAll(RegExp(r'\\begin\{[^}]+\}'), '')
      .replaceAll(RegExp(r'\\end\{[^}]+\}'), '');
  s = s.replaceAll(r'\newline', '\n');

  // 其余符号命令
  s = s.replaceAllMapped(RegExp(r'\\([a-zA-Z]+)'), (Match m) {
    final String cmd = m.group(1)!;
    return _symbols[cmd] ?? cmd;
  });

  // 转义的括号 / 花括号
  s = s
      .replaceAll(r'\{', '{')
      .replaceAll(r'\}', '}')
      .replaceAll(r'\|', '∥')
      .replaceAll(r'\\', '\n');

  // 上下标
  s = _convertScripts(s);

  // 定界符
  s = s
      .replaceAll(r'\(', '')
      .replaceAll(r'\)', '')
      .replaceAll(r'\[', '')
      .replaceAll(r'\]', '')
      .replaceAll(r'$$', '')
      .replaceAll(r'$', '');

  // 收尾：去掉残留反斜杠 / 多余空格
  s = s.replaceAll(r'\\', '');
  s = s.replaceAll(RegExp(r'[ \t]+'), ' ');
  s = s.replaceAll(RegExp(r' *\n *'), '\n');
  s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return s.trim();
}

String _replaceChemistry(String s) {
  return s.replaceAllMapped(
    RegExp(r'\\(?:ce|pu|chemfig)\{([^{}]*)\}'),
    (Match m) {
      final String inner = m.group(1)!;
      // \ce{H2O} → H2O；顺便去掉化学式里少量 ^ 和 _
      return inner
          .replaceAll(r'\ce', '')
          .replaceAll('^', '')
          .replaceAll('_', '')
          .replaceAll('{', '')
          .replaceAll('}', '')
          .replaceAll(r'\ ', '');
    },
  );
}

String _expandStructuredCommands(String input, {required int passes}) {
  var s = input;
  for (int pass = 0; pass < passes; pass++) {
    final String next = _expandOnePass(s);
    if (next == s) break;
    s = next;
  }
  return s;
}

String _expandOnePass(String input) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  while (i < input.length) {
    if (input.codeUnitAt(i) != 0x5C /* \ */) {
      out.write(input[i]);
      i++;
      continue;
    }
    // 读取命令名
    int j = i + 1;
    while (j < input.length && _isAsciiLetter(input.codeUnitAt(j))) {
      j++;
    }
    if (j == i + 1) {
      out.write(input[i]);
      i++;
      continue;
    }
    final String cmd = input.substring(i + 1, j);

    if (cmd == 'frac' || cmd == 'dfrac' || cmd == 'tfrac' || cmd == 'cfrac') {
      final _Group? a = _readGroup(input, j);
      final _Group? b = a == null ? null : _readGroup(input, a.end);
      if (a != null && b != null) {
        out.write('${_wrapFrac(latexToPlainText(a.content))}/'
            '${_wrapFrac(latexToPlainText(b.content))}');
        i = b.end;
        continue;
      }
    }
    if (cmd == 'sqrt') {
      int k = _skipSpaces(input, j);
      String index = '';
      if (k < input.length && input[k] == '[') {
        final int close = input.indexOf(']', k + 1);
        if (close > 0) {
          index = latexToPlainText(input.substring(k + 1, close));
          k = close + 1;
        }
      }
      final _Group? g = _readGroup(input, k);
      if (g != null) {
        final String inner = latexToPlainText(g.content);
        out.write(index.isEmpty ? '√($inner)' : '$index√($inner)');
        i = g.end;
        continue;
      }
    }
    if (_oneArgTextCommands.contains(cmd)) {
      final _Group? g = _readGroup(input, j);
      if (g != null) {
        out.write(latexToPlainText(g.content));
        i = g.end;
        continue;
      }
    }
    if (cmd == 'begin' || cmd == 'end') {
      final _Group? g = _readGroup(input, j);
      if (g != null) {
        i = g.end;
        continue;
      }
    }
    out.write('\\$cmd');
    i = j;
  }
  return out.toString();
}

String _wrapFrac(String s) {
  if (s.isEmpty) return s;
  if (RegExp(r'^[A-Za-z0-9α-ωΑ-Ωπ√.]+$').hasMatch(s)) return s;
  return '($s)';
}

String _convertScripts(String input) {
  var s = input;
  s = s.replaceAllMapped(RegExp(r'\^\{([^{}]*)\}'), (Match m) {
    return _toScript(m.group(1)!, _supMap, '^');
  });
  s = s.replaceAllMapped(RegExp(r'\^([A-Za-z0-9+\-])'), (Match m) {
    return _toScript(m.group(1)!, _supMap, '^');
  });
  s = s.replaceAllMapped(RegExp(r'_\{([^{}]*)\}'), (Match m) {
    return _toScript(m.group(1)!, _subMap, '_');
  });
  s = s.replaceAllMapped(RegExp(r'_([A-Za-z0-9+\-])'), (Match m) {
    return _toScript(m.group(1)!, _subMap, '_');
  });
  return s;
}

String _toScript(String content, Map<String, String> map, String marker) {
  final String trimmed = content.trim();
  if (trimmed.isNotEmpty) {
    final StringBuffer b = StringBuffer();
    bool ok = true;
    for (final int rune in trimmed.runes) {
      final String ch = String.fromCharCode(rune);
      final String? mapped = map[ch];
      if (mapped == null) {
        ok = false;
        break;
      }
      b.write(mapped);
    }
    if (ok) return b.toString();
  }
  if (trimmed.length <= 1) return '$marker$trimmed';
  return '$marker($trimmed)';
}

class _Group {
  const _Group(this.content, this.end);
  final String content;
  final int end;
}

int _skipSpaces(String s, int i) {
  int k = i;
  while (k < s.length && (s[k] == ' ' || s[k] == '\t' || s[k] == '\n')) {
    k++;
  }
  return k;
}

_Group? _readGroup(String s, int start) {
  int i = _skipSpaces(s, start);
  if (i >= s.length) return null;
  if (s[i] != '{') {
    // 无花括号：单个字符 / 单个命令
    if (s[i] == '\\') {
      int j = i + 1;
      while (j < s.length && _isAsciiLetter(s.codeUnitAt(j))) {
        j++;
      }
      if (j == i + 1) return null;
      return _Group(s.substring(i, j), j);
    }
    return _Group(s[i], i + 1);
  }
  int depth = 0;
  for (int j = i; j < s.length; j++) {
    final String c = s[j];
    if (c == '\\' && j + 1 < s.length) {
      // 跳过转义字符，避免把 \{ \} 当分组
      j++;
      continue;
    }
    if (c == '{') {
      depth++;
    } else if (c == '}') {
      depth--;
      if (depth == 0) {
        return _Group(s.substring(i + 1, j), j + 1);
      }
    }
  }
  return null;
}

bool _isAsciiLetter(int code) =>
    (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
