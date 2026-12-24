import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/app_logo.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _currentPage = 0;

  final _pages = const [
    _OnboardPage(
      icon: CupertinoIcons.camera,
      title: '拍照录题',
      description: '快速拍照，智能识别',
      color: Color(0xFF6366F1),
      bg: Color(0xFFEEF2FF),
    ),
    _OnboardPage(
      icon: CupertinoIcons.smiley,
      title: 'AI 解析',
      description: '深入分析，精准诊断',
      color: Color(0xFFD97706),
      bg: Color(0xFFFFFBEB),
    ),
    _OnboardPage(
      icon: CupertinoIcons.pencil,
      title: '举一反三',
      description: '针对性练习，巩固知识点',
      color: Color(0xFF16A34A),
      bg: Color(0xFFF0FDF4),
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref
        .read(settingsRepositoryProvider)
        .setString('onboarding_done', 'true');
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // AI 总开关关闭时，不再展示「AI 解析」「举一反三」两页，避免引导与真实界面不符
    final bool aiEnabled = ref.watch(aiEnabledProvider);
    final List<_OnboardPage> pages =
        aiEnabled ? _pages : _pages.take(1).toList();
    final int pageCount = pages.length;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: <Widget>[
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4, right: 8),
                    child: TextButton(
                      onPressed: _finish,
                      child: Text('跳过',
                          style: TextStyle(color: colorScheme.onSurfaceVariant)),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: pageCount,
                    onPageChanged: (i) => setState(() => _currentPage = i),
                    itemBuilder: (_, i) => pages[i],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                        pageCount,
                        (i) => Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: _currentPage == i ? 22 : 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: _currentPage == i
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant.withValues(
                                          alpha: isDark ? 0.35 : 0.25),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            )),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                  child: FilledButton(
                    onPressed: _currentPage < pageCount - 1
                        ? () => _controller.nextPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut)
                        : _finish,
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 52)),
                    child: Text(
                        _currentPage < pageCount - 1 ? '下一步' : '开始使用'),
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

class _OnboardPage extends StatelessWidget {
  const _OnboardPage({
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
    required this.bg,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const AppLogo(size: 96, radius: 26, shadow: true),
          const SizedBox(height: 22),
          Text(
            'AI 错题本',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Text(
            '拍照录题，AI 分析，举一反三',
            style: TextStyle(fontSize: 14, color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 30),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: isDark ? color.withValues(alpha: 0.16) : bg,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Icon(icon, size: 30, color: color),
          ),
          const SizedBox(height: 14),
          Text(title,
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w600, color: color)),
          const SizedBox(height: 8),
          Text(description,
              style:
                  TextStyle(fontSize: 14, color: colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}
