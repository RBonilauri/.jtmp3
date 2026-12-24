import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/playlist.dart';
import '../core/song.dart';
import 'library_controller.dart';

/// Favoris et playlists de l'utilisateur, enregistrés sur le téléphone.
class PlaylistController extends ChangeNotifier {
  PlaylistController(this._prefs, this._library) {
    _playlists = _read();
    _library.addListener(_resolve);
    _resolve();
  }

  static const _key = 'playlists';

  final SharedPreferences _prefs;
  final LibraryController _library;
  late List<Playlist> _playlists;
  SongLookup _lookup = SongLookup(const []);
  List<Song>? _resolvedFrom;
  Map<String, List<Song>> _songs = const {};
  Set<String> _favorites = const {};
  Set<String> _edited = const {};

  /// Favoris d'abord, puis les autres par ordre de création.
  List<Playlist> get playlists => _playlists;

  Playlist? byId(String id) => _playlists.where((p) => p.id == id).firstOrNull;

  /// Morceaux encore présents sur le téléphone, dans l'ordre choisi.
  List<Song> songsOf(String id) => _songs[id] ?? const [];

  bool isFavorite(Song song) => _favorites.contains(song.id);

  void toggleFavorite(Song song) =>
      isFavorite(song)
          ? remove(Playlist.favoritesId, song)
          : add(Playlist.favoritesId, [song]);

  Playlist create(String name) {
    final playlist = Playlist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      refs: const [],
    );
    _save([..._playlists, playlist]);
    return playlist;
  }

  void rename(String id, String name) =>
      _update(id, (p) => p.copyWith(name: name.trim()));

  void delete(String id) =>
      _save([..._playlists.where((p) => p.id != id || p.isFavorites)]);

  /// Ajoute les morceaux absents et renvoie leur nombre.
  int add(String id, List<Song> songs) {
    final present = {for (final s in songsOf(id)) s.id};
    final added = songs.where((s) => present.add(s.id)).toList();
    if (added.isNotEmpty) {
      _update(
        id,
        (p) => p.copyWith(refs: [...p.refs, ...added.map(SongRef.of)]),
      );
    }
    return added.length;
  }

  void remove(String id, Song song) => _update(
    id,
    (p) => p.copyWith(refs: [...p.refs.where((r) => _find(r)?.id != song.id)]),
  );

  /// Déplace un morceau ; [to] est sa place une fois retiré de la liste.
  void move(String id, int from, int to) {
    final songs = [...songsOf(id)];
    songs.insert(to, songs.removeAt(from));
    _update(
      id,
      (p) => p.copyWith(
        refs: [
          ...songs.map(SongRef.of),
          // Fichiers absents pour l'instant (carte SD retirée) : gardés.
          ...p.refs.where((r) => _find(r) == null),
        ],
      ),
    );
  }

  /// Garde dans les playlists les morceaux [ids], dont le titre ou l'artiste
  /// vient de changer, pendant que [reload] relit la bibliothèque.
  Future<void> follow(Set<String> ids, Future<void> Function() reload) async {
    _edited = ids;
    try {
      await reload();
      _save([
        for (final p in _playlists)
          p.copyWith(
            refs: [
              for (final r in p.refs)
                switch (ids.contains(r.id) ? _find(r) : null) {
                  final song? => SongRef.of(song),
                  null => r,
                },
            ],
          ),
      ]);
    } finally {
      _edited = const {};
    }
  }

  Song? _find(SongRef ref) => _lookup.find(ref, edited: _edited);

  void _update(String id, Playlist Function(Playlist) change) =>
      _save([for (final p in _playlists) p.id == id ? change(p) : p]);

  void _save(List<Playlist> playlists) {
    _playlists = playlists;
    _prefs
        .setString(_key, jsonEncode([for (final p in playlists) p.toJson()]))
        .ignore();
    _resolvedFrom = null;
    _resolve();
  }

  List<Playlist> _read() {
    final source = _prefs.getString(_key);
    if (source != null) {
      try {
        return [
          for (final p in jsonDecode(source) as List<dynamic>)
            Playlist.fromJson(p as Map<String, dynamic>),
        ];
      } catch (e) {
        debugPrint('Playlists illisibles : $e');
        _prefs.setString('$_key.illisible', source).ignore();
      }
    }
    return const [Playlist.emptyFavorites];
  }

  void _resolve() {
    final all = _library.sorted;
    if (identical(all, _resolvedFrom)) return;
    _resolvedFrom = all;
    _lookup = SongLookup(all);
    _songs = {
      for (final p in _playlists)
        p.id: [
          for (final r in p.refs)
            if (_find(r) case final song?) song,
        ],
    };
    _favorites = {for (final s in songsOf(Playlist.favoritesId)) s.id};
    notifyListeners();
  }

  @override
  void dispose() {
    _library.removeListener(_resolve);
    super.dispose();
  }
}
