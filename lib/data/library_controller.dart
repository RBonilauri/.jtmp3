import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/library_index.dart';
import '../core/song.dart';
import '../core/song_group.dart';
import 'music_source.dart';

enum LibraryStatus { loading, needsPermission, ready, failed }

class LibraryController extends ChangeNotifier {
  LibraryController(this._source, this._prefs)
    : _sort =
          _prefs.getString(_sortKey) == SortMode.recent.name
              ? SortMode.recent
              : SortMode.title;

  static const _sortKey = 'sort';

  final MusicSource _source;
  final SharedPreferences _prefs;

  LibraryStatus status = LibraryStatus.loading;

  /// L'accès a été refusé au moins une fois : proposer les réglages.
  bool refused = false;

  List<Song> _all = const [];
  SortMode _sort;
  String _query = '';

  /// Tous les morceaux, triés : c'est l'ordre de lecture.
  List<Song> sorted = const [];

  /// Les morceaux affichés, après recherche.
  List<Song> visible = const [];

  List<SongGroup> _artists = const [];
  List<SongGroup> _albums = const [];
  List<SongGroup> _genres = const [];
  List<SongGroup> artists = const [];
  List<SongGroup> albums = const [];
  List<SongGroup> genres = const [];

  SortMode get sort => _sort;
  String get query => _query;

  Future<void> load() async {
    try {
      if (!await _source.hasPermission()) {
        status = LibraryStatus.needsPermission;
      } else {
        _all = await _source.songs();
        _artists = artistsOf(_all);
        _albums = albumsOf(_all);
        _genres = genresOf(_all);
        _resort();
        status = LibraryStatus.ready;
      }
    } catch (error, stack) {
      debugPrint('Lecture du dossier Music impossible : $error\n$stack');
      // Une actualisation ratée ne vide pas une liste déjà affichée.
      if (status != LibraryStatus.ready) status = LibraryStatus.failed;
    }
    notifyListeners();
  }

  /// Tous les groupes, sans tenir compte de la recherche.
  List<SongGroup> allOf(GroupKind kind) => switch (kind) {
    GroupKind.artist => _artists,
    GroupKind.album => _albums,
    GroupKind.genre => _genres,
  };

  Future<void> askPermission() async {
    refused = !await _source.requestPermission();
    await load();
  }

  Future<void> openSettings() => _source.openSettings();

  void setSort(SortMode mode) {
    if (mode == _sort) return;
    _sort = mode;
    _prefs.setString(_sortKey, mode.name).ignore();
    _resort();
    notifyListeners();
  }

  void setQuery(String query) {
    _query = query;
    _filter();
    notifyListeners();
  }

  void _resort() {
    sorted = sortSongs(_all, _sort);
    _artists = sortGroups(_artists, _sort);
    _albums = sortGroups(_albums, _sort);
    _genres = sortGroups(_genres, _sort);
    _filter();
  }

  void _filter() {
    visible = searchSongs(sorted, _query);
    artists = searchEntries(_artists, _query, (g) => g.title);
    albums = searchEntries(_albums, _query, (g) => '${g.title} ${g.subtitle}');
    genres = searchEntries(_genres, _query, (g) => g.title);
  }
}
