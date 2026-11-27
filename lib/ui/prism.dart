import 'dart:math' as math;
import 'dart:ui' show clampDouble, lerpDouble;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/button.dart';
import 'package:prism_ui/card_surface.dart';
import 'package:prism_ui/common_button.dart'
    show ButtonStyle, ButtonTheme, ButtonThemeData;
import 'package:prism_ui/context.dart';
import 'package:prism_ui/measure.dart';
import 'package:prism_ui/metrics.dart';
import 'package:prism_ui/models.dart';
import 'package:prism_ui/navigation_dock.dart';
import 'package:prism_ui/press_surface.dart';
import 'package:prism_ui/scaffold.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/theme_data.dart';
import 'package:prism_ui/tooltip.dart';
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
export 'package:prism_ui/common_button.dart'
    hide FilledButton, OutlinedButton, TextButton;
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

// ============================================================================
// Safe Label Buttons (guards against re-entrant WidgetStatesController updates
// during PressSurface.didUpdateWidget when a button disables itself on tap)
// ============================================================================

Color _fadedButtonColor(Color color, double opacity) =>
    color.withAlpha((255 * opacity).round());

typedef _LabelColors = ({
  WidgetStateProperty<Color?> foreground,
  WidgetStateProperty<Color?> background,
  WidgetStateProperty<BorderSide?>? side,
  bool ringStandsOff,
});

EdgeInsetsGeometry _scaledButtonPadding(
  EdgeInsetsGeometry geometry1x,
  EdgeInsetsGeometry geometry2x,
  EdgeInsetsGeometry geometry3x,
  double textScale,
) => switch (textScale) {
  <= 1 => geometry1x,
  < 2 => EdgeInsetsGeometry.lerp(geometry1x, geometry2x, textScale - 1)!,
  < 3 => EdgeInsetsGeometry.lerp(geometry2x, geometry3x, textScale - 2)!,
  _ => geometry3x,
};

WidgetStateProperty<Color?> _disabledOrButtonColor(
  ColorScheme colors,
  Color enabled,
) => WidgetStateProperty.resolveWith(
  (states) => states.contains(WidgetState.disabled)
      ? _fadedButtonColor(colors.onSurface, 0.38)
      : enabled,
);

EdgeInsetsGeometry _filledButtonPaddingOf(bool withIcon, double textScale) =>
    withIcon
    ? _scaledButtonPadding(
        const EdgeInsetsDirectional.fromSTEB(16, 0, 24, 0),
        const EdgeInsetsDirectional.fromSTEB(8, 0, 12, 0),
        const EdgeInsetsDirectional.fromSTEB(4, 0, 6, 0),
        textScale,
      )
    : _scaledButtonPadding(
        const EdgeInsets.symmetric(horizontal: 24),
        const EdgeInsets.symmetric(horizontal: 12),
        const EdgeInsets.symmetric(horizontal: 6),
        textScale,
      );

abstract class _SafeLabelButton extends StatelessWidget {
  const _SafeLabelButton({
    super.key,
    required this.onPressed,
    this.style,
    required this.child,
  }) : icon = null;

  const _SafeLabelButton.icon({
    super.key,
    required this.onPressed,
    this.style,
    required Widget this.icon,
    required Widget label,
  }) : child = label;

  final VoidCallback? onPressed;
  final ButtonStyle? style;
  final Widget? icon;
  final Widget child;

  ButtonStyle? _themeStyleOf(ButtonThemeData theme);

  _LabelColors _colorsOf(ColorScheme colors);

  EdgeInsetsGeometry _paddingOf(double textScale);

  ButtonStyle _defaultsOf(BuildContext context) {
    final theme = Theme.of(context);
    final textStyle = AppTextStyle.subheadline.of(context, emphasized: true);
    final textScale =
        MediaQuery.textScalerOf(context).scale(textStyle.fontSize ?? 14) / 14;
    final colors = _colorsOf(theme.colorScheme);
    return ButtonStyle(
      foregroundColor: colors.foreground,
      backgroundColor: colors.background,
      textStyle: textStyle,
      side: colors.side,
      shape: AppShape.full,
      padding: _paddingOf(textScale),
      minimumSize: const Size(64, 40),
      maximumSize: Size.infinite,
      iconSize: 18,
      visualDensity: theme.visualDensity,
      tapTargetSize: theme.tapTargetSize,
      pressLook: PressLook.tint,
      ringStandsOff: colors.ringStandsOff,
    );
  }

  @override
  Widget build(BuildContext context) {
    var content = child;
    if (icon case final icon?) {
      final scale =
          clampDouble(
            MediaQuery.textScalerOf(
                  context,
                ).scale(style?.textStyle?.fontSize ?? 14) /
                14,
            1,
            2,
          ) -
          1;
      content = Row(
        mainAxisSize: MainAxisSize.min,
        spacing: lerpDouble(8, 4, scale)!,
        children: [
          icon,
          Flexible(child: child),
        ],
      );
    }
    return _SafeStyledButton(
      style: style,
      themeStyle: _themeStyleOf(ButtonTheme.of(context)),
      defaults: _defaultsOf(context),
      onPressed: onPressed,
      selected: false,
      tooltip: null,
      child: content,
    );
  }
}

class TextButton extends _SafeLabelButton {
  const TextButton({
    super.key,
    required super.onPressed,
    super.style,
    required super.child,
  });

  const TextButton.icon({
    super.key,
    required super.onPressed,
    super.style,
    required super.icon,
    required super.label,
  }) : super.icon();

  @override
  ButtonStyle? _themeStyleOf(ButtonThemeData theme) => theme.text;

  @override
  _LabelColors _colorsOf(ColorScheme colors) => (
    foreground: _disabledOrButtonColor(colors, colors.primary),
    background: const WidgetStatePropertyAll(Colors.transparent),
    side: null,
    ringStandsOff: false,
  );

  @override
  EdgeInsetsGeometry _paddingOf(double textScale) => icon == null
      ? _scaledButtonPadding(
          const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          const EdgeInsets.symmetric(horizontal: 8),
          const EdgeInsets.symmetric(horizontal: 4),
          textScale,
        )
      : _scaledButtonPadding(
          const EdgeInsetsDirectional.fromSTEB(12, 8, 16, 8),
          const EdgeInsets.symmetric(horizontal: 4),
          const EdgeInsets.symmetric(horizontal: 4),
          textScale,
        );
}

class FilledButton extends _SafeLabelButton {
  const FilledButton({
    super.key,
    required super.onPressed,
    super.style,
    required super.child,
  });

  const FilledButton.icon({
    super.key,
    required super.onPressed,
    super.style,
    required super.icon,
    required super.label,
  }) : super.icon();

  @override
  ButtonStyle? _themeStyleOf(ButtonThemeData theme) => theme.filled;

  @override
  _LabelColors _colorsOf(ColorScheme colors) => (
    foreground: _disabledOrButtonColor(colors, colors.onPrimary),
    background: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? _fadedButtonColor(colors.onSurface, 0.12)
          : colors.primary,
    ),
    side: null,
    ringStandsOff: true,
  );

  @override
  EdgeInsetsGeometry _paddingOf(double textScale) =>
      _filledButtonPaddingOf(icon != null, textScale);
}

class OutlinedButton extends _SafeLabelButton {
  const OutlinedButton({
    super.key,
    required super.onPressed,
    super.style,
    required super.child,
  });

  const OutlinedButton.icon({
    super.key,
    required super.onPressed,
    super.style,
    required super.icon,
    required super.label,
  }) : super.icon();

  @override
  ButtonStyle? _themeStyleOf(ButtonThemeData theme) => theme.outlined;

  @override
  _LabelColors _colorsOf(ColorScheme colors) => (
    foreground: _disabledOrButtonColor(colors, colors.primary),
    background: const WidgetStatePropertyAll(Colors.transparent),
    side: WidgetStateProperty.resolveWith(
      (states) => BorderSide(
        color: states.contains(WidgetState.disabled)
            ? _fadedButtonColor(colors.onSurface, 0.12)
            : colors.outline,
      ),
    ),
    ringStandsOff: false,
  );

  @override
  EdgeInsetsGeometry _paddingOf(double textScale) =>
      _filledButtonPaddingOf(icon != null, textScale);
}

class _SafeStyledButton extends StatefulWidget {
  const _SafeStyledButton({
    required this.style,
    required this.themeStyle,
    required this.defaults,
    required this.onPressed,
    required this.selected,
    required this.tooltip,
    required this.child,
  });

  final ButtonStyle? style;
  final ButtonStyle? themeStyle;
  final ButtonStyle defaults;
  final VoidCallback? onPressed;
  final bool selected;
  final String? tooltip;
  final Widget child;

  @override
  State<_SafeStyledButton> createState() => _SafeStyledButtonState();
}

class _SafeStyledButtonState extends State<_SafeStyledButton> {
  final _states = WidgetStatesController();
  bool _postFrameScheduled = false;

  @override
  void initState() {
    super.initState();
    _syncStates();
    _states.addListener(_handleStates);
  }

  @override
  void didUpdateWidget(_SafeStyledButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncStates();
  }

  @override
  void dispose() {
    _states.removeListener(_handleStates);
    _states.dispose();
    super.dispose();
  }

  void _syncStates() {
    final disabled = widget.onPressed == null;
    if (disabled) {
      _states.update(WidgetState.pressed, false);
      _states.update(WidgetState.hovered, false);
    }
    _states
      ..update(WidgetState.disabled, disabled)
      ..update(WidgetState.selected, widget.selected);
  }

  void _handleStates() {
    if (!mounted) {
      return;
    }
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (!_postFrameScheduled) {
        _postFrameScheduled = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _postFrameScheduled = false;
          if (mounted) {
            setState(() {});
          }
        });
      }
      return;
    }
    setState(() {});
  }

  T? _resolve<T>(T? Function(ButtonStyle? style) property) =>
      property(widget.style) ??
      property(widget.themeStyle) ??
      property(widget.defaults);

  T? _resolveFor<T>(
    WidgetStateProperty<T?>? Function(ButtonStyle? style) property,
  ) {
    final states = _states.value;
    return property(widget.style)?.resolve(states) ??
        property(widget.themeStyle)?.resolve(states) ??
        property(widget.defaults)?.resolve(states);
  }

  bool get _stylesHover {
    final hovered = {..._states.value, WidgetState.hovered};
    final overlay =
        widget.style?.overlayColor?.resolve(hovered) ??
        widget.themeStyle?.overlayColor?.resolve(hovered) ??
        widget.defaults.overlayColor?.resolve(hovered);
    return overlay != null && overlay.a > 0;
  }

  BoxConstraints _constraintsOf(VisualDensity density) {
    final minimum = _resolve((style) => style?.minimumSize)!;
    final maximum = _resolve((style) => style?.maximumSize)!;
    var constraints = density.effectiveConstraints(
      BoxConstraints(
        minWidth: minimum.width,
        minHeight: minimum.height,
        maxWidth: maximum.width,
        maxHeight: maximum.height,
      ),
    );
    if (_resolve((style) => style?.fixedSize) case final fixed?) {
      final size = constraints.constrain(fixed);
      if (size.width.isFinite) {
        constraints = constraints.copyWith(
          minWidth: size.width,
          maxWidth: size.width,
        );
      }
      if (size.height.isFinite) {
        constraints = constraints.copyWith(
          minHeight: size.height,
          maxHeight: size.height,
        );
      }
    }
    return constraints;
  }

  @override
  Widget build(BuildContext context) {
    final density = _resolve((style) => style?.visualDensity)!;
    final adjustment = density.baseSizeAdjustment;
    final dx = math.max(0.0, adjustment.dx);
    final padding = _resolve((style) => style?.padding)!
        .add(EdgeInsets.fromLTRB(dx, adjustment.dy, dx, adjustment.dy))
        .clamp(EdgeInsets.zero, EdgeInsetsGeometry.infinity)
        .resolve(Directionality.of(context));
    final tapTarget = switch (_resolve((style) => style?.tapTargetSize)!) {
      TapTargetSize.padded => Size(
        kMinInteractiveDimension + adjustment.dx,
        kMinInteractiveDimension + adjustment.dy,
      ),
      TapTargetSize.shrinkWrap => Size.zero,
    };
    final background = _resolveFor((style) => style?.backgroundColor);
    final overlay = _resolveFor((style) => style?.overlayColor);
    final fill = overlay == null || overlay.a == 0
        ? background ?? Colors.transparent
        : Color.alphaBlend(overlay, background ?? Colors.transparent);
    final backgroundBuilder = _resolve((style) => style?.backgroundBuilder);
    Widget content = Padding(
      padding: padding,
      child: Align(widthFactor: 1, heightFactor: 1, child: widget.child),
    );
    if (backgroundBuilder != null) {
      content = backgroundBuilder(context, _states.value, content);
    }
    if (widget.tooltip case final tooltip?) {
      content = Tooltip(message: tooltip, child: content);
    }
    return PressSurface(
      fill: fill,
      shape: _resolve((style) => style?.shape)!,
      look: _resolve((style) => style?.pressLook)!,
      side: _resolveFor((style) => style?.side) ?? BorderSide.none,
      ringStandsOff: _resolve((style) => style?.ringStandsOff)!,
      foreground: _resolveFor((style) => style?.foregroundColor),
      iconSize: _resolve((style) => style?.iconSize),
      textStyle: _resolve((style) => style?.textStyle),
      minimum: _constraintsOf(density),
      tapTarget: tapTarget,
      onPressed: widget.onPressed,
      selected: widget.selected,
      statesController: _states,
      reportsHover: true,
      showsHover: !_stylesHover,
      childFills: true,
      clipsChild: backgroundBuilder != null,
      child: content,
    );
  }
}
