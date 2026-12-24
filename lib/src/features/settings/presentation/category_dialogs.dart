import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/apple_action_sheet.dart';

/// 新增自定义科目（如 408），自动按现有数量挑选颜色与图标。
/// 成功返回新科目；取消或重名返回 null。
Future<Subject?> createSubjectDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final String? name = await showAppleInputDialog(
    context,
    title: '新增科目',
    hintText: '科目名称，如：408',
    maxLength: 12,
    confirmLabel: '添加',
  );
  if (name == null || name.isEmpty) return null;

  final int existing = SubjectRegistry.all.length;
  final Subject? added = await SubjectRegistry.addCustom(
    name,
    colorIndex: existing % SubjectRegistry.colorChoices.length,
    iconIndex: existing % SubjectRegistry.iconChoices.length,
  );
  if (added == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('添加失败：名称为空或与现有科目重复')),
      );
    }
    return null;
  }
  invalidateQuestionList(ref);
  return added;
}
