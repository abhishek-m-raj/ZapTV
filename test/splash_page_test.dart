import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zaptv/app/splash/view/pages/splash_page.dart';
import 'package:zaptv/core/theme/app_theme.dart';

void main() {
  testWidgets('displays enlarged logo and waits for minDuration', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: SplashPage(
          minDuration: const Duration(seconds: 2),
          onInitialize: () async {},
          nextPageBuilder: (_) => const Scaffold(body: Text('HOME')),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, const AssetImage('assets/images/zaptv_logo.png'));
    expect(image.width, 280.0);
    expect(find.text('WATCH IPTV LIKE CABLE'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    // Still on splash before minDuration elapses, even though init is done.
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('HOME'), findsNothing);
    expect(find.byType(SplashPage), findsOneWidget);

    // Advance past minDuration and allow the fade transition to complete.
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('waits for initialization even after minDuration elapses', (
    tester,
  ) async {
    final initCompleter = Completer<void>();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: SplashPage(
          minDuration: const Duration(milliseconds: 500),
          onInitialize: () => initCompleter.future,
          nextPageBuilder: (_) => const Scaffold(body: Text('HOME')),
        ),
      ),
    );

    // Advance past minDuration while init is still running.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('HOME'), findsNothing);
    expect(find.byType(SplashPage), findsOneWidget);

    // Complete initialization and verify transition to next page.
    initCompleter.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('HOME'), findsOneWidget);
  });
}
