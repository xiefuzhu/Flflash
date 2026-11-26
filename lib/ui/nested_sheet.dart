import 'dart:async';

import 'package:flutter/widgets.dart';

import 'prism.dart';

/// Pushes a child page inside the active [NestedPagedSheet] when [context] is
/// already hosted in a [SheetPagesNavigator]; otherwise pushes a standard
/// [BaseNavigator] page route.
///
/// Because [PagedSheetRoute] maintains previous routes in the sheet's internal
/// [SheetPagesNavigator], input controllers, selections, and scroll positions
/// on earlier sheet pages stay intact when the child page pops.
Future<T?> pushNestedPage<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  if (isSheetPage(context)) {
    return Navigator.of(context).push<T>(
      PagedSheetRoute<T>(builder: builder),
    );
  }
  return BaseNavigator.push<T>(
    context,
    Builder(builder: builder),
  );
}

/// Opens a multi-page sheet using [NestedPagedSheet], or pushes a nested
/// [PagedSheetRoute] into the current sheet if [context] is already inside one.
///
/// On `< 640 px` (`isMobileView`), opens a draggable bottom snap sheet.
/// On desktop/tablet widths, opens a centered `440 px` [FormSheetRoute] when
/// [form] is `true` (default), or a modal side sheet when [form] is `false`.
Future<T?> showNestedSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool form = true,
  List<double> detents = snapSheetDetents,
  VoidCallback? onExit,
  FutureOr<void> Function(bool hasPushedPages)? onDismiss,
}) {
  if (isSheetPage(context)) {
    return Navigator.of(context).push<T>(
      PagedSheetRoute<T>(builder: builder),
    );
  }

  final props = SheetProps(
    backgroundColor: Colors.transparent,
    detents: detents,
  );

  Widget buildHostedSheet(BuildContext sheetContext) {
    final existingDismissScope = SheetDismissScope.of(sheetContext);
    final nested = NestedPagedSheet(
      builder: builder,
      onExit: onExit,
      onDismiss: onDismiss,
    );
    if (existingDismissScope != null) {
      return nested;
    }
    return _OwnedSheetDismissScope(child: nested);
  }

  if (form) {
    return showFormSheet<T>(
      context: context,
      props: props,
      builder: buildHostedSheet,
    );
  }
  return showSheet<T>(
    context: context,
    props: props,
    builder: buildHostedSheet,
  );
}

/// Opens an extended side-sheet / full-page flow backed by [NestedPagedSheet]
/// on desktop side sheets, or pushes into the active sheet if already nested.
Future<T?> showNestedExtend<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  ExtendProps props = const ExtendProps(),
  VoidCallback? onExit,
  FutureOr<void> Function(bool hasPushedPages)? onDismiss,
}) {
  if (isSheetPage(context)) {
    return Navigator.of(context).push<T>(
      PagedSheetRoute<T>(builder: builder),
    );
  }

  if (context.isMobileView || props.forceFull) {
    return BaseNavigator.push<T>(
      context,
      SheetProvider<T>(
        type: SheetType.page,
        child: Builder(builder: builder),
      ),
    );
  }

  return showSheet<T>(
    context: context,
    props: nestedPagedSheetProps,
    builder: (sheetContext) => _OwnedSheetDismissScope(
      child: NestedPagedSheet(
        builder: builder,
        onExit: onExit,
        onDismiss: onDismiss,
      ),
    ),
  );
}

class _OwnedSheetDismissScope extends StatefulWidget {
  const _OwnedSheetDismissScope({required this.child});

  final Widget child;

  @override
  State<_OwnedSheetDismissScope> createState() =>
      _OwnedSheetDismissScopeState();
}

class _OwnedSheetDismissScopeState extends State<_OwnedSheetDismissScope> {
  final ValueNotifier<SheetDismissHandler?> _handler =
      ValueNotifier<SheetDismissHandler?>(null);

  @override
  void dispose() {
    _handler.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SheetDismissScope(
      handler: _handler,
      child: widget.child,
    );
  }
}
