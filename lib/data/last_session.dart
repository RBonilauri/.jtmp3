import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/play_order.dart';
import '../core/song.dart';
import 'library_controller.dart';
import 'natif.dart';
import 'playback.dart';

/// Retient la liste de lecture et la position, pour les retrouver à
/// l'ouverture suivante, même lancée par le widget.
class LastSession {
  LastSession(this._natif, this._playback, this._library);

  final Natif _natif;
  final Playback _playback;
  final LibraryController _library;

  late final Directory _dir;
  Timer? _queueTimer;
  List<Object?> _savedQueue = const [];
  String? _savedPlace;
  Duration _savedAt = Duration.zero;

  File get _queueFile => File('${_dir.path}/file.json');
  File get _placeFile => File('${_dir.path}/place.json');

  Future<void> start() async {
    try {
      _dir = Directory('${await _natif.filesDir()}/session');
      await _dir.create(recursive: true);
      await _restore();
    } catch (e) {
      debugPrint('Dernière session : $e');
    }
    _savedQueue = _playback.queue;
    _playback.addListener(_onPlayback);
    _playback.position.addListener(_onPosition);
    _library.addListener(_reconcile);
    _reconcile();
  }

  Future<void> _restore() async {
    if (!await _queueFile.exists() || !await _placeFile.exists()) return;
    final saved = jsonDecode(await _queueFile.readAsString());
    // La version 1.3.4 n'enregistrait que les morceaux.
    final (rows, order) = switch (saved) {
      {'songs': final List<dynamic> s, 'order': final List<dynamic> o} => (
        s,
        o.cast<int>(),
      ),
      _ => (saved as List<dynamic>, null),
    };
    final songs = [
      for (final s in rows) Song.fromJson(s as Map<String, dynamic>),
    ];
    final place =
        jsonDecode(await _placeFile.readAsString()) as Map<String, dynamic>;
    var index = place['index'] as int;
    // Les deux fichiers peuvent dater de deux instants différents.
    if (index >= songs.length || songs[index].id != place['id']) {
      index = songs.indexWhere((s) => s.id == place['id']);
    }
    if (index < 0) return;
    await _playback.restore(
      songs,
      index,
      Duration(milliseconds: place['ms'] as int),
      mode: PlayMode.values.asNameMap()[place['mode']] ?? PlayMode.auto,
      order: order,
    );
  }

  /// Bibliothèque relue : infos à jour, morceaux supprimés oubliés.
  void _reconcile() {
    if (_library.status != LibraryStatus.ready || _library.sorted.isEmpty) {
      return;
    }
    _library.removeListener(_reconcile);
    final byId = {for (final s in _library.sorted) s.id: s};
    final ids = {for (final q in _playback.queue) q.song.id};
    if (ids.isEmpty) return;
    _playback.updateSongs(byId);
    final gone = ids.where((id) => !byId.containsKey(id)).toSet();
    if (gone.isNotEmpty) _playback.forget(gone).ignore();
  }

  void _onPlayback() {
    if (!identical(_playback.queue, _savedQueue)) {
      _savedQueue = _playback.queue;
      // Une réorganisation change la file plusieurs fois de suite.
      _queueTimer?.cancel();
      _queueTimer = Timer(const Duration(milliseconds: 800), _saveQueue);
    }
    final place =
        '${_playback.current?.id}/${_playback.playing}/${_playback.mode}';
    if (place != _savedPlace) {
      _savedPlace = place;
      _savePlace();
    }
  }

  void _onPosition() {
    final gap = _playback.position.value - _savedAt;
    if (gap.inSeconds.abs() >= 15) _savePlace();
  }

  void _saveQueue() => _write(_queueFile, {
    'songs': [for (final q in _playback.queue) q.song.toJson()],
    'order': _playback.originalOrder,
  });

  void _savePlace() {
    final song = _playback.current;
    if (song == null) return;
    _savedAt = _playback.position.value;
    _write(_placeFile, {
      'id': song.id,
      'index': _playback.index,
      'ms': _savedAt.inMilliseconds,
      'mode': _playback.mode.name,
    });
  }

  /// Écrit à côté puis remplace : jamais de fichier à moitié écrit.
  void _write(File file, Object data) {
    try {
      final part = File('${file.path}.part')
        ..writeAsStringSync(jsonEncode(data));
      part.renameSync(file.path);
    } on FileSystemException catch (e) {
      debugPrint('Dernière session : $e');
    }
  }
}
