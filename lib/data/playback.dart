import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../core/song.dart';

/// Lecture en cours. L'écran n'utilise que cette classe, jamais just_audio.
abstract class Playback extends ChangeNotifier {
  Song? get current;
  bool get playing;
  ValueListenable<Duration> get position;
  Duration get duration;

  /// Message à montrer si un fichier est illisible, sinon `null`.
  ValueListenable<String?> get error;

  Future<void> playFrom(List<Song> queue, int index);
  Future<void> toggle();
  Future<void> next();
  Future<void> previous();
  Future<void> seek(Duration position);
}

class AudioPlayback extends Playback {
  AudioPlayback() {
    _subscriptions = [
      _player.currentIndexStream.listen((_) => notifyListeners()),
      _player.playerStateStream.listen((_) => notifyListeners()),
      _player.durationStream.listen((_) => notifyListeners()),
      _player.positionStream.listen((p) => position.value = p),
      _player.errorStream.listen((e) {
        debugPrint('Erreur de lecture : $e');
        _report();
      }),
    ];
    _configured = _configure();
  }

  // Un fichier abîmé est sauté au lieu d'arrêter la musique.
  final _player = AudioPlayer(maxSkipsOnError: 3);
  late final List<StreamSubscription<Object?>> _subscriptions;
  late final Future<void> _configured;
  List<Song> _queue = const [];

  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  @override
  final ValueNotifier<String?> error = ValueNotifier(null);

  /// Profil « musique » : pause pendant un appel ou au débranchement du casque.
  Future<void> _configure() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (e) {
      debugPrint('Session audio : $e');
    }
  }

  void _report() {
    error.value = null;
    error.value = 'Ce fichier ne peut pas être lu.';
  }

  @override
  Song? get current {
    final i = _player.currentIndex;
    return i == null || i >= _queue.length ? null : _queue[i];
  }

  @override
  bool get playing =>
      _player.playing && _player.processingState != ProcessingState.completed;

  @override
  Duration get duration =>
      _player.duration ?? current?.duration ?? Duration.zero;

  @override
  Future<void> playFrom(List<Song> queue, int index) async {
    await _configured;
    try {
      if (identical(queue, _queue)) {
        await _player.seek(Duration.zero, index: index);
      } else {
        _queue = queue;
        await _player.setAudioSources([
          for (final s in queue)
            AudioSource.uri(
              Uri.parse(s.uri),
              tag: MediaItem(
                id: s.id,
                title: s.title,
                artist: s.artist.isEmpty ? null : s.artist,
                duration: s.duration,
              ),
            ),
        ], initialIndex: index);
      }
      // Ne pas attendre : `play` ne se termine qu'à la fin de la lecture.
      unawaited(_player.play().catchError((Object _) => _report()));
    } on PlayerInterruptedException {
      // Un autre morceau a été choisi entre-temps.
    } catch (e) {
      debugPrint('Lecture impossible : $e');
      _report();
    }
  }

  @override
  Future<void> toggle() async {
    if (playing) return _player.pause();
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero, index: 0);
    }
    unawaited(_player.play().catchError((Object _) => _report()));
  }

  @override
  Future<void> next() => _player.seekToNext();

  /// Revient au début du morceau, ou au précédent dans les 3 premières secondes.
  @override
  Future<void> previous() =>
      _player.position > const Duration(seconds: 3) || !_player.hasPrevious
          ? _player.seek(Duration.zero)
          : _player.seekToPrevious();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    _player.dispose();
    position.dispose();
    error.dispose();
    super.dispose();
  }
}
