import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/song.dart';
import 'natif.dart';

/// Pochettes contenues dans les MP3.
///
/// Une image choisie dans l'app passe devant celle du fichier. Elle reste dans
/// l'app : le MP3 n'est pas modifié.
abstract class CoverStore extends ChangeNotifier {
  /// Associe l'image [path] à ces morceaux, ou l'enlève si `null`.
  void choose(Iterable<Song> songs, String? path);
  bool hasChosen(Song song);

  /// Un fichier a changé de nom : son image choisie le suit.
  void moved(String from, String to) {}

  /// Faux si [path] doit d'abord lire le MP3.
  bool isReady(Song song) => true;

  /// Fichier image de la pochette, `null` si le MP3 n'en a pas.
  Future<String?> path(Song song, {required bool large});
}

class AndroidCoverStore extends CoverStore {
  AndroidCoverStore(this._prefs) {
    final saved = _prefs.getString(_key);
    if (saved != null) {
      _chosen.addAll(Map<String, String>.from(jsonDecode(saved) as Map));
    }
  }

  static const _key = 'covers';
  final SharedPreferences _prefs;
  final _chosen = <String, String>{};

  final _paths = <String, Future<String?>>{};

  @override
  bool hasChosen(Song song) => _chosen.containsKey(song.fileName);

  @override
  void moved(String from, String to) {
    final path = _chosen.remove(from);
    if (path == null) return;
    _chosen[to] = path;
    _prefs.setString(_key, jsonEncode(_chosen)).ignore();
  }

  @override
  void choose(Iterable<Song> songs, String? path) {
    for (final s in songs) {
      if (path == null) {
        _chosen.remove(s.fileName);
      } else {
        _chosen[s.fileName] = path;
      }
    }
    _prefs.setString(_key, jsonEncode(_chosen)).ignore();
    notifyListeners();
  }

  static String _version(Song song, bool large) =>
      '${song.id}/${song.modified}/$large';

  @override
  bool isReady(Song song) =>
      hasChosen(song) || _paths.containsKey(_version(song, false));

  @override
  Future<String?> path(Song song, {required bool large}) async =>
      _chosen[song.fileName] ??
      await (_paths[_version(song, large)] ??= _load(song, large));

  Future<String?> _load(Song song, bool large) async {
    try {
      return await AndroidNatif.channel.invokeMethod<String>('artwork', {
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
