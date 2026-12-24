import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum VisualizerStyle {
  score('Partition'),
  stage('Scène'),
  system('Système'),
  spiral('Spirale');

  const VisualizerStyle(this.label);
  final String label;
}

/// Pochette ou visualizer, et lequel : retenu d'une ouverture à l'autre.
class VisualizerSetting extends ChangeNotifier {
  VisualizerSetting(this._prefs)
    : on = _prefs.getBool(_onKey) ?? false,
      style =
          VisualizerStyle.values.asNameMap()[_prefs.getString(_styleKey)] ??
          VisualizerStyle.score;

  static const _onKey = 'visualizer';
  static const _styleKey = 'visualizer-style';
  final SharedPreferences _prefs;

  bool on;
  VisualizerStyle style;

  void toggle() {
    on = !on;
    _prefs.setBool(_onKey, on).ignore();
    notifyListeners();
  }

  /// Style suivant (1) ou précédent (-1), en boucle.
  void move(int by) {
    const all = VisualizerStyle.values;
    style = all[(style.index + by) % all.length];
    _prefs.setString(_styleKey, style.name).ignore();
    notifyListeners();
  }
}
