import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/button.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/measure.dart';
import 'package:prism_ui/metrics.dart';
import 'package:prism_ui/models.dart';
import 'package:prism_ui/navigation_dock.dart';
import 'package:prism_ui/scaffold.dart';
import 'package:prism_ui/typography.dart';

// Re-export all Flutter 3.47-compatible `prism_ui` modules while omitting
// `prism_list.dart`, `list.dart`, `animated_entries.dart`,
// `collapsible_section.dart`, `keyed_animated_list.dart`, and
// `route_motion_hold.dart` (which reference removed `ScrollCacheExtent`).
export 'package:prism_ui/activate_box.dart';
export 'package:prism_ui/animated_visibility.dart';
export 'package:prism_ui/app.dart';
export 'package:prism_ui/banner.dart';
export 'package:prism_ui/bar_item_presence.dart';
export 'package:prism_ui/builder.dart';
export 'package:prism_ui/button.dart';
export 'package:prism_ui/card.dart';
export 'package:prism_ui/card_surface.dart';
export 'package:prism_ui/caret_popup.dart';
export 'package:prism_ui/checkbox.dart';
export 'package:prism_ui/chip.dart';
export 'package:prism_ui/color.dart';
export 'package:prism_ui/common_button.dart';
export 'package:prism_ui/context.dart';
export 'package:prism_ui/context_menu.dart';
export 'package:prism_ui/deferred_push.dart';
export 'package:prism_ui/dialog.dart';
export 'package:prism_ui/disabled_mask.dart';
export 'package:prism_ui/divider.dart';
export 'package:prism_ui/drag_back.dart';
export 'package:prism_ui/edit_menu.dart';
export 'package:prism_ui/effect.dart';
export 'package:prism_ui/fade_box.dart';
export 'package:prism_ui/fade_through.dart';
export 'package:prism_ui/focus.dart';
export 'package:prism_ui/font.dart';
export 'package:prism_ui/foot_bar.dart';
export 'package:prism_ui/form_sheet.dart';
export 'package:prism_ui/goo.dart';
export 'package:prism_ui/icons/icons.dart';
export 'package:prism_ui/inherited.dart';
export 'package:prism_ui/input.dart';
export 'package:prism_ui/item_position.dart';
export 'package:prism_ui/keep_scope.dart';
export 'package:prism_ui/keyboard.dart';
export 'package:prism_ui/keyboard_inset_hold.dart';
export 'package:prism_ui/l10n.dart';
export 'package:prism_ui/linear_progress.dart';
export 'package:prism_ui/liquid_glass.dart';
export 'package:prism_ui/list_row.dart';
export 'package:prism_ui/loading.dart';
export 'package:prism_ui/measure.dart';
export 'package:prism_ui/metrics.dart';
export 'package:prism_ui/models.dart';
export 'package:prism_ui/motion.dart';
export 'package:prism_ui/navigation_bar.dart';
export 'package:prism_ui/navigation_dock.dart';
export 'package:prism_ui/navigator.dart';
export 'package:prism_ui/navigator_resizable.dart';
export 'package:prism_ui/null_status.dart';
export 'package:prism_ui/page_transition.dart';
export 'package:prism_ui/paged_sheet.dart';
export 'package:prism_ui/pop_scope.dart';
export 'package:prism_ui/popup.dart';
export 'package:prism_ui/press_region.dart';
export 'package:prism_ui/press_sparkle.dart';
export 'package:prism_ui/press_surface.dart';
export 'package:prism_ui/scaffold.dart';
export 'package:prism_ui/scroll.dart';
export 'package:prism_ui/scroll_behavior.dart';
export 'package:prism_ui/search_field.dart';
export 'package:prism_ui/segmented_control.dart';
export 'package:prism_ui/selectable_text.dart';
export 'package:prism_ui/selection_mark.dart';
export 'package:prism_ui/shape.dart';
export 'package:prism_ui/sheet.dart';
export 'package:prism_ui/sheet_header.dart';
export 'package:prism_ui/sheet_navigator.dart';
export 'package:prism_ui/side_sheet.dart';
export 'package:prism_ui/sidebar.dart';
export 'package:prism_ui/skeleton.dart';
export 'package:prism_ui/slider.dart';
export 'package:prism_ui/snap_sheet.dart';
export 'package:prism_ui/surface.dart';
export 'package:prism_ui/switch.dart';
export 'package:prism_ui/tab_view.dart';
export 'package:prism_ui/table_layout.dart';
export 'package:prism_ui/text.dart';
export 'package:prism_ui/text_field.dart';
export 'package:prism_ui/text_loupe.dart';
export 'package:prism_ui/text_selection_controls.dart';
export 'package:prism_ui/text_selection_menu.dart';
export 'package:prism_ui/text_style.dart';
export 'package:prism_ui/theme.dart';
export 'package:prism_ui/theme_cross_fade.dart';
export 'package:prism_ui/theme_data.dart';
export 'package:prism_ui/tooltip.dart';
export 'package:prism_ui/typography.dart';
export 'package:prism_ui/view_scope.dart';

/// Drop-in replacement for `prism_ui` `ListHeader` without pulling in
/// `prism_list.dart`.
class ListHeader extends StatelessWidget {
  const ListHeader({
    super.key,
    required this.title,
    this.caption,
    this.padding,
    this.actions = const <IconButtonData>[],
    this.trailing,
  });

  static const TonalButtonSize _actionSize = TonalButtonSize.section;
  static const double _actionsGap = 6.0;

  final String title;
  final String? caption;
  final List<IconButtonData> actions;
  final Widget? trailing;
  final EdgeInsets? padding;

  Widget _buildActions() {
    final grouped = actions.length > 1 ? actions.take(2) : null;
    return TonalButtonTheme(
      size: _actionSize,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: appBarActionSpace,
        children: [
          if (grouped != null)
            TonalButtonGroup(
              size: _actionSize,
              children: [
                for (final data in grouped) AppBarActionButton(data: data),
              ],
            ),
          for (final data in actions.skip(grouped?.length ?? 0))
            ElasticPress(
              enabled: !data.isLoading && data.onPressed != null,
              child: AppBarActionButton(data: data),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolvedPadding = padding ?? listHeaderPaddingOf(context);
    final lineHeight = MeasureScope.of(context).textHeight(
      AppTextStyle.headline,
    );
    final subCaption = caption;
    final overhang = subCaption == null
        ? (_actionSize.button - lineHeight) / 2
        : 0.0;
    final titleText = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.headline
          .of(context)
          .copyWith(color: context.colorScheme.onSurfaceVariant),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        resolvedPadding.left,
        math.max(0, resolvedPadding.top - overhang),
        resolvedPadding.right,
        math.max(_actionsGap, resolvedPadding.bottom - overhang),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: _actionSize.button),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: subCaption == null
                  ? titleText
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        titleText,
                        Text(subCaption, style: context.listCaptionStyle),
                      ],
                    ),
            ),
            ?trailing,
            if (actions.isNotEmpty) _buildActions(),
          ],
        ),
      ),
    );
  }
}
