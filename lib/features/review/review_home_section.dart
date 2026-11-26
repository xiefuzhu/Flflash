import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/contracts.dart';
import '../../core/models/models.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';

/// Stream provider watching aggregated study progress for the Home screen.
final reviewTodayProgressProvider = StreamProvider.autoDispose<TodayProgress>((
  ref,
) {
  final repo = ref.watch(reviewRepositoryProvider);
  return repo.watchTodayProgress();
});

/// Slot builder entrypoint compatible with `reviewHomeSectionBuilderProvider`.
Widget buildReviewHomeSection(BuildContext context) {
  return const ReviewHomeSection();
}

/// Home screen review section rendering:
/// 1. Active session resume banner ("继续上次复习（还需 X 次）") when an
///    unfinished session exists
/// 2. Today's study overview metrics ("今日学习中 N 张 · 还需 M 次",
///    "到期复习 K 张", "明天到期 J 张") and the "今日全部待复习" quick launcher
class ReviewHomeSection extends ConsumerWidget {
  const ReviewHomeSection({super.key});

  Future<void> _handleResumeActive(BuildContext context, WidgetRef ref) async {
    final banner = BannerHost.maybeOf(context);
    try {
      await ref.read(appFeatureLauncherProvider).resumeActiveReview(context);
    } on UnimplementedError {
      banner?.show(
        '复习导航入口将在集成阶段连接。',
        level: BannerLevel.info,
      );
    }
  }

  Future<void> _handleStartAllDue(BuildContext context, WidgetRef ref) async {
    final banner = BannerHost.maybeOf(context);
    try {
      await ref.read(appFeatureLauncherProvider).openAllDueReview(context);
    } on UnimplementedError {
      banner?.show(
        '全局待复习入口将在集成阶段连接。',
        level: BannerLevel.info,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progressAsync = ref.watch(reviewTodayProgressProvider);

    return progressAsync.when(
      data: (progress) => _buildLoaded(context, ref, progress),
      loading: () => _buildLoaded(context, ref, const TodayProgress()),
      error: (err, _) => Card(
        inert: true,
        isError: true,
        radius: AppCorner.lg,
        padding: const EdgeInsets.all(16),
        child: Text('读取今日学习进度失败：$err'),
      ),
    );
  }

  Widget _buildLoaded(
    BuildContext context,
    WidgetRef ref,
    TodayProgress progress,
  ) {
    final activeSession = progress.activeSession;
    final hasActive = activeSession != null && !activeSession.isCompleted;
    final totalDueToday = progress.totalDueTodayCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (hasActive)
          Card(
            key: const ValueKey<String>('review_home_resume_banner'),
            radius: AppCorner.lg,
            onPressed: () => unawaited(_handleResumeActive(context, ref)),
            child: ListRow(
              leading: const GlyphIcon(AppGlyphs.play),
              title: Text(
                '继续上次复习（还需 ${activeSession.remainingOperations} 次）',
              ),
              subtitle: Text(_describeActiveSession(activeSession)),
              trailing: const StatBadge(
                label: '继续',
                tone: StatBadgeTone.primary,
              ),
            ),
          ),
        Card(
          key: const ValueKey<String>('review_home_overview_card'),
          inert: true,
          radius: AppCorner.lg,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text('今日复习进度', style: context.listTitleStyle),
                        Text(
                          '今日学习中 ${progress.learningCardCount} 张 · 还需 ${progress.learningRemainingReps} 次',
                          key: const ValueKey<String>(
                            'review_home_learning_summary_text',
                          ),
                          style: context.listSubtitleStyle,
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    key: const ValueKey<String>('review_home_all_due_button'),
                    onPressed: totalDueToday > 0
                        ? () => unawaited(_handleStartAllDue(context, ref))
                        : null,
                    icon: const GlyphIcon(AppGlyphs.play, size: 16),
                    label: Text(
                      totalDueToday > 0
                          ? '今日全部待复习（$totalDueToday）'
                          : '今日全部待复习',
                    ),
                  ),
                ],
              ),
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: StatMetricTile(
                      label: '今日学习中',
                      value: '${progress.learningCardCount} 张',
                      caption: '还需 ${progress.learningRemainingReps} 次记住',
                      tone: progress.learningCardCount > 0
                          ? StatBadgeTone.primary
                          : StatBadgeTone.neutral,
                    ),
                  ),
                  Expanded(
                    child: StatMetricTile(
                      label: '到期复习',
                      value: '${progress.dueReviewCardCount} 张',
                      caption: '已毕业到期卡',
                      tone: progress.dueReviewCardCount > 0
                          ? StatBadgeTone.success
                          : StatBadgeTone.neutral,
                    ),
                  ),
                  Expanded(
                    child: StatMetricTile(
                      label: '明天到期',
                      value: '${progress.tomorrowDueCardCount} 张',
                      caption: '明日 04:00 起',
                      tone: StatBadgeTone.neutral,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _describeActiveSession(ReviewSessionSnapshot session) {
    final scopeText = switch (session.scopeType) {
      ReviewScopeType.deck => '卡组正式复习',
      ReviewScopeType.allDue => '今日全部待复习',
      ReviewScopeType.practice => '自由加练',
    };
    final deckName = session.deckName ?? session.currentCardDeckName;
    if (deckName != null && deckName.trim().isNotEmpty) {
      return '$scopeText · $deckName';
    }
    return scopeText;
  }
}
