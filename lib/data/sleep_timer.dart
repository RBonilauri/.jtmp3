import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/play_order.dart';
import 'playback.dart';
import 'sound_effects.dart';

/// Arrête la musique plus tard, en baissant le son doucement.
class SleepTimer extends ChangeNotifier {
  SleepTimer(this._playback, this._effects, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const _fadeTime = Duration(seconds: 10);

  final Playback _playback;
  final SoundEffects _effects;
  final DateTime Function() _clock;
  Timer? _ticker;
  DateTime? _end;
  QueueItem? _last;
  bool _stopping = false;

  /// Arrêt à la fin du morceau en cours.
  bool atEndOfSong = false;

  bool get active => _end != null || atEndOfSong;

  /// Temps restant, `null` sans durée choisie.
  Duration? get remaining {
    final left = _end?.difference(_clock());
    return left == null || left > Duration.zero ? left : Duration.zero;
  }

  void start(Duration time) {
    cancel();
    _end = _clock().add(time);
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    notifyListeners();
  }

  void startAtEndOfSong() {
    cancel();
    atEndOfSong = true;
    _last = _item;
    _playback.position.addListener(_watchEnd);
    _playback.addListener(_watchEnd);
    notifyListeners();
  }

  void cancel() {
    if (!active) return;
    _ticker?.cancel();
    _ticker = null;
    _end = null;
    atEndOfSong = false;
    _playback.position.removeListener(_watchEnd);
    _playback.removeListener(_watchEnd);
    _effects.fade = 1;
    notifyListeners();
  }

  QueueItem? get _item {
    final i = _playback.index;
    return i == null ? null : _playback.queue[i];
  }

  void _tick() {
    final left = remaining!;
    if (left == Duration.zero) {
      _stop().ignore();
      return;
    }
    if (left < _fadeTime) {
      _effects.fade = left.inMilliseconds / _fadeTime.inMilliseconds;
    }
    notifyListeners();
  }

  void _watchEnd() {
    if (_stopping) return;
    final item = _item;
    final left = _playback.duration - _playback.position.value;
    if (!identical(item, _last)) {
      // Morceau choisi à la main : c'est lui qui sera le dernier.
      _last = item;
      return;
    }
    // Juste avant la fin, pour ne pas entendre le début du suivant.
    if (_playback.playing &&
        _playback.duration > Duration.zero &&
        _playback.position.value > const Duration(seconds: 1) &&
        left < const Duration(milliseconds: 350)) {
      _stop(next: true).ignore();
    }
  }

  Future<void> _stop({bool next = false}) async {
    if (_stopping) return;
    _stopping = true;
    _ticker?.cancel();
    if (_playback.playing) {
      await _playback.toggle();
      if (next) await _playback.next();
    }
    // Le volume ne remonte qu'une fois la musique arrêtée.
    _stopping = false;
    cancel();
  }

  @override
  void dispose() {
    cancel();
    super.dispose();
  }
}
