import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mode Auto, Jour ou Nuit, retenu d'une ouverture à l'autre.
class ThemeSetting extends ValueNotifier<ThemeMode> {
  ThemeSetting(this._prefs)
      : super(
          ThemeMode.values.asNameMap()[_prefs.getString(_key)] ??
              ThemeMode.system,
        );

  static const _key = 'theme';
  final SharedPreferences _prefs;

  void choose(ThemeMode mode) {
    value = mode;
    _prefs.setString(_key, mode.name).ignore();
  }
}
