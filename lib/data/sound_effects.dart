import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/equalizer.dart';
import '../core/song.dart';
import 'natif.dart';
import 'playback.dart';

/// Égaliseur et volume égal d'un morceau à l'autre.
class SoundEffects extends ChangeNotifier {
  SoundEffects(this._prefs, this._playback, this._tools)
    : equalizerOn = _prefs.getBool(_onKey) ?? false,
      preset =
          EqualizerPreset.values.asNameMap()[_prefs.getString(_presetKey)] ??
          EqualizerPreset.flat,
      levelOn = _prefs.getBool(_levelKey) ?? false {
    _custom = _readCustom();
    _levels = _readLevels();
    _playback.audioSession.addListener(_onSession);
    _playback.addListener(_onPlayback);
    _onSession();
  }

  static const _onKey = 'equalizer';
  static const _presetKey = 'equalizer.preset';
  static const _customKey = 'equalizer.custom';
  static const _levelKey = 'level';
  static const _levelsKey = 'level.songs';

  final SharedPreferences _prefs;
  final Playback _playback;
  final SoundTools _tools;

  bool equalizerOn;
  EqualizerPreset preset;
  bool levelOn;

  /// Bandes du téléphone ; `null` tant que rien n'a été lu.
  EqualizerInfo? info;

  /// Le téléphone n'a pas d'égaliseur utilisable.
  bool unsupported = false;

  List<double> _custom = const [];
  Map<String, double> _levels = {};
  final _failed = <String>{};
  bool _measuring = false;
  double _fade = 1;
  String? _applied;
  String? _shownKey;

  static String _songKey(Song song) => '${song.id}/${song.modified}';

  /// Décibels de chaque bande.
  List<double> get gains => [
    for (final (i, hertz) in (info?.bands ?? const <double>[]).indexed)
      (preset == EqualizerPreset.custom && i < _custom.length
              ? _custom[i]
              : preset.gainAt(hertz))
          .clamp(info!.min, info!.max),
  ];

  void setEqualizer({required bool on}) {
    equalizerOn = on;
    _prefs.setBool(_onKey, on).ignore();
    _changed();
  }

  void choose(EqualizerPreset next) {
    // « Perso » part du réglage affiché la première fois.
    if (next == EqualizerPreset.custom && _custom.isEmpty) _saveCustom(gains);
    preset = next;
    equalizerOn = true;
    _prefs.setString(_presetKey, next.name).ignore();
    _prefs.setBool(_onKey, true).ignore();
    _changed();
  }

  /// Règle une bande à la main ; le réglage devient « Perso ».
  void setBand(int band, double decibels) {
    final next = gains;
    next[band] = decibels;
    _saveCustom(next);
    choose(EqualizerPreset.custom);
  }

  void setLevel({required bool on}) {
    levelOn = on;
    _prefs.setBool(_levelKey, on).ignore();
    _changed();
    _measure();
  }

  /// Baisse progressive avant un arrêt programmé, de 1 à 0.
  set fade(double value) {
    _fade = value;
    _apply();
  }

  void _changed() {
    _apply();
    notifyListeners();
  }

  void _saveCustom(List<double> gains) {
    _custom = [...gains];
    _prefs.setString(_customKey, jsonEncode(_custom)).ignore();
  }

  List<double> _readCustom() {
    try {
      final source = _prefs.getString(_customKey);
      if (source == null) return const [];
      return [
        for (final g in jsonDecode(source) as List<dynamic>)
          (g as num).toDouble(),
      ];
    } catch (_) {
      return const [];
    }
  }

  Map<String, double> _readLevels() {
    try {
      final source = _prefs.getString(_levelsKey);
      if (source == null) return {};
      return {
        for (final e in (jsonDecode(source) as Map<String, dynamic>).entries)
          e.key: (e.value as num).toDouble(),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _onSession() async {
    final session = _playback.audioSession.value;
    if (session == null) return;
    try {
      info = await _tools.equalizer(session) ?? info;
      unsupported = info == null;
    } catch (e) {
      debugPrint('Égaliseur : $e');
      unsupported = info == null;
    }
    _applied = null;
    _changed();
  }

  void _onPlayback() {
    final song = _playback.current;
    final key = song == null ? null : _songKey(song);
    if (key == _shownKey) return;
    _shownKey = key;
    _apply();
    _measure();
  }

  void _apply() {
    final song = _playback.current;
    final loudness = levelOn && song != null ? _levels[_songKey(song)] : null;
    final level = loudness == null ? 0.0 : levelGain(loudness);
    final bands = equalizerOn ? gains : const <double>[];
    // Des graves renforcés satureraient : on baisse un peu l'ensemble.
    final room = bands.fold(0.0, max) / 2;
    _playback
        .setVolume(decibelsToVolume(min(level, 0) - room) * _fade)
        .ignore();
    final session = _playback.audioSession.value;
    final boost = max(level, 0.0);
    final wanted = '$session/$bands/$boost';
    if (session == null || wanted == _applied) return;
    _applied = wanted;
    _tools.apply(session, bands, boost).catchError((Object e) {
      debugPrint('Effets sonores : $e');
    });
  }

  /// Mesure le morceau en cours, puis les suivants pour qu'ils soient prêts.
  Future<void> _measure() async {
    if (_measuring) return;
    _measuring = true;
    try {
      while (levelOn) {
        final i = _playback.index;
        if (i == null) return;
        final song =
            _playback.queue.skip(i).take(4).map((q) => q.song).where((s) {
              final key = _songKey(s);
              return !_levels.containsKey(key) && !_failed.contains(key);
            }).firstOrNull;
        if (song == null) return;
        double? level;
        try {
          level = await _tools.loudness(song);
        } catch (e) {
          debugPrint('Volume : $e');
        }
        if (level == null) {
          _failed.add(_songKey(song));
          continue;
        }
        _levels[_songKey(song)] = double.parse(level.toStringAsFixed(2));
        _prefs.setString(_levelsKey, jsonEncode(_levels)).ignore();
        _apply();
      }
    } finally {
      _measuring = false;
    }
  }

  @override
  void dispose() {
    _playback.audioSession.removeListener(_onSession);
    _playback.removeListener(_onPlayback);
    super.dispose();
  }
}
