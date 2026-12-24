import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_style.dart';
import 'package:smart_wrong_notebook/src/app/providers.dart';
import 'package:smart_wrong_notebook/src/data/repositories/drift_settings_repository.dart';
import 'package:smart_wrong_notebook/src/data/repositories/drift_question_repository.dart';
import 'package:smart_wrong_notebook/src/data/repositories/drift_ai_conversation_repository.dart';
import 'package:smart_wrong_notebook/src/data/repositories/drift_analysis_job_repository.dart';
import 'package:smart_wrong_notebook/src/data/repositories/drift_review_log_repository.dart';
import 'package:smart_wrong_notebook/src/data/repositories/drift_folder_repository.dart';
import 'package:smart_wrong_notebook/src/data/services/answer_image_service.dart';
import 'package:smart_wrong_notebook/src/data/services/backup_housekeeping.dart';
import 'package:smart_wrong_notebook/src/features/review/presentation/review_queue_screen.dart';
import 'package:smart_wrong_notebook/src/features/review/presentation/random_quiz_screen.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/category_management_screen.dart';
import 'package:smart_wrong_notebook/src/data/local/app_database.dart';
import 'package:smart_wrong_notebook/src/domain/models/subject.dart';
import 'package:smart_wrong_notebook/src/data/remote/ai/ai_analysis_service.dart';
import 'package:smart_wrong_notebook/src/data/services/app_analysis_job_runner.dart';
import 'package:smart_wrong_notebook/src/data/services/ai_learning_task_coordinator.dart';
import 'package:smart_wrong_notebook/src/data/services/question_analysis_coordinator.dart';
import 'package:smart_wrong_notebook/src/domain/services/analysis_job_queue_executor.dart';
import 'package:smart_wrong_notebook/src/app/theme/app_theme.dart';
import 'package:smart_wrong_notebook/src/features/home/presentation/home_screen.dart';
import 'package:smart_wrong_notebook/src/features/notebook/presentation/notebook_screen.dart';
import 'package:smart_wrong_notebook/src/features/notebook/presentation/question_detail_screen.dart';
import 'package:smart_wrong_notebook/src/features/onboarding/presentation/onboarding_screen.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/settings_screen.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/provider_config_screen.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/prompt_settings_screen.dart';
import 'package:smart_wrong_notebook/src/features/settings/presentation/data_management_screen.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/question_correction_screen.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/image_crop_screen.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/image_enhance_screen.dart';
import 'package:smart_wrong_notebook/src/features/capture/presentation/manual_save_screen.dart';
import 'package:smart_wrong_notebook/src/features/ocr/presentation/question_save_confirmation_screen.dart';
import 'package:smart_wrong_notebook/src/features/ocr/presentation/question_split_confirmation_screen.dart';
import 'package:smart_wrong_notebook/src/features/analysis/presentation/analysis_loading_screen.dart';
import 'package:smart_wrong_notebook/src/features/analysis/presentation/analysis_result_screen.dart';
import 'package:smart_wrong_notebook/src/features/analysis/presentation/question_text_correction_screen.dart';
import 'package:smart_wrong_notebook/src/features/analysis/presentation/exercise_practice_screen.dart';
import 'package:smart_wrong_notebook/src/data/files/image_storage_service.dart';
import 'package:smart_wrong_notebook/src/data/repositories/shared_prefs_review_log_repository.dart';
import 'package:smart_wrong_notebook/src/data/services/review_log_service.dart';
import 'package:smart_wrong_notebook/src/shared/navigation/app_back.dart';
import 'package:smart_wrong_notebook/src/shared/widgets/katex_math_view.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  KatexMathView.preload();
  await SubjectRegistry.initialize();

  final db = AppDatabase();
  final settingsRepo = DriftSettingsRepository(db);
  final questionRepo = DriftQuestionRepository(db);
  final aiConversationRepo = DriftAiConversationRepository(db);
  final aiService = AiAnalysisService(settingsRepository: settingsRepo);
  final analysisJobRepo = DriftAnalysisJobRepository(db);
  final analysisJobExecutor = AnalysisJobQueueExecutor(
    repository: analysisJobRepo,
    runner: AppAnalysisJobRunner(
      aiService,
      questionRepository: questionRepo,
      analysisJobRepository: analysisJobRepo,
    ),
  );
  final questionAnalysisCoordinator = QueuedQuestionAnalysisCoordinator(
    service: aiService,
    settingsRepository: settingsRepo,
    repository: analysisJobRepo,
    executor: analysisJobExecutor,
  );
  final aiLearningTaskCoordinator = QueuedAiLearningTaskCoordinator(
    settingsRepository: settingsRepo,
    repository: analysisJobRepo,
    executor: analysisJobExecutor,
    questionRepository: questionRepo,
  );

  final reviewLogRepo = DriftReviewLogRepository(db);
  final folderRepo = DriftFolderRepository(db);
  // 旧版复习记录存在 SharedPreferences，首次升级时搬进 Drift（按 id 去重，可重复执行）。
  try {
    final legacyLogs = await SharedPrefsReviewLogRepository().listAll();
    final migrated = await reviewLogRepo.migrateFrom(legacyLogs);
    if (migrated > 0) {
      debugPrint('[migration] 已迁移 $migrated 条复习记录到 Drift');
    }
  } catch (error) {
    debugPrint('迁移复习记录失败：$error');
  }

  final reviewLogService = ReviewLogService(
    logRepository: reviewLogRepo,
    questionRepository: questionRepo,
  );
  // 复习记录是掌握状态的唯一来源。启动时重算一次，
  // 让历史上「复习过但状态没跟上」的题目自动对齐。
  // 这是一次数据修复，失败不该拖垮启动。
  try {
    await reviewLogService.recalculateAllMasteryLevels();
  } catch (error, stackTrace) {
    debugPrint('重算掌握状态失败：$error');
    debugPrintStack(stackTrace: stackTrace);
  }

  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
          path: '/onboarding',
          builder: (context, state) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (BuildContext context, GoRouterState state,
            StatefulNavigationShell navigationShell) {
          return ScaffoldWithNavBar(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(routes: [
            GoRoute(path: '/', builder: (_, __) => const HomeScreen())
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/notebook',
                builder: (_, __) =>
                    const TabBackToHome(child: NotebookScreen()))
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/settings',
              builder: (_, __) =>
                  const TabBackToHome(child: SettingsScreen()),
              routes: [
                GoRoute(
                    path: 'provider',
                    builder: (_, __) => const ProviderConfigScreen()),
                GoRoute(
                    path: 'categories',
                    builder: (_, __) => const CategoryManagementScreen()),
                GoRoute(
                    path: 'subjects',
                    builder: (_, __) => const CategoryManagementScreen()),
                GoRoute(
                    path: 'prompts',
                    builder: (_, __) => const PromptSettingsScreen()),
                GoRoute(
                    path: 'data',
                    builder: (_, __) => const DataManagementScreen()),
                GoRoute(
                    path: 'folders',
                    builder: (_, __) => const CategoryManagementScreen()),
              ],
            ),
          ]),
        ],
      ),
      GoRoute(
        path: '/capture/crop',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          return AppBackGuard(
            child: ImageCropScreen(
              purpose: params['for'] ?? 'question',
              questionId: params['questionId'],
              sourcePath: params['src'],
            ),
          );
        },
      ),
      GoRoute(
        path: '/capture/enhance',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          return AppBackGuard(
            child: ImageEnhanceScreen(
              purpose: params['for'] ?? 'question',
              questionId: params['questionId'],
              sourcePath: params['src'],
            ),
          );
        },
      ),
      GoRoute(
          path: '/capture/manual-save',
          builder: (context, state) =>
              const AppBackGuard(child: ManualSaveScreen())),
      GoRoute(
          path: '/capture/correction',
          builder: (context, state) =>
              const AppBackGuard(child: QuestionCorrectionScreen())),
      GoRoute(
          path: '/capture/save-confirmation',
          builder: (context, state) =>
              const AppBackGuard(child: QuestionSaveConfirmationScreen())),
      GoRoute(
          path: '/capture/split-confirmation',
          builder: (context, state) =>
              const AppBackGuard(child: QuestionSplitConfirmationScreen())),
      GoRoute(
          path: '/analysis/loading',
          builder: (context, state) =>
              const AppBackGuard(child: AnalysisLoadingScreen())),
      GoRoute(
          path: '/analysis/result',
          builder: (context, state) =>
              const AppBackGuard(child: AnalysisResultScreen())),
      GoRoute(
        path: '/analysis/text-correction',
        builder: (context, state) =>
            const AppBackGuard(child: QuestionTextCorrectionScreen()),
      ),
      GoRoute(
          path: '/exercise/practice',
          builder: (context, state) =>
              const AppBackGuard(child: ExercisePracticeScreen())),
      GoRoute(
          path: '/review',
          builder: (context, state) => const ReviewQueueScreen()),
      GoRoute(
          path: '/quiz',
          builder: (context, state) => const RandomQuizScreen()),
      GoRoute(
          path: '/notebook/question/:id',
          builder: (context, state) => const AppBackGuard(
              fallback: '/notebook', child: QuestionDetailScreen())),
    ],
  );

  // Defer onboarding check to avoid blocking startup
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      final onboardingDone = await settingsRepo.getString('onboarding_done');
      if (onboardingDone == null) {
        router.go('/onboarding');
      }
    } catch (_) {}
  });

  runApp(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settingsRepo),
        questionRepositoryProvider.overrideWithValue(questionRepo),
        reviewLogRepositoryProvider.overrideWithValue(reviewLogRepo),
        folderRepositoryProvider.overrideWithValue(folderRepo),
        aiConversationRepositoryProvider.overrideWithValue(aiConversationRepo),
        analysisJobRepositoryProvider.overrideWithValue(analysisJobRepo),
        aiAnalysisServiceProvider.overrideWithValue(aiService),
        questionAnalysisCoordinatorProvider
            .overrideWithValue(questionAnalysisCoordinator),
        aiLearningTaskCoordinatorProvider
            .overrideWithValue(aiLearningTaskCoordinator),
        imageStorageServiceProvider.overrideWithValue(ImageStorageService()),
      ],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp.router(
          title: 'AI错题本',
          // 用缓存版：主题对象只构建一次，避免每次 rebuild 重算两套主题
          theme: lightTheme(),
          darkTheme: darkTheme(),
          themeMode: ref.watch(themeModeProvider),
          // 换肤必须瞬时完成（Duration.zero = 一帧重建）。
          // 之前配成 280ms 让整个 App 逐帧重算主题，同时分段按钮的
          // AnimatedContainer 目标色（context.colors.surface）也在逐帧变，
          // 它自己的补间被每帧重启，两套动画打架 → 肉眼可见掉帧。
          // 现在主题一帧切完，只由按钮自己那一小块做颜色过渡。
          themeAnimationDuration: Duration.zero,
          routerConfig: router,
          debugShowCheckedModeBanner: false,
        ),
      ),
    ),
  );

  unawaited(analysisJobExecutor.initialize());

  // 到期时自动备份（默认每 7 天一次，保留最近 3 份），失败不影响启动
  unawaited(BackupHousekeeping(
    settingsRepository: settingsRepo,
    questionRepository: questionRepo,
    reviewLogRepository: reviewLogRepo,
    answerImageService: AnswerImageService(),
    folderRepository: folderRepo,
  ).runIfDue());
}

/// 底部悬浮胶囊导航：宽屏平板下三个入口聚拢居中，拇指更容易够到，
/// 选中项用浅色胶囊 + 实心图标 + 主色文字区分，切换带轻触觉反馈。
class ScaffoldWithNavBar extends StatelessWidget {
  const ScaffoldWithNavBar({required this.navigationShell, super.key});
  final StatefulNavigationShell navigationShell;

  static const List<_NavSpec> _specs = <_NavSpec>[
    _NavSpec(
      label: '首页',
      icon: CupertinoIcons.house,
      selectedIcon: CupertinoIcons.house_fill,
    ),
    _NavSpec(
      label: '错题本',
      icon: CupertinoIcons.book,
      selectedIcon: CupertinoIcons.book_fill,
    ),
    _NavSpec(
      label: '设置',
      icon: CupertinoIcons.gear,
      selectedIcon: CupertinoIcons.gear_solid,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = context.colors;
    return Scaffold(
      // 让页面内容真正延伸/滚动到悬浮胶囊下方，多露出一截画面
      extendBody: true,
      // 外层 shell 不再自己避让键盘：否则外层缩一次、内页自己的 Scaffold
      // 又按同一份 viewInsets 再缩一次，键盘一弹内容高度被减成 0 整页发白。
      // 键盘避让交给各 tab 页面自己的 Scaffold；外层 dock 在键盘弹出时被键盘盖住。
      resizeToAvoidBottomInset: false,
      // extendBody 会把底部 dock 高度写进 MediaQuery.bottom，页面根部的 SafeArea
      // 会把内容顶到 dock 上方，看起来仍像一整条底栏；这里去掉底部 padding。
      body: MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: _TabSwitchAnimator(
          index: navigationShell.currentIndex,
          child: navigationShell,
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 10, top: 4),
        child: Center(
          heightFactor: 1,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: context.hairline),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(
                      alpha: context.isDarkMode ? 0.32 : 0.08),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List<Widget>.generate(_specs.length, (int index) {
                final bool selected = navigationShell.currentIndex == index;
                return _PillNavItem(
                  spec: _specs[index],
                  selected: selected,
                  onTap: () {
                    if (selected) return;
                    HapticFeedback.selectionClick();
                    navigationShell.goBranch(index);
                  },
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底部导航切换分支时给内容一层轻量的淡入 + 上滑，避免生硬闪切。
class _TabSwitchAnimator extends StatefulWidget {
  const _TabSwitchAnimator({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_TabSwitchAnimator> createState() => _TabSwitchAnimatorState();
}

class _TabSwitchAnimatorState extends State<_TabSwitchAnimator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );

  /// 只对位移做补间，不再给整棵子树加透明度。
  ///
  /// 原来这里是 FadeTransition(0.45 → 1) 包住整个 tab 页面：错题本有
  /// 几十条卡片 + 每张卡的缩略图，整屏做 alpha 混合意味着这些图层
  /// 每帧都要重新合成，切 tab 明显掉帧。位移是纯变换，交给合成器就够。
  late final Animation<Offset> _slide =
      Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).animate(
    CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
  );

  @override
  void didUpdateWidget(covariant _TabSwitchAnimator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(position: _slide, child: widget.child);
  }
}

class _NavSpec {
  const _NavSpec({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _PillNavItem extends StatelessWidget {
  const _PillNavItem({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final _NavSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = context.colors;
    final Color fg = selected ? colors.primary : context.secondaryText;
    return Semantics(
      selected: selected,
      button: true,
      label: spec.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            // 选中底色瞬时切换：AnimationController 只驱动尺寸/布局类动画时
            // 才划算。换肤瞬间这个颜色会跟着主题变，若再做补间，
            // 目标色每帧都在变，补间被反复重启，反而抖。
            decoration: BoxDecoration(
              color: selected
                  ? colors.primary.withValues(
                      alpha: context.isDarkMode ? 0.22 : 0.10)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(selected ? spec.selectedIcon : spec.icon,
                    size: 22, color: fg),
                const SizedBox(width: 6),
                Text(
                  spec.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: fg,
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
