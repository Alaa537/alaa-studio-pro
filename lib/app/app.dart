import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/onboarding/splash_screen.dart';
import 'shell.dart';
import 'theme.dart';

enum _Phase { splash, onboarding, main }

class AlaaStudioApp extends StatefulWidget {
  const AlaaStudioApp({super.key});

  @override
  State<AlaaStudioApp> createState() => _AlaaStudioAppState();
}

class _AlaaStudioAppState extends State<AlaaStudioApp> {
  _Phase _phase = _Phase.splash;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AppState.instance.accentIndex,
      builder: (context, accent, _) {
        return ValueListenableBuilder<int>(
          valueListenable: AppState.instance.themeModeIndex,
          builder: (context, modeIndex, _) {
            final platformBrightness = View.of(context)
                .platformDispatcher
                .platformBrightness;
            final brightness = switch (modeIndex) {
              1 => Brightness.light,
              2 => platformBrightness,
              _ => Brightness.dark,
            };
            // The design system reads this before any widget builds.
            AppColors.light = brightness == Brightness.light;
            final themeMode = switch (modeIndex) {
              1 => ThemeMode.light,
              2 => ThemeMode.system,
              _ => ThemeMode.dark,
            };
            return MaterialApp(
              title: 'Alaa Studio Pro',
              debugShowCheckedModeBanner: false,
              theme: buildAppTheme(accent, brightness: Brightness.light),
              darkTheme: buildAppTheme(accent, brightness: Brightness.dark),
              themeMode: themeMode,
              locale: const Locale('ar'),
              builder: (context, child) {
                final isLight =
                    Theme.of(context).brightness == Brightness.light;
                SystemChrome.setSystemUIOverlayStyle(
                  SystemUiOverlayStyle(
                    statusBarColor: Colors.transparent,
                    statusBarIconBrightness: isLight
                        ? Brightness.dark
                        : Brightness.light,
                    systemNavigationBarColor: AppColors.bg2,
                    systemNavigationBarIconBrightness: isLight
                        ? Brightness.dark
                        : Brightness.light,
                  ),
                );
                // Arabic-first, RTL everywhere.
                return Directionality(
                  textDirection: TextDirection.rtl,
                  child: child ?? const SizedBox.shrink(),
                );
              },
              home: AnimatedSwitcher(
                duration: const Duration(milliseconds: 550),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween(begin: 0.985, end: 1.0).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: switch (_phase) {
                  _Phase.splash => SplashScreen(
                    key: const ValueKey('splash'),
                    onDone: () => setState(() {
                      _phase = AppState.instance.onboardingDone.value
                          ? _Phase.main
                          : _Phase.onboarding;
                    }),
                  ),
                  _Phase.onboarding => OnboardingScreen(
                    key: const ValueKey('onboarding'),
                    onDone: () async {
                      await AppState.instance.setOnboardingDone(true);
                      if (mounted) setState(() => _phase = _Phase.main);
                    },
                  ),
                  // Key includes brightness so every AppColors reader
                  // rebuilds when the user flips dark/light.
                  _Phase.main => AppShell(
                    key: ValueKey('main-${brightness.name}'),
                  ),
                },
              ),
            );
          },
        );
      },
    );
  }
}
