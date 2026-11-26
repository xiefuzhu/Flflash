import 'package:flutter/widgets.dart';

import '../prism.dart';

/// Reusable empty or onboarding state card styled with `prism_ui` surfaces.
class EmptyStateCard extends StatelessWidget {
  const EmptyStateCard({
    super.key,
    required this.title,
    this.description,
    this.glyph,
    this.primaryAction,
    this.secondaryAction,
    this.maxWidth = 460,
  });

  final String title;
  final String? description;
  final Glyph? glyph;
  final Widget? primaryAction;
  final Widget? secondaryAction;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Card(
          inert: true,
          radius: AppCorner.xl,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (glyph case final iconGlyph?) ...[
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: colorScheme.primaryContainer,
                    shape: AppShape.lg,
                  ),
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: Center(
                      child: GlyphIcon(
                        iconGlyph,
                        size: 28,
                        fill: 0.2,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTextStyle.title3
                    .of(context)
                    .copyWith(color: colorScheme.onSurface),
              ),
              if (description case final desc? when desc.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  desc,
                  textAlign: TextAlign.center,
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ],
              if (primaryAction != null || secondaryAction != null) ...[
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    ?primaryAction,
                    ?secondaryAction,
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
