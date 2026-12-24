import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// 科目：不再是固定枚举，而是「内置默认值 + 用户自定义注册表」。
///
/// - 内置科目（数学、语文……）可重命名、可隐藏；
/// - 用户可新增自定义科目（名称/颜色/图标自选），可删除；
/// - 所有实例按 [name] 判等，数据库与 JSON 均存 name，向后兼容旧数据。
class Subject {
  const Subject._({
    required this.name,
    required this.label,
    required this.icon,
    required this.color,
  });

  /// 稳定标识（数据库/JSON 存储值），内置为英文单词，自定义为 custom_ 前缀
  final String name;

  /// 展示名（可被用户重命名）
  final String label;

  final IconData icon;
  final Color color;

  // ---- 内置科目 ----
  static const unknown =
      Subject._(name: 'unknown', label: '学科待确认', icon: CupertinoIcons.question, color: Colors.grey);
  static const chinese =
      Subject._(name: 'chinese', label: '语文', icon: CupertinoIcons.doc_text, color: Color(0xFF16A34A));
  static const math =
      Subject._(name: 'math', label: '数学', icon: CupertinoIcons.function, color: Color(0xFF6366F1));
  static const english =
      Subject._(name: 'english', label: '英语', icon: CupertinoIcons.textformat_abc, color: Color(0xFFD97706));
  static const physics =
      Subject._(name: 'physics', label: '物理', icon: CupertinoIcons.bolt, color: Color(0xFFEA580C));
  static const chemistry =
      Subject._(name: 'chemistry', label: '化学', icon: CupertinoIcons.flame, color: Color(0xFF7C3AED));
  static const biology =
      Subject._(name: 'biology', label: '生物', icon: CupertinoIcons.leaf_arrow_circlepath, color: Color(0xFF16A34A));
  static const history =
      Subject._(name: 'history', label: '历史', icon: CupertinoIcons.book, color: Color(0xFFD97706));
  static const geography =
      Subject._(name: 'geography', label: '地理', icon: CupertinoIcons.globe, color: Color(0xFF6366F1));
  static const politics =
      Subject._(name: 'politics', label: '政治', icon: CupertinoIcons.building_2_fill, color: Color(0xFF7C3AED));
  static const science =
      Subject._(name: 'science', label: '科学', icon: CupertinoIcons.lightbulb, color: Color(0xFFEA580C));
  static const custom =
      Subject._(name: 'custom', label: '自定义', icon: CupertinoIcons.question, color: Colors.grey);

  static const List<Subject> builtins = <Subject>[
    unknown, chinese, math, english, physics, chemistry,
    biology, history, geography, politics, science, custom,
  ];

  /// 全部可用科目（内置 + 用户自定义，应用重命名）
  static List<Subject> get values => SubjectRegistry.all;

  /// 可供选择的科目（排除 unknown 与被隐藏的）
  static List<Subject> get selectableValues => SubjectRegistry.selectables;

  static Subject parse(String? nameOrLabel) => SubjectRegistry.parse(nameOrLabel);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Subject && other.name == name);

  @override
  int get hashCode => name.hashCode;
}

/// 科目注册表：SharedPreferences 持久化 重命名/隐藏/自定义。
/// App 启动时调用 [initialize]，此后同步可用。
class SubjectRegistry {
  SubjectRegistry._();

  static const _prefsKey = 'subject_registry_v1';

  static List<Subject> _values = List<Subject>.of(Subject.builtins);
  static final Set<String> _hidden = <String>{};
  static final Map<String, String> _renames = <String, String>{};
  static final List<Map<String, dynamic>> _customs = <Map<String, dynamic>>[];

  static Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      final Map<String, dynamic> data = (raw == null || raw.isEmpty)
          ? <String, dynamic>{}
          : jsonDecode(raw) as Map<String, dynamic>;
      _renames
        ..clear()
        ..addAll((data['renames'] as Map? ?? const <String, String>{})
            .map((k, v) => MapEntry(k.toString(), v.toString())));
      _hidden
        ..clear()
        ..addAll((data['hidden'] as List? ?? const []).map((e) => e.toString()));
      _customs
        ..clear()
        ..addAll((data['customs'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => e.map((k, v) => MapEntry(k.toString(), v))));
      _rebuild();
    } catch (_) {
      // 持久化损坏时使用默认列表
      _renames.clear();
      _hidden.clear();
      _customs.clear();
      _rebuild();
    }
  }

  static List<Subject> get all => List<Subject>.unmodifiable(_values);

  /// 可供选择的科目（排除 unknown 与 custom 占位、被隐藏的、以及重名项）
  static List<Subject> get selectables {
    final seen = <String>{};
    final result = <Subject>[];
    for (final s in _values) {
      if (s.name == Subject.unknown.name ||
          s.name == Subject.custom.name ||
          _hidden.contains(s.name)) {
        continue;
      }
      if (seen.add(s.label)) result.add(s);
    }
    return result;
  }

  static List<String> get hiddenNames => List<String>.unmodifiable(_hidden);

  static bool isBuiltin(String name) =>
      Subject.builtins.any((s) => s.name == name);

  static Subject parse(String? nameOrLabel) {
    if (nameOrLabel == null || nameOrLabel.isEmpty) return Subject.unknown;
    for (final s in _values) {
      if (s.name == nameOrLabel || s.label == nameOrLabel) return s;
    }
    return Subject.unknown;
  }

  static void _rebuild() {
    final next = <Subject>[];
    for (final b in Subject.builtins) {
      final renamed = _renames[b.name];
      if (renamed != null && renamed.trim().isNotEmpty) {
        next.add(Subject._(
            name: b.name, label: renamed.trim(), icon: b.icon, color: b.color));
      } else {
        next.add(b);
      }
    }
    for (final c in _customs) {
      next.add(Subject._(
        name: c['name'] as String,
        label: c['label'] as String,
        icon: iconChoices[(c['icon'] as int? ?? 0) % iconChoices.length],
        color: colorChoices[(c['color'] as int? ?? 0) % colorChoices.length],
      ));
    }
    _values = next;
  }

  static Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode(<String, dynamic>{
        'renames': _renames,
        'hidden': _hidden.toList(),
        'customs': _customs,
      }),
    );
  }

  /// 重命名任意科目（内置/自定义均可；传空字符串恢复默认名）
  static Future<void> rename(String name, String newLabel) async {
    final label = newLabel.trim();
    if (label.isEmpty || label == parse(name).label) {
      _renames.remove(name);
    } else {
      _renames[name] = label;
    }
    _rebuild();
    await _persist();
  }

  /// 隐藏/恢复内置科目（hidden 的科目不出现在筛选与选择列表中）
  static Future<void> setHidden(String name, bool hidden) async {
    if (!isBuiltin(name)) return;
    if (hidden) {
      _hidden.add(name);
    } else {
      _hidden.remove(name);
    }
    await _persist();
  }

  /// 新增自定义科目，返回创建结果；label 与现有科目重复时返回 null
  static Future<Subject?> addCustom(String label, {int colorIndex = 0, int iconIndex = 0}) async {
    final trimmed = label.trim();
    if (trimmed.isEmpty) return null;
    if (parse(trimmed) != Subject.unknown) return null;
    final entry = <String, dynamic>{
      'name': 'custom_${const Uuid().v4().substring(0, 8)}',
      'label': trimmed,
      'color': colorIndex,
      'icon': iconIndex,
    };
    _customs.add(entry);
    _rebuild();
    await _persist();
    return parse(entry['name'] as String);
  }

  /// 删除自定义科目（仅自定义可删；已存在数据中的科目会回落为 unknown）
  static Future<void> removeCustom(String name) async {
    _customs.removeWhere((c) => c['name'] == name);
    _renames.remove(name);
    _hidden.remove(name);
    _rebuild();
    await _persist();
  }

  /// 自定义科目可选颜色
  static const List<Color> colorChoices = <Color>[
    Color(0xFF6366F1),
    Color(0xFF16A34A),
    Color(0xFFD97706),
    Color(0xFFEA580C),
    Color(0xFF7C3AED),
    Color(0xFF0891B2),
    Color(0xFFDB2777),
    Color(0xFF65A30D),
  ];

  /// 自定义科目可选图标
  static const List<IconData> iconChoices = <IconData>[
    CupertinoIcons.book,
    CupertinoIcons.doc_text,
    CupertinoIcons.function,
    CupertinoIcons.globe,
    CupertinoIcons.bolt,
    CupertinoIcons.flame,
    CupertinoIcons.music_note,
    CupertinoIcons.paintbrush,
    CupertinoIcons.sportscourt,
    CupertinoIcons.compass,
  ];
}
