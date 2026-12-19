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
            final mode = AppThemeModeX.fromIndex(modeIndex);
            final brightness = mode.brightnessFor(platformBrightness);
            // The design system reads this before any widget builds.
            AppColors.applyMode(mode, platformBrightness);
            final themeMode = switch (mode) {
              AppThemeMode.light => ThemeMode.light,
              AppThemeMode.system => ThemeMode.system,
              AppThemeMode.dark || AppThemeMode.amoled => ThemeMode.dark,
            };
            return MaterialApp(
              title: 'Alaa Studio Pro',
              debugShowCheckedModeBanner: false,
              theme: buildAppThemeForMode(accent, mode, platformBrightness),
              darkTheme: buildAppThemeForMode(
                accent,
                mode,
                platformBrightness,
              ),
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
                // Arabic-first, RTL everywhere. reduceMotion is exposed
                // as MediaQuery.disableAnimations so the whole tree can
                // calm its animations from one switch in Settings.
                return ValueListenableBuilder<bool>(
                  valueListenable: AppState.instance.reduceMotion,
                  builder: (context, reduceMotion, _) {
                    return MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(disableAnimations: reduceMotion),
                      child: Directionality(
                        textDirection: TextDirection.rtl,
                        child: child ?? const SizedBox.shrink(),
                      ),
                    );
                  },
                );
              },
              home: AnimatedSwitcher(
                duration: Duration(
                  milliseconds: AppState.instance.reduceMotion.value
                      ? 120
                      : 550,
                ),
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
                    key: ValueKey('main-${brightness.name}-${mode.name}'),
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
