import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/application.dart';
import 'app/window/desktop_window_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sharedPreferences = await SharedPreferences.getInstance();
  await DesktopWindowManager.instance.initialize(sharedPreferences);

  runApp(
    ProviderScope(
      overrides: buildAppProviderOverrides(
        sharedPreferences: sharedPreferences,
      ),
      child: const Application(),
    ),
  );
}
