import 'dart:ui';
import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/text_scale_controller.dart';
import 'core/theme/theme_mode_controller.dart';
import 'screens/auth/login_screen.dart';

class AppCustomScrollBehavior extends MaterialScrollBehavior {
  const AppCustomScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}

class TmdsApp extends StatelessWidget {
  const TmdsApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: ThemeModeController.instance.mode,
    builder: (context, themeMode, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'TMDS',
      scrollBehavior: const AppCustomScrollBehavior(),
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      builder: (context, child) => ValueListenableBuilder<TextSizeOption>(
        valueListenable: TextScaleController.instance.option,
        builder: (context, sizeOption, _) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(
                media.textScaler.scale(1.0) * sizeOption.scale,
              ),
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
      ),
      home: const LoginScreen(),
    ),
  );
}
