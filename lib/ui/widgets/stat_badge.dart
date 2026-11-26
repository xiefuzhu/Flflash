import 'package:flutter/widgets.dart';

import '../prism.dart';

/// Semantic color tone for [StatBadge] and [StatMetricTile].
enum StatBadgeTone {
  neutral,
  primary,
  success,
  warning,
  error,
}

/// Compact pill badge displaying a label and optional count using `prism_ui`
/// [TonalChip] color semantics.
class StatBadge extends StatelessWidget {
  const StatBadge({
    super.key,
    required this.label,
    this.count,
    this.tone = StatBadgeTone.neutral,
    this.onPressed,
  });

  final String label;
  final int? count;
  final StatBadgeTone tone;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final (background, foreground) = _resolveColors(context, colorScheme);
    final displayText = count == null ? label : '$label $count';

    return TonalChip(
      label: displayText,
      color: background,
      foregroundColor: foreground,
      onPressed: onPressed,
    );
  }

  (Color, Color) _resolveColors(BuildContext context, ColorScheme scheme) {
    return switch (tone) {
      StatBadgeTone.neutral => (
        context.raisedSurfaceLevel.colorOf(scheme),
        scheme.onSurfaceVariant,
      ),
      StatBadgeTone.primary => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      StatBadgeTone.success => (
        scheme.successContainer,
        scheme.onSuccessContainer,
      ),
      StatBadgeTone.warning => (
        scheme.warningContainer,
        scheme.onWarningContainer,
      ),
      StatBadgeTone.error => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
  }
}

/// Summary tile for numeric statistics (e.g. learning count, due count, new
/// cards) across Home, Decks, and CSV import preview.
class StatMetricTile extends StatelessWidget {
  const StatMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.tone = StatBadgeTone.neutral,
    this.onPressed,
  });

  final String label;
  final String value;
  final String? caption;
  final StatBadgeTone tone;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final valueColor = switch (tone) {
      StatBadgeTone.neutral => scheme.onSurface,
      StatBadgeTone.primary => scheme.primary,
      StatBadgeTone.success => scheme.success,
      StatBadgeTone.warning => scheme.warning,
      StatBadgeTone.error => scheme.error,
    };

    return Card(
      inert: onPressed == null,
      onPressed: onPressed,
      radius: AppCorner.lg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption1
                .of(context, emphasized: true)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.title2
                .of(context)
                .copyWith(color: valueColor),
          ),
          if (caption case final cap? when cap.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              cap,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption2
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}
