import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/library_index.dart';
import '../core/play_order.dart';
import '../core/playlist.dart';
import '../core/song.dart';
import 'library_controller.dart';
import 'listening_log.dart';
import 'playback.dart';

/// Playlists remplies toutes seules d'après les écoutes.
enum AutoPlaylist {
  most(
    'Les plus écoutés',
    'Écoute quelques morceaux : ceux qui reviennent souvent viendront ici.',
  ),
  recent('Écoutés récemment', 'Les morceaux que tu écoutes viendront ici.'),
  never('Jamais écoutés', 'Tu as tout écouté au moins une fois.');

  const AutoPlaylist(this.label, this.empty);
  final String label;
  final String empty;
}

class _Heard {
  _Heard(this.ref, this.count, this.last);

  final SongRef ref;
  final int count;
  final DateTime last;
}

/// Compte les écoutes. Un morceau compte après 30 secondes, ou à la moitié
/// s'il est court : passer un titre ne compte pas.
class Listening extends ChangeNotifier {
  Listening(this._prefs, this._playback, this._library, [this._log]) {
    _read();
    _playback.position.addListener(_onPosition);
    _playback.addListener(_onPlayback);
    _library.addListener(_resolve);
    _resolve();
  }

  static const _key = 'listening';
  static const _limit = 50;

  final SharedPreferences _prefs;
  final Playback _playback;
  final LibraryController _library;
  final ListeningLog? _log;

  List<_Heard> _heard = [];
  List<Song>? _resolvedFrom;
  Map<AutoPlaylist, List<Song>> _songs = const {};

  QueueItem? _item;
  Duration _at = Duration.zero;
  Duration _listened = Duration.zero;
  bool _counted = false;
  DateTime _start = DateTime(2000);
  Duration _written = Duration.zero;

  List<Song> songsOf(AutoPlaylist playlist) => _songs[playlist] ?? const [];

  void _onPosition() {
    final i = _playback.index;
    final item = i == null ? null : _playback.queue[i];
    final at = _playback.position.value;
    final step = at - _at;
    _at = at;
    // Autre morceau, ou le même relancé depuis le début.
    if (!identical(item, _item) ||
        (_counted && at < const Duration(seconds: 2))) {
      _write();
      _item = item;
      _listened = _written = Duration.zero;
      _start = DateTime.now();
      _counted = false;
      return;
    }
    // Un saut dans le morceau n'est pas du temps écouté.
    if (item == null ||
        step <= Duration.zero ||
        step > const Duration(seconds: 3)) {
      return;
    }
    _listened += step;
    if (_counted) return;
    final half = _playback.duration ~/ 2;
    const enough = Duration(seconds: 30);
    if (_listened >= enough || (half > Duration.zero && _listened >= half)) {
      _counted = true;
      _count(item.song);
      _write();
    }
  }

  /// En pause, l'app peut être fermée sans prévenir : noter tout de suite.
  void _onPlayback() {
    if (!_playback.playing) _write();
  }

  void _write() {
    final song = _item?.song;
    // Moins de trois secondes : un simple passage dans la liste.
    if (song == null ||
        _listened < const Duration(seconds: 3) ||
        _listened - _written < const Duration(seconds: 1)) {
      return;
    }
    _written = _listened;
    _log?.add(Listen.of(song, _start, _listened)).ignore();
  }

  void _count(Song song) {
    final lookup = SongLookup([song]);
    final known =
        _heard.where((h) => lookup.findRenamed(h.ref) != null).firstOrNull;
    _heard = [
      _Heard(SongRef.of(song), (known?.count ?? 0) + 1, DateTime.now()),
      ..._heard.where((h) => !identical(h, known)),
    ];
    _prefs
        .setString(
          _key,
          jsonEncode([
            for (final h in _heard)
              {
                ...h.ref.toJson(),
                'n': h.count,
                'at': h.last.millisecondsSinceEpoch,
              },
          ]),
        )
        .ignore();
    _resolvedFrom = null;
    _resolve();
  }

  void _read() {
    final source = _prefs.getString(_key);
    if (source == null) return;
    try {
      _heard = [
        for (final j
            in (jsonDecode(source) as List<dynamic>)
                .cast<Map<String, dynamic>>())
          _Heard(
            SongRef.fromJson(j),
            j['n'] as int,
            DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
          ),
      ];
    } catch (e) {
      debugPrint('Écoutes illisibles : $e');
      _prefs.setString('$_key.illisible', source).ignore();
    }
  }

  void _resolve() {
    final all = _library.sorted;
    if (identical(all, _resolvedFrom)) return;
    _resolvedFrom = all;
    final lookup = SongLookup(all);
    final found = [
      for (final h in _heard)
        if (lookup.findRenamed(h.ref) case final song?) (heard: h, song: song),
    ];
    final ids = {for (final f in found) f.song.id};
    final most = [...found]..sort((a, b) {
      final byCount = b.heard.count - a.heard.count;
      return byCount != 0 ? byCount : b.heard.last.compareTo(a.heard.last);
    });
    _songs = {
      AutoPlaylist.most: [for (final f in most.take(_limit)) f.song],
      AutoPlaylist.recent: [for (final f in found.take(_limit)) f.song],
      AutoPlaylist.never: sortSongs([
        ...all.where((s) => !ids.contains(s.id)),
      ], SortMode.title),
    };
    notifyListeners();
  }

  @override
  void dispose() {
    _playback.position.removeListener(_onPosition);
    _playback.removeListener(_onPlayback);
    _library.removeListener(_resolve);
    super.dispose();
  }
}
