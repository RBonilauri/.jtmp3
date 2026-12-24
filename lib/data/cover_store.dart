import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/song.dart';

/// Pochettes contenues dans les MP3.
abstract interface class CoverStore {
  /// Fichier image de la pochette, `null` si le MP3 n'en a pas.
  Future<String?> path(Song song, {required bool large});
}

class AndroidCoverStore implements CoverStore {
  static const _channel = MethodChannel('fr.pickles.jtmp3/library');
  final _paths = <String, Future<String?>>{};

  @override
  Future<String?> path(Song song, {required bool large}) =>
      _paths['${song.id}/${song.modified}/$large'] ??= _load(song, large);

  Future<String?> _load(Song song, bool large) async {
    try {
      return await _channel.invokeMethod<String>('artwork', {
        'id': song.id,
        'modified': '${song.modified}',
        'size': large ? 1080 : 192,
      });
    } on PlatformException catch (e) {
      debugPrint('Pochette : $e');
      return null;
    }
  }
}
