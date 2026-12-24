import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_folder.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/folder_picker_sheet.dart';

/// 拍照录题流程里的「保存到」目录选择条：
/// 可选择某个文件夹（如 数学 / 第一讲），也可以只选科目（如 数学），
/// 或者选「未分类」不归入任何目录。
class CaptureTargetTile extends ConsumerWidget {
  const CaptureTargetTile({
    super.key,
    this.title = '保存到',
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 12),
    this.onChanged,
  });

  final String title;
  final EdgeInsetsGeometry padding;

  /// 选择结果变化后回调（null 表示清除目录）。
  final ValueChanged<CaptureTarget?>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CaptureTarget? target = ref.watch(captureTargetProvider);
    final List<QuestionFolder> folders =
        ref.watch(folderListProvider).valueOrNull ??
            const <QuestionFolder>[];

    final String label;
    if (target == null || target.isEmpty) {
      label = '未指定（按科目自动归类）';
    } else if (target.folderId != null) {
      final chain = folderAncestors(folders, target.folderId!);
      if (chain.isEmpty) {
        label = '已选文件夹';
      } else {
        final prefix = chain.first.subjectName.isEmpty
            ? ''
            : '${Subject.parse(chain.first.subjectName).label} / ';
        label = '$prefix${chain.map((f) => f.name).join(' / ')}';
      }
    } else {
      label = target.subject?.label ?? '未指定';
    }

    final bool specified = target != null && !target.isEmpty;
    final bool isDark = context.isDarkMode;

    return Padding(
      padding: padding,
      child: Material(
        color: context.softFill,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            final FolderPickResult? result = await showFolderPickerSheet(
              context,
              ref,
              title: '保存到目录',
              currentFolderId: target?.folderId ??
                  (specified ? '__none__' : null),
            );
            if (result == null) return;
            if (result.folderId == null && result.subject == null) {
              ref.read(captureTargetProvider.notifier).state = null;
              onChanged?.call(null);
            } else {
              final CaptureTarget next = CaptureTarget(
                folderId: result.folderId,
                subject: result.subject,
              );
              ref.read(captureTargetProvider.notifier).state = next;
              onChanged?.call(next);
            }
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 9, 12, 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.hairline),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: specified
                        ? AppPalette.tintOf(AppPalette.brand, isDark)
                        : (isDark
                            ? const Color(0xFF1B2338)
                            : Colors.white),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    specified
                        ? CupertinoIcons.folder_fill
                        : CupertinoIcons.folder,
                    size: 17,
                    color: specified
                        ? (isDark
                            ? const Color(0xFFA5B4FC)
                            : AppPalette.brand)
                        : context.secondaryText,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 11,
                          color: context.secondaryText,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: specified
                              ? context.primaryText
                              : context.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(CupertinoIcons.chevron_right,
                    size: 16,
                    color: context.secondaryText.withValues(alpha: 0.55)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
