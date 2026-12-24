import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'services.dart';

class JtMp3App extends StatelessWidget {
  const JtMp3App({super.key, required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) => ServicesScope(
    services: services,
    child: ValueListenableBuilder(
      valueListenable: services.theme,
      builder:
          (context, mode, _) => MaterialApp(
            title: '.jtmp3',
            debugShowCheckedModeBanner: false,
            theme: _theme(_light),
            darkTheme: _theme(_dark),
            themeMode: mode,
            builder:
                (context, page) => AnnotatedRegion<SystemUiOverlayStyle>(
                  value: _bars(Theme.of(context).brightness),
                  child: page!,
                ),
            home: const HomeScreen(),
          ),
    ),
  );
}

/// Barres du téléphone : fond de l'app, icônes lisibles, pas de voile gris.
SystemUiOverlayStyle _bars(Brightness brightness) {
  final icons =
      brightness == Brightness.light ? Brightness.dark : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: brightness,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

const _light = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFFA83A1E),
  onPrimary: Color(0xFFFFFFFF),
  secondary: Color(0xFF17444B),
  onSecondary: Color(0xFFFFFFFF),
  error: Color(0xFFB3261E),
  onError: Color(0xFFFFFFFF),
  surface: Color(0xFFF7F9F8),
  onSurface: Color(0xFF12292D),
  onSurfaceVariant: Color(0xFF4C6367),
  surfaceContainerHigh: Color(0xFFE3EAE9),
  outlineVariant: Color(0xFFCBD6D5),
);

const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFFF9B73),
  onPrimary: Color(0xFF3B1003),
  secondary: Color(0xFF9CCBD1),
  onSecondary: Color(0xFF07262B),
  error: Color(0xFFFFB4AB),
  onError: Color(0xFF690005),
  surface: Color(0xFF0C1D21),
  onSurface: Color(0xFFE6EFEF),
  onSurfaceVariant: Color(0xFF9DB3B6),
  surfaceContainerHigh: Color(0xFF183238),
  outlineVariant: Color(0xFF294A51),
);

ThemeData _theme(ColorScheme scheme) => ThemeData(
  colorScheme: scheme,
  scaffoldBackgroundColor: scheme.surface,
  appBarTheme: AppBarTheme(systemOverlayStyle: _bars(scheme.brightness)),
  sliderTheme: SliderThemeData(inactiveTrackColor: scheme.outlineVariant),
  bottomSheetTheme: BottomSheetThemeData(backgroundColor: scheme.surface),
  snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
);
