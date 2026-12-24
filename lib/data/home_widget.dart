import 'package:flutter/foundation.dart';

import 'cover_store.dart';
import 'natif.dart';
import 'playback.dart';

/// Tient à jour le widget de l'écran d'accueil et exécute ses boutons.
class HomeWidget {
  HomeWidget(this._natif, this._playback, this._covers);

  final Natif _natif;
  final Playback _playback;
  final CoverStore _covers;
  String? _shown;
  int _turn = 0;

  /// À appeler une fois la dernière session retrouvée.
  Future<void> start() async {
    _playback.addListener(_update);
    _covers.addListener(_refresh);
    _update();
    try {
      final waiting = await _natif.listen(_run);
      if (waiting != null) _run(waiting);
    } catch (e) {
      debugPrint('Widget : $e');
    }
  }

  Future<bool> pin() async {
    try {
      return await _natif.pin();
    } catch (e) {
      debugPrint('Widget : $e');
      return false;
    }
  }

  void _run(String command) =>
      switch (command) {
        'toggle' => _playback.toggle(),
        'next' => _playback.next(),
        'previous' => _playback.previous(),
        'mode' => _playback.setMode(_playback.mode.next),
        _ => Future<void>.value(),
      }.ignore();

  void _refresh() {
    _shown = null;
    _update();
  }

  Future<void> _update() async {
    final song = _playback.current;
    final playing = _playback.playing;
    final mode = _playback.mode;
    final now =
        song == null
            ? 'rien'
            : '${song.id}/${song.title}/${song.artist}/${song.modified}/$playing/$mode';
    if (now == _shown) return;
    _shown = now;
    final turn = ++_turn;
    try {
      final cover = song == null ? null : await _covers.path(song, large: true);
      // Un autre morceau a commencé pendant la lecture de la pochette.
      if (turn != _turn) return;
      await _natif.show(
        title: song?.title,
        artist: song?.artist,
        cover: cover,
        playing: playing,
        mode: mode,
      );
    } catch (e) {
      debugPrint('Widget : $e');
    }
  }
}
