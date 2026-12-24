import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pochette ou visualizer, retenu d'une ouverture à l'autre.
class VisualizerSetting extends ValueNotifier<bool> {
  VisualizerSetting(this._prefs) : super(_prefs.getBool(_key) ?? false);

  static const _key = 'visualizer';
  final SharedPreferences _prefs;

  void toggle() {
    value = !value;
    _prefs.setBool(_key, value).ignore();
  }
}
