import 'package:material_ui/material_ui.dart';

import '../data/library_controller.dart';
import '../data/playback.dart';
import '../data/theme_setting.dart';
import '../data/update_controller.dart';
import 'home_screen.dart';

class JtMp3App extends StatelessWidget {
  const JtMp3App({
    super.key,
    required this.library,
    required this.playback,
    required this.theme,
    required this.update,
  });

  final LibraryController library;
  final Playback playback;
  final ThemeSetting theme;
  final UpdateController update;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: theme,
        builder: (context, mode, _) => MaterialApp(
          title: '.jtmp3',
          debugShowCheckedModeBanner: false,
          theme: _theme(_light),
          darkTheme: _theme(_dark),
          themeMode: mode,
          home: HomeScreen(
            library: library,
            playback: playback,
            theme: theme,
            update: update,
          ),
        ),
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
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: scheme.surface),
      snackBarTheme:
          const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
