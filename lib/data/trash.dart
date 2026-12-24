import 'package:flutter/foundation.dart';

import '../core/song.dart';
import 'library_controller.dart';
import 'music_source.dart';
import 'playback.dart';
import 'tag_files.dart';

/// Suppression par la corbeille d'Android, vidée toute seule après 30 jours.
class Trash {
  Trash(this._source, this.files, this._library, this._playback);

  final MusicSource _source;
  final TagFiles files;
  final LibraryController _library;
  final Playback _playback;

  /// Vrai si les fichiers sont à la corbeille, faux si Android a refusé.
  Future<bool> put(List<Song> songs) async {
    final ids = [for (final s in songs) s.id];
    if (!await files.requestTrash(ids, trash: true)) return false;
    await _playback.forget(ids.toSet());
    await _library.load();
    return true;
  }

  Future<bool> restore(List<Song> songs) async {
    final ids = [for (final s in songs) s.id];
    if (!await files.requestTrash(ids, trash: false)) return false;
    await _library.load();
    return true;
  }

  /// Efface pour de bon.
  Future<bool> empty(List<Song> songs) =>
      files.requestDelete([for (final s in songs) s.id]);

  Future<List<Song>?> list() async {
    try {
      return await _source.trashed();
    } catch (e) {
      debugPrint('Corbeille : $e');
      return null;
    }
  }
}
