import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/genres.dart';
import '../core/library_index.dart';
import '../core/playlist.dart';
import '../core/song.dart';
import '../core/song_group.dart';
import 'music_source.dart';

enum LibraryStatus { loading, needsPermission, ready, failed }

class LibraryController extends ChangeNotifier {
  LibraryController(this._source, this._prefs) {
    for (final kind in [null, ...GroupKind.values]) {
      final saved = SortMode.values.asNameMap()[_prefs.getString(_key(kind))];
      _sorts[kind] = sortsFor(kind).contains(saved) ? saved! : SortMode.title;
    }
    try {
      _styles = StyleTree(
        (jsonDecode(_prefs.getString(_stylesKey) ?? '{}')
                as Map<String, dynamic>)
            .cast(),
      );
    } catch (e) {
      debugPrint('Rangement des styles illisible : $e');
    }
  }

  static String _key(GroupKind? kind) =>
      kind == null ? 'sort' : 'sort.${kind.name}';
  static const _manualKey = 'sort.manual';
  static const _stylesKey = 'styles.parents';
  static const _guestsKey = 'play.guests';

  /// Tris proposés pour les morceaux (`null`) ou pour un type de groupe.
  static List<SortMode> sortsFor(GroupKind? kind) => switch (kind) {
    null => const [
      SortMode.recent,
      SortMode.title,
      SortMode.artist,
      SortMode.manual,
    ],
    GroupKind.album => const [
      SortMode.recent,
      SortMode.title,
      SortMode.artist,
      SortMode.count,
    ],
    _ => const [SortMode.recent, SortMode.title, SortMode.count],
  };

  final MusicSource _source;
  final SharedPreferences _prefs;

  LibraryStatus status = LibraryStatus.loading;

  /// L'accès a été refusé au moins une fois : proposer les réglages.
  bool refused = false;

  List<Song> _all = const [];
  final _sorts = <GroupKind?, SortMode>{};
  String _query = '';

  /// Tous les morceaux, triés : c'est l'ordre de lecture.
  List<Song> sorted = const [];

  /// Les morceaux affichés, après recherche.
  List<Song> visible = const [];

  List<SongGroup> _artists = const [];
  List<SongGroup> _albums = const [];
  Map<String, List<Song>> _mates = const {};
  List<SongGroup> _genres = const [];
  List<SongGroup> artists = const [];
  List<SongGroup> albums = const [];
  List<SongGroup> genres = const [];

  StyleTree _styles = const StyleTree();

  /// Sous-styles et grands styles.
  StyleTree get styles => _styles;

  /// Range [style] sous [parent], ou en fait un grand style si `null`.
  void setStyleParent(String style, String? parent) {
    _styles = StyleTree({..._styles.chosen, fold(style): parent ?? ''});
    _prefs.setString(_stylesKey, jsonEncode(_styles.chosen)).ignore();
    _genres = genresOf(_all, _styles);
    _resort();
    notifyListeners();
  }

  /// Lire aussi les featurings d'un artiste, pour tous les artistes.
  bool get withGuests => _prefs.getBool(_guestsKey) ?? true;
  set withGuests(bool value) {
    _prefs.setBool(_guestsKey, value).ignore();
    notifyListeners();
  }

  /// Tri des morceaux, ou celui des groupes [kind].
  SortMode sortOf([GroupKind? kind]) => _sorts[kind]!;
  String get query => _query;

  Future<void> load() async {
    try {
      if (!await _source.hasPermission()) {
        status = LibraryStatus.needsPermission;
      } else {
        _all = await _source.songs();
        _artists = artistsOf(_all);
        _albums = albumsOf(_all);
        _mates = {
          for (final g in _albums)
            if (!g.unknown)
              for (final id in {for (final s in g.songs) s.albumId})
                id: [...g.songs.take(5)],
        };
        _genres = genresOf(_all, _styles);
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

  /// Quelques morceaux du même album, pour leur emprunter une pochette.
  List<Song> albumMates(Song song) =>
      song.album.isEmpty ? const [] : _mates[song.albumId] ?? const [];

  Future<void> askPermission() async {
    refused = !await _source.requestPermission();
    await load();
  }

  Future<void> openSettings() => _source.openSettings();

  void setSort(SortMode mode, [GroupKind? kind]) {
    if (mode == _sorts[kind]) return;
    // Le premier tri manuel part de l'ordre affiché.
    if (mode == SortMode.manual && !_prefs.containsKey(_manualKey)) {
      _saveManual(sorted);
    }
    _sorts[kind] = mode;
    _prefs.setString(_key(kind), mode.name).ignore();
    _resort();
    notifyListeners();
  }

  /// Tri manuel : place le morceau [from] à [to], une fois retiré.
  void moveSong(int from, int to) {
    final songs = [...sorted];
    songs.insert(to, songs.removeAt(from));
    _setManual(songs);
  }

  /// Tri manuel : met [songs] en tête, dans leur ordre actuel.
  void moveToTop(List<Song> songs) {
    final ids = {for (final s in songs) s.id};
    _setManual([
      ...sorted.where((s) => ids.contains(s.id)),
      ...sorted.where((s) => !ids.contains(s.id)),
    ]);
  }

  void _setManual(List<Song> songs) {
    _saveManual(songs);
    sorted = songs;
    _filter();
    notifyListeners();
  }

  void _saveManual(List<Song> songs) =>
      _prefs
          .setString(
            _manualKey,
            jsonEncode([for (final s in songs) SongRef.of(s).toJson()]),
          )
          .ignore();

  /// Ordre choisi à la main ; les nouveaux MP3 arrivent tout en haut.
  List<Song> _manual() {
    final recent = sortSongs(_all, SortMode.recent);
    final source = _prefs.getString(_manualKey);
    if (source == null) return recent;
    try {
      final lookup = SongLookup(_all);
      final placed = {
        for (final r in jsonDecode(source) as List<dynamic>)
          if (lookup.findRenamed(SongRef.fromJson(r as Map<String, dynamic>))
              case final song?)
            song.id: song,
      };
      return [
        ...recent.where((s) => !placed.containsKey(s.id)),
        ...placed.values,
      ];
    } catch (e) {
      debugPrint('Tri manuel illisible : $e');
      return recent;
    }
  }

  void setQuery(String query) {
    _query = query;
    _filter();
    notifyListeners();
  }

  void _resort() {
    final sort = sortOf();
    sorted = sort == SortMode.manual ? _manual() : sortSongs(_all, sort);
    _artists = sortGroups(_artists, sortOf(GroupKind.artist));
    _albums = sortGroups(_albums, sortOf(GroupKind.album));
    _genres = sortGroups(_genres, sortOf(GroupKind.genre));
    _filter();
  }

  void _filter() {
    visible = searchSongs(sorted, _query);
    // Sans recherche : pas les simples invités, ni les sous-styles.
    final searching = _query.trim().isNotEmpty;
    artists = searchEntries(
      [..._artists.where((g) => searching || g.songs.isNotEmpty)],
      _query,
      (g) => g.title,
    );
    albums = searchEntries(_albums, _query, (g) => '${g.title} ${g.subtitle}');
    genres = searchEntries(
      [..._genres.where((g) => searching || g.parent.isEmpty)],
      _query,
      (g) => g.title,
    );
  }
}
