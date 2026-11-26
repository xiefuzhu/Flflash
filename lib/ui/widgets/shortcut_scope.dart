import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Descriptor for a keyboard shortcut binding inside [AppShortcutScope].
@immutable
class ShortcutBinding {
  const ShortcutBinding({
    required this.activator,
    required this.onTrigger,
    this.allowWhenEditingText = false,
  });

  /// Creates a platform-aware primary command shortcut (`Cmd + key` on macOS,
  /// `Ctrl + key` on Windows/Linux/Android).
  factory ShortcutBinding.primaryCommand(
    LogicalKeyboardKey key, {
    required VoidCallback onTrigger,
    bool shift = false,
    bool alt = false,
    bool allowWhenEditingText = true,
    TargetPlatform? platform,
  }) {
    final effectivePlatform = platform ?? defaultTargetPlatform;
    final isApple = effectivePlatform == TargetPlatform.macOS ||
        effectivePlatform == TargetPlatform.iOS;
    return ShortcutBinding(
      activator: SingleActivator(
        key,
        control: !isApple,
        meta: isApple,
        shift: shift,
        alt: alt,
      ),
      onTrigger: onTrigger,
      allowWhenEditingText: allowWhenEditingText,
    );
  }

  final ShortcutActivator activator;
  final VoidCallback onTrigger;

  /// Whether this shortcut should still fire when an [EditableText] has primary
  /// focus. Defaults to `false` for bare single-key shortcuts so typing in
  /// search/editor fields never triggers page-level actions.
  final bool allowWhenEditingText;
}

/// Wraps [child] with keyboard shortcut handling that respects active text
/// editing focus unless explicitly allowed by [ShortcutBinding.allowWhenEditingText].
class AppShortcutScope extends StatelessWidget {
  const AppShortcutScope({
    super.key,
    required this.bindings,
    required this.child,
    this.autofocus = false,
    this.focusNode,
  });

  final List<ShortcutBinding> bindings;
  final Widget child;
  final bool autofocus;
  final FocusNode? focusNode;

  static bool _isEditingTextFocused() {
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (ctx == null) {
      return false;
    }
    if (ctx.widget is EditableText) {
      return true;
    }
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  Widget build(BuildContext context) {
    if (bindings.isEmpty) {
      return child;
    }

    final callbackBindings = <ShortcutActivator, VoidCallback>{
      for (final binding in bindings)
        binding.activator: () {
          if (!binding.allowWhenEditingText && _isEditingTextFocused()) {
            return;
          }
          binding.onTrigger();
        },
    };

    return CallbackShortcuts(
      bindings: callbackBindings,
      child: Focus(
        focusNode: focusNode,
        autofocus: autofocus,
        child: child,
      ),
    );
  }
}
