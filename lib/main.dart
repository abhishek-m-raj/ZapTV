import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:zaptv/app/home/view/pages/home.dart';
import 'package:zaptv/core/config/locator.dart';
import 'package:zaptv/core/config/navigator.dart';
import 'package:zaptv/core/services/upgrader/export.dart';
import 'package:get_it/get_it.dart';
import 'package:zaptv/core/theme/app_theme.dart';

final shortcuts = {
  // 🖥️ TV-specific shortcuts
  ...{
    LogicalKeySet(LogicalKeyboardKey.select): const ActivateIntent(),
    LogicalKeySet(LogicalKeyboardKey.numpadEnter): const ActivateIntent(),
    LogicalKeySet(LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
    LogicalKeySet(LogicalKeyboardKey.arrowLeft): const DirectionalFocusIntent(
      TraversalDirection.left,
    ),
    LogicalKeySet(LogicalKeyboardKey.arrowRight): const DirectionalFocusIntent(
      TraversalDirection.right,
    ),
    LogicalKeySet(LogicalKeyboardKey.arrowDown): const DirectionalFocusIntent(
      TraversalDirection.down,
    ),
    LogicalKeySet(LogicalKeyboardKey.arrowUp): const DirectionalFocusIntent(
      TraversalDirection.up,
    ),
  },
};

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 256 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 1000;
  await Device.ensureInitialized();
  MediaKit.ensureInitialized();
  await configTouchDevices();
  await setupLocator();
  await GetIt.instance.allReady();

  runApp(const ZapTV());

  // Initialize non-critical services after first frame is scheduled
  unawaited(loc<UpgraderService>().init());
  unawaited(WakelockPlus.enable().catchError((_) {}));
}

Future<void> configTouchDevices() async {
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.black,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
}

class ZapTV extends StatelessWidget {
  const ZapTV({super.key});

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: shortcuts,
      child: MaterialApp(
        title: 'ZapTV',
        navigatorKey: rootNavigatorKey,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        builder: (context, child) {
          // ignore: deprecated_member_use
          return MaterialUiCompatibilityBridge(child: child!);
        },
        home: const HomePage(),
      ),
    );
  }
}
