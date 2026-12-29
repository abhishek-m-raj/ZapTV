import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zaptv/app/home/view/pages/home.dart';
import 'package:zaptv/core/config/locator.dart';
import 'package:zaptv/core/services/jiotvgo_process_service.dart';
import 'package:zaptv/core/theme/app_theme.dart';

class SplashPage extends StatefulWidget {
  final Duration minDuration;
  final Future<void> Function()? onInitialize;
  final WidgetBuilder? nextPageBuilder;

  const SplashPage({
    super.key,
    this.minDuration = const Duration(milliseconds: 2500),
    this.onInitialize,
    this.nextPageBuilder,
  });

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  Future<void> _defaultInitialize() async {
    try {
      await loc<JiotvGoProcessService>().isLoggedIn().timeout(
        const Duration(seconds: 12),
      );
    } catch (_) {
      // Never block app startup indefinitely if JioTV-Go fails or times out.
    }
  }

  Future<void> _bootstrap() async {
    final minWait = Future<void>.delayed(widget.minDuration);
    final initTask = (widget.onInitialize ?? _defaultInitialize)().catchError(
      (_) {},
    );

    await Future.wait([minWait, initTask]);

    if (!mounted) return;

    final nextBuilder = widget.nextPageBuilder ?? (_) => const HomePage();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (context, animation, secondaryAnimation) =>
            nextBuilder(context),
        transitionDuration: const Duration(milliseconds: 450),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final logoWidth = (constraints.maxWidth * 0.24).clamp(180.0, 280.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              // Layered warm ambient backdrop
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.05),
                    radius: 0.9,
                    colors: [
                      AppColors.richMahogany.withValues(alpha: 0.28),
                      AppColors.black,
                    ],
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.05),
                    radius: 0.42,
                    colors: [
                      AppColors.lightBronze.withValues(alpha: 0.09),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              // Subtle vignette border depth
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.black.withValues(alpha: 0.5),
                      Colors.transparent,
                      AppColors.black.withValues(alpha: 0.6),
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
              // Centerpiece
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                          'assets/images/zaptv_logo.png',
                          width: logoWidth,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                        )
                        .animate()
                        .fadeIn(duration: 650.ms, curve: Curves.easeOut)
                        .scale(
                          begin: const Offset(0.94, 0.94),
                          end: const Offset(1.0, 1.0),
                          duration: 750.ms,
                          curve: Curves.easeOutCubic,
                        ),
                    const SizedBox(height: 32),
                    const _PulsingDotsLoader().animate().fadeIn(
                      delay: 300.ms,
                      duration: 450.ms,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PulsingDotsLoader extends StatefulWidget {
  const _PulsingDotsLoader();

  @override
  State<_PulsingDotsLoader> createState() => _PulsingDotsLoaderState();
}

class _PulsingDotsLoaderState extends State<_PulsingDotsLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final phase = (_controller.value - index * 0.18) % 1.0;
            final wave = math.sin(phase * math.pi * 2) * 0.5 + 0.5;
            final scale = 0.72 + wave * 0.42;
            final opacity = 0.32 + wave * 0.68;

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Transform.scale(
                scale: scale,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.lightBronze.withValues(alpha: opacity),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.lightBronze.withValues(
                          alpha: opacity * 0.45,
                        ),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
