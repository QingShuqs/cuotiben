import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:smart_wrong_notebook/src/domain/models/question_record.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/image_zoom_viewer.dart';

/// 复习队列 / 随机自测共用的题目卡片：
/// 题面图 + 题干 + 答案（默认模糊，点开后才显示）。
class QuizQuestionCard extends StatelessWidget {
  const QuizQuestionCard({
    super.key,
    required this.question,
    required this.answerImagePath,
    required this.revealed,
    required this.onReveal,
  });

  final QuestionRecord question;
  final String? answerImagePath;
  final bool revealed;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bool hasImage =
        question.imagePath.isNotEmpty && File(question.imagePath).existsSync();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (hasImage) ...<Widget>[
            GestureDetector(
              onTap: () => showImageZoomViewer(
                context,
                question.imagePath,
                title: '题面',
              ),
              child: Stack(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      constraints: const BoxConstraints(maxHeight: 340),
                      color: colorScheme.surfaceContainerHighest,
                      child: Image.file(
                        File(question.imagePath),
                        fit: BoxFit.contain,
                        width: double.infinity,
                        errorBuilder: (_, __, ___) => const SizedBox(
                          height: 120,
                          child: Center(child: Text('题面图加载失败')),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: _zoomHint(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (question.sourceNote.trim().isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Row(
                children: <Widget>[
                  Icon(CupertinoIcons.bookmark,
                      size: 15, color: colorScheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      question.sourceNote.trim(),
                      style: const TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          _buildAnswer(context),
        ],
      ),
    );
  }

  Widget _zoomHint() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(CupertinoIcons.zoom_in, size: 13, color: Colors.white),
          SizedBox(width: 4),
          Text('点开放大',
              style: TextStyle(fontSize: 11, color: Colors.white)),
        ],
      ),
    );
  }

  Widget _buildAnswer(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bool hasAnswerImage = answerImagePath != null &&
        answerImagePath!.isNotEmpty &&
        File(answerImagePath!).existsSync();
    // 复习只看「题面图 + 题目描述 + 答案图」：AI 解析内容不进复习流程，
    // 避免复习时读一段机器推断的文字，而不是自己的作答记录。
    if (!hasAnswerImage) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            '这道题还没有录入答案',
            style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (hasAnswerImage)
          GestureDetector(
            onTap: revealed
                ? () => showImageZoomViewer(
                      context,
                      answerImagePath!,
                      title: '答案',
                    )
                : onReveal,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: revealed ? 0 : 14,
                      sigmaY: revealed ? 0 : 14,
                    ),
                    child: Image.file(
                      File(answerImagePath!),
                      width: double.infinity,
                      height: 200,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        height: 120,
                        child: Center(child: Text('答案图加载失败')),
                      ),
                    ),
                  ),
                ),
                if (!revealed)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(CupertinoIcons.eye, size: 16, color: Colors.white),
                        SizedBox(width: 6),
                        Text('点击查看答案',
                            style: TextStyle(fontSize: 13, color: Colors.white)),
                      ],
                    ),
                  ),
                if (revealed)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: _zoomHint(),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
