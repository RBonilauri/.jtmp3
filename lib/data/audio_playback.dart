import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../core/play_order.dart';
import '../core/song.dart';
import 'cover_store.dart';
import 'playback.dart';

/// Notification, écran verrouillé et boutons du casque : tout est renvoyé vers
/// [AudioPlayback], pour que les boutons se comportent partout pareil.
class MusicHandler extends BaseAudioHandler {
  late final AudioPlayback _playback;

  @override
  Future<void> play() => _playback.play();
  @override
  Future<void> pause() => _playback.pause();
  @override
  Future<void> skipToNext() => _playback.next();
  @override
  Future<void> skipToPrevious() => _playback.previous();
  @override
  Future<void> seek(Duration position) => _playback.seek(position);
  @override
  Future<void> stop() async {
    await _playback.stop();
    await super.stop();
  }

  /// App retirée des applis récentes : la musique continue si elle joue.
  @override
  Future<void> onTaskRemoved() async {
    if (!_playback.playing) await stop();
  }
}

class AudioPlayback extends Playback {
  AudioPlayback(this._handler, this._covers) {
    _handler._playback = this;
    _subscriptions = [
      _player.sequenceStateStream.listen((_) => _refresh()),
      _player.playerStateStream.listen((_) => _refresh()),
      _player.durationStream.listen((_) => _refresh()),
      _player.playbackEventStream.listen(
        (_) => _broadcast(),
        onError: (Object e) => debugPrint('Lecture : $e'),
      ),
      _player.positionStream.listen((p) => position.value = p),
      _player.androidAudioSessionIdStream.listen((i) => audioSession.value = i),
      _player.errorStream.listen((e) {
        debugPrint('Erreur de lecture : $e');
        _report();
      }),
    ];
    _configured = _configure();
  }

  final MusicHandler _handler;
  final CoverStore _covers;

  // Un fichier abîmé est sauté au lieu d'arrêter la musique.
  final _player = AudioPlayer(maxSkipsOnError: 3);
  late final List<StreamSubscription<Object?>> _subscriptions;
  late final Future<void> _configured;

  /// Ordre d'origine, retrouvé en quittant le mode aléatoire.
  List<QueueItem> _original = const [];

  /// Liste reçue par [playFrom], `null` dès que la file a été modifiée.
  List<Song>? _source;

  /// Vrai pendant qu'on réorganise la file : l'index du lecteur est alors
  /// brièvement faux, l'affichage garde le dernier état connu.
  bool _arranging = false;

  /// Vrai pendant l'écriture d'un fichier en cours de lecture.
  bool _released = false;
  Future<void> _pending = Future.value();
  String? _shownId;

  @override
  List<QueueItem> queue = const [];
  @override
  int? index;
  @override
  PlayMode mode = PlayMode.auto;
  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  @override
  Duration get now => _player.position;
  @override
  final ValueNotifier<int?> audioSession = ValueNotifier(null);
  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);
  @override
  final ValueNotifier<String?> error = ValueNotifier(null);

  @override
  bool get playing =>
      _player.playing && _player.processingState != ProcessingState.completed;

  @override
  Duration get duration =>
      _player.duration ?? current?.duration ?? Duration.zero;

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

  void _refresh() {
    if (_arranging || _released) return;
    final items = [for (final s in _player.sequence) s.tag as QueueItem];
    final i = _player.currentIndex;
    if (!listEquals(items, queue)) queue = items;
    index = i == null || i >= queue.length ? null : i;
    _showCurrent();
    _broadcast();
    notifyListeners();
  }

  /// Titre, artiste et pochette dans la notification.
  void _showCurrent() {
    final song = current;
    if (song == null || song.id == _shownId) return;
    _shownId = song.id;
    final item = MediaItem(
      id: song.id,
      title: song.title,
      artist: song.artist.isEmpty ? null : song.artist,
      album: song.album.isEmpty ? null : song.album,
      duration: song.duration > Duration.zero ? song.duration : null,
    );
    _handler.mediaItem.add(item);
    _covers.path(song, large: true).then((path) {
      if (path != null && _shownId == song.id) {
        _handler.mediaItem.add(item.copyWith(artUri: Uri.file(path)));
      }
    });
  }

  void _broadcast() {
    if (_released) return;
    _handler.playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (_player.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: index,
      ),
    );
  }

  @override
  void updateSongs(Map<String, Song> byId) {
    for (final item in {..._original, ...queue}) {
      item.song = byId[item.song.id] ?? item.song;
    }
    _source = null;
    _shownId = null;
    _refresh();
  }

  @override
  Future<void> forget(Set<String> ids) async {
    final playingItem = index == null ? null : queue[index!];
    for (final item in [...queue]) {
      if (ids.contains(item.song.id)) await removeFromQueue(item);
    }
    if (playingItem == null || !ids.contains(playingItem.song.id)) return;
    if (queue.length > 1) {
      await next();
      await _player.currentIndexStream
          .firstWhere(
            (i) =>
                i != null && !identical(_player.sequence[i].tag, playingItem),
          )
          .timeout(const Duration(seconds: 1), onTimeout: () => null);
      _refresh();
      await removeFromQueue(playingItem);
    } else {
      await _serial(() async {
        await _player.stop();
        await _player.clearAudioSources();
        _original = const [];
        _source = null;
        _shownId = null;
        _refresh();
      });
    }
  }

  @override
  Future<void> whileReleased(Set<String> ids, Future<void> Function() action) =>
      _serial(() async {
        final i = index;
        // Le lecteur ouvre aussi le morceau suivant un peu en avance.
        final open =
            i != null &&
            queue.skip(i).take(2).any((q) => ids.contains(q.song.id));
        if (!open) return action();
        final resume = playing;
        _released = true;
        try {
          await _player.stop();
          await action();
        } finally {
          _released = false;
          if (resume) {
            await play();
          } else {
            await _player.load();
          }
          _refresh();
        }
      });

  /// Une modification de la file à la fois.
  Future<void> _serial(Future<void> Function() action) =>
      _pending = _pending.then((_) => action()).catchError((Object e) {
        debugPrint('File de lecture : $e');
      });

  AudioSource _audio(QueueItem item) =>
      AudioSource.uri(Uri.parse(item.song.uri), tag: item);

  @override
  Future<void> playFrom(List<Song> songs, int index) => _serial(() async {
    await _configured;
    if (identical(songs, _source) && mode != PlayMode.shuffle) {
      await _player.seek(Duration.zero, index: index);
    } else {
      final items = [for (final s in songs) QueueItem(s)];
      final order = orderFor(items, items[index], mode);
      _original = items;
      _source = songs;
      try {
        await _player.setAudioSources([
          for (final i in order.items) _audio(i),
        ], initialIndex: order.index);
      } on PlayerInterruptedException {
        return; // Un autre morceau a été choisi entre-temps.
      } on PlayerException catch (e) {
        debugPrint('Lecture impossible : $e');
        _report();
        return;
      }
    }
    unawaited(play());
  });

  @override
  List<int> get originalOrder {
    final places = Map<QueueItem, int>.identity();
    for (final (i, item) in queue.indexed) {
      places[item] = i;
    }
    return [
      for (final item in _original)
        if (places[item] case final place?) place,
    ];
  }

  @override
  Future<void> restore(
    List<Song> songs,
    int index,
    Duration position, {
    PlayMode mode = PlayMode.auto,
    List<int>? order,
  }) => _serial(() async {
    await _configured;
    if (queue.isNotEmpty || songs.isEmpty) return;
    final items = [for (final s in songs) QueueItem(s)];
    // Un ordre incomplet ferait perdre des morceaux en quittant l'aléatoire.
    final complete =
        order != null &&
        order.length == items.length &&
        order.toSet().containsAll([for (var i = 0; i < items.length; i++) i]);
    _original = complete ? [for (final i in order) items[i]] : items;
    this.mode = mode;
    try {
      await _player.setLoopMode(
        mode == PlayMode.repeatOne ? LoopMode.one : LoopMode.off,
      );
      await _player.setAudioSources(
        [for (final i in items) _audio(i)],
        initialIndex: index,
        initialPosition: position,
      );
    } on PlayerInterruptedException {
      return;
    } on PlayerException catch (e) {
      // Fichier disparu : repartir d'une liste vide.
      debugPrint('Dernière session : $e');
      _original = const [];
      await _player.clearAudioSources();
    }
  });

  Future<void> play() async {
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero, index: 0);
    }
    // Ne pas attendre : `play` ne se termine qu'à la fin de la lecture.
    unawaited(_player.play().catchError((Object _) => _report()));
  }

  Future<void> pause() => _player.pause();
  Future<void> stop() => _player.stop();

  @override
  Future<void> toggle() => playing ? pause() : play();

  @override
  Future<void> next() async {
    final i = index;
    if (i == null) return;
    // Après le dernier, on reprend au premier.
    await _player.seek(Duration.zero, index: (i + 1) % queue.length);
  }

  @override
  Future<void> previous() async {
    final i = index;
    if (i == null) return;
    await _player.seek(
      Duration.zero,
      index: previousTarget(i, _player.position),
    );
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> jumpTo(QueueItem item) async {
    final i = queue.indexOf(item);
    if (i < 0) return;
    await _player.seek(Duration.zero, index: i);
    await play();
  }

  @override
  Future<void> setMode(PlayMode mode) {
    final wasShuffled = this.mode == PlayMode.shuffle;
    this.mode = mode;
    notifyListeners();
    return _serial(() async {
      await _player.setLoopMode(
        mode == PlayMode.repeatOne ? LoopMode.one : LoopMode.off,
      );
      if (index != null && (wasShuffled || mode == PlayMode.shuffle)) {
        await _rearrange(orderFor(_original, queue[index!], mode));
      }
    });
  }

  /// Change tout autour du morceau en cours, sans couper le son.
  Future<void> _rearrange(PlayOrder order) => _arrange(() async {
    final i = _player.currentIndex!;
    final count = _player.sequence.length;
    if (i + 1 < count) await _player.removeAudioSourceRange(i + 1, count);
    if (i > 0) await _player.removeAudioSourceRange(0, i);
    final after = order.items.sublist(order.index + 1);
    final before = order.items.sublist(0, order.index);
    if (after.isNotEmpty) {
      await _player.addAudioSources([for (final x in after) _audio(x)]);
    }
    if (before.isNotEmpty) {
      await _player.insertAudioSources(0, [for (final x in before) _audio(x)]);
    }
    return order.index;
  });

  /// Exécute [change], qui renvoie l'index attendu du morceau en cours.
  Future<void> _arrange(Future<int> Function() change) async {
    _arranging = true;
    try {
      final expected = await change();
      await _player.currentIndexStream
          .firstWhere((i) => i == expected)
          .timeout(const Duration(seconds: 1), onTimeout: () => null);
    } finally {
      _arranging = false;
      _refresh();
    }
  }

  @override
  Future<void> playNext(Song song) async {
    if (index == null) return playFrom([song], 0);
    return _serial(() async {
      final item = QueueItem(song);
      final current = queue[index!];
      _source = null;
      _original = [..._original]..insert(_original.indexOf(current) + 1, item);
      await _player.insertAudioSource(index! + 1, _audio(item));
    });
  }

  @override
  Future<void> removeFromQueue(QueueItem item) => _serial(() async {
    final i = queue.indexOf(item);
    if (i < 0 || i == index) return;
    _source = null;
    _original = [..._original]..remove(item);
    await _arrange(() async {
      final now = _player.currentIndex!;
      await _player.removeAudioSourceAt(i);
      return i < now ? now - 1 : now;
    });
  });

  @override
  Future<void> moveInQueue(QueueItem item, int to) => _serial(() async {
    final i = queue.indexOf(item);
    if (i < 0 || i == index || i == to) return;
    _source = null;
    await _player.moveAudioSource(i, to);
    // Hors aléatoire, l'ordre choisi à la main devient l'ordre d'origine.
    if (mode != PlayMode.shuffle) {
      _original = [for (final s in _player.sequence) s.tag as QueueItem];
    }
  });

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    _player.dispose();
    position.dispose();
    audioSession.dispose();
    error.dispose();
    super.dispose();
  }
}
