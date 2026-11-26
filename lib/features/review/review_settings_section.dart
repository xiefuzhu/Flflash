import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/contracts.dart';
import '../../core/models/models.dart';
import '../../ui/prism.dart';
import '../../ui/widgets/widgets.dart';

/// Slot builder entrypoint compatible with `reviewSettingsSectionBuilderProvider`.
Widget buildReviewSettingsSection(BuildContext context) {
  return const ReviewSettingsSection();
}

/// Settings section configuring the per-deck daily newly-introduced card limit
/// (`0..100`, default `20`) persisted via [ReviewRepository].
class ReviewSettingsSection extends ConsumerStatefulWidget {
  const ReviewSettingsSection({super.key});

  @override
  ConsumerState<ReviewSettingsSection> createState() =>
      _ReviewSettingsSectionState();
}

class _ReviewSettingsSectionState extends ConsumerState<ReviewSettingsSection> {
  static const List<int> _presetLimits = <int>[0, 10, 20, 30, 50, 100];

  int _currentLimit = kDefaultDailyNewCardsPerDeck;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInitialLimit());
  }

  Future<void> _loadInitialLimit() async {
    try {
      final repo = ref.read(reviewRepositoryProvider);
      final limit = await repo.getDailyNewCardsPerDeck();
      if (!mounted) {
        return;
      }
      setState(() {
        _currentLimit = limit.clamp(
          kMinDailyNewCardsPerDeck,
          kMaxDailyNewCardsPerDeck,
        );
        _loaded = true;
      });
    } on UnimplementedError {
      if (!mounted) {
        return;
      }
      setState(() {
        _loaded = true;
      });
    }
  }

  Future<void> _applyLimit(int rawLimit, {bool persist = true}) async {
    final clamped = rawLimit.clamp(
      kMinDailyNewCardsPerDeck,
      kMaxDailyNewCardsPerDeck,
    );
    setState(() {
      _currentLimit = clamped;
    });
    if (!persist) {
      return;
    }
    try {
      await ref
          .read(reviewRepositoryProvider)
          .setDailyNewCardsPerDeck(clamped);
    } on UnimplementedError {
      // Ignore if repository is not yet overridden in isolated shell smoke tests.
    }
  }

  @override
  Widget build(BuildContext context) {
    final badgeText =
        _currentLimit == 0 ? '暂停引入新卡（0 张）' : '每组每日 $_currentLimit 张';

    return Card(
      key: const ValueKey<String>('review_settings_daily_new_card'),
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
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
                    Text('每组每日新卡上限', style: context.listTitleStyle),
                    Text(
                      '限制每个卡组在单个逻辑学习日（04:00 起）最多引入的新卡张数，不影响学习中与到期复习卡。',
                      style: context.listCaptionStyle,
                    ),
                  ],
                ),
              ),
              StatBadge(
                key: const ValueKey<String>('review_settings_limit_badge'),
                label: badgeText,
                tone: _currentLimit == 0
                    ? StatBadgeTone.warning
                    : StatBadgeTone.primary,
              ),
            ],
          ),
          Slider(
            key: const ValueKey<String>('review_settings_limit_slider'),
            min: kMinDailyNewCardsPerDeck.toDouble(),
            max: kMaxDailyNewCardsPerDeck.toDouble(),
            divisions: kMaxDailyNewCardsPerDeck - kMinDailyNewCardsPerDeck,
            value: _currentLimit.toDouble(),
            label: '$_currentLimit',
            onChanged: _loaded
                ? (val) => unawaited(_applyLimit(val.round(), persist: false))
                : null,
            onChangeEnd: _loaded
                ? (val) => unawaited(_applyLimit(val.round(), persist: true))
                : null,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in _presetLimits)
                Chip(
                  key: ValueKey<String>('review_settings_preset_$preset'),
                  label: preset == 0 ? '0（仅复习）' : '$preset 张',
                  selected: _currentLimit == preset,
                  onPressed: _loaded
                      ? () => unawaited(_applyLimit(preset, persist: true))
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
