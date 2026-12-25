import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/visual_scene.dart';
import 'playback.dart';

/// Pochette ou visualizer, et lequel, retenus d'une ouverture à l'autre.
class VisualizerSetting extends ValueNotifier<bool> {
  VisualizerSetting(this._prefs, [this._playback])
    : scene = ValueNotifier(VisualScene.named(_prefs.getString(_sceneKey))),
      auto = ValueNotifier(_prefs.getBool(_autoKey) ?? false),
      super(_prefs.getBool(_key) ?? false) {
    _song = _playback?.current?.id;
    _playback?.addListener(_onPlayback);
  }

  static const _key = 'visualizer';
  static const _sceneKey = 'visualizer.scene';
  static const _autoKey = 'visualizer.auto';
  final SharedPreferences _prefs;
  final Playback? _playback;

  final ValueNotifier<VisualScene> scene;

  /// Un autre visualizer à chaque morceau.
  final ValueNotifier<bool> auto;
  String? _song;

  void toggle() {
    value = !value;
    _prefs.setBool(_key, value).ignore();
  }

  void choose(VisualScene chosen) {
    scene.value = chosen;
    _prefs.setString(_sceneKey, chosen.name).ignore();
  }

  void setAuto({required bool on}) {
    auto.value = on;
    _prefs.setBool(_autoKey, on).ignore();
  }

  void _onPlayback() {
    final song = _playback?.current?.id;
    if (song == null || song == _song) return;
    final first = _song == null;
    _song = song;
    if (!first && value && auto.value) choose(scene.value.step(1));
  }

  @override
  void dispose() {
    _playback?.removeListener(_onPlayback);
    scene.dispose();
    auto.dispose();
    super.dispose();
  }
}
