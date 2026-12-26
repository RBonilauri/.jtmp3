import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/artists.dart';
import '../core/genres.dart';
import '../core/library_index.dart';
import '../core/music_match.dart';
import '../core/song.dart';
import '../core/song_group.dart';
import '../core/tag_edit.dart';
import '../core/title_cleaner.dart';
import 'cover_store.dart';
import 'library_controller.dart';
import 'music_search.dart';
import 'natif.dart';
import 'tag_editor.dart';

/// Correction proposée pour un morceau.
class Proposal {
  const Proposal({
    required this.song,
    required this.title,
    required this.artist,
    required this.sure,
    this.why = '',
    this.album,
    this.year,
    this.genre,
    this.coverId = '',
    this.fileName,
  });

  final Song song;
  final String title;
  final String artist;
  final bool sure;

  /// Ce qui fait hésiter.
  final String why;

  /// Ajoutés seulement s'ils manquent dans le fichier.
  final String? album;
  final String? year;
  final String? genre;
  final String coverId;

  /// Nouveau nom du fichier, `null` s'il est déjà bon.
  final String? fileName;

  bool get changesTags =>
      title != song.title ||
      artist != song.artist ||
      album != null ||
      year != null ||
      genre != null;
  bool get isEmpty => !changesTags && fileName == null;
}

/// Prépare le grand nettoyage : rien n'est écrit sans [apply].
class Cleaner extends ChangeNotifier {
  Cleaner(
    this._prefs,
    this._library,
    this._editor,
    this._covers,
    this._search,
    this._natif,
  ) : _rename = _prefs.getBool(_renameKey) ?? true {
    _readDone();
    _keptDoubles = {...?_prefs.getStringList(_doublesKey)};
    _readFound();
    _library.addListener(_onLibrary);
  }

  static const _renameKey = 'clean.rename';
  static const _keptKey = 'clean.kept';
  static const _foundKey = 'clean.found';
  static const _doneKey = 'clean.done';
  static const _doublesKey = 'clean.doubles';

  /// Recherche élargie en 1.8 : ce qui n'avait rien donné est recherché.
  static const _levelKey = 'clean.level';
  static const _level = 2;
  static const _label = 'Nettoyage';

  final SharedPreferences _prefs;
  final LibraryController _library;
  final TagEditor _editor;
  final CoverStore _covers;
  final MusicSearch _search;
  final Natif _natif;

  bool _rename;

  /// Morceaux nettoyés ou laissés tels quels, par numéro et par nom de
  /// fichier. La valeur dit comment ils étaient avant : annuler un nettoyage
  /// les fait revenir. Vide s'ils ne doivent revenir que sur demande.
  final _done = <String, String>{};

  /// Doublons à garder.
  late Set<String> _keptDoubles;
  Map<String, String> _genres = const {};

  /// Styles de la bibliothèque, tels qu'ils y sont écrits.
  Map<String, String> _written = const {};

  /// Résultats par morceau ; `null` : cherché, rien trouvé.
  final _found = <String, FoundSong?>{};
  final _names = <String, CleanName>{};
  final _manual = <String, (String, String)>{};
  Set<String> _known = const {};
  List<Song>? _from;
  List<Proposal>? _proposals;
  List<List<Song>>? _duplicates;
  List<Song>? _cleaned;

  /// Recherche en cours sur internet.
  bool searching = false;

  /// Raison d'un arrêt de la recherche, sinon `null`.
  String? problem;

  static String _key(Song s) => '${s.id}/${s.duration.inMilliseconds}';
  static String _fileKey(Song s) =>
      'f:${s.fileName}/${s.duration.inMilliseconds}';
  static String _state(Song s) =>
      jsonEncode([s.title, s.artist, s.album, s.year, s.genre, s.fileName]);

  bool isCleaned(Song song) {
    final before = _done[_key(song)] ?? _done[_fileKey(song)];
    return before != null && before != _state(song);
  }

  /// Morceaux qui ne sont plus proposés, par titre.
  List<Song> get cleaned {
    _prepare();
    return _cleaned ??= sortSongs([
      ..._library.sorted.where(isCleaned),
    ], SortMode.title);
  }

  void _mark(Song song, String before) {
    _done[_key(song)] = before;
    _done[_fileKey(song)] = before;
  }

  void _saveDone() => _prefs.setString(_doneKey, jsonEncode(_done)).ignore();

  void _readDone() {
    // Avant la 1.8 : seulement les morceaux laissés tels quels.
    for (final k in _prefs.getStringList(_keptKey) ?? const <String>[]) {
      _done[k] = '';
    }
    final source = _prefs.getString(_doneKey);
    if (source == null) return;
    try {
      _done
        ..clear()
        ..addAll((jsonDecode(source) as Map<String, dynamic>).cast());
    } catch (e) {
      debugPrint('Morceaux nettoyés illisibles : $e');
    }
  }

  /// Retrouve dans l'historique les nettoyages faits avant la 1.8.
  void _recover(List<Song> songs) {
    if (songs.isEmpty || _prefs.containsKey(_doneKey)) return;
    final byId = {for (final s in songs) s.id: s};
    for (final batch in _editor.history.where((b) => b.label == _label)) {
      for (final f in batch.files) {
        final song = byId[f.id];
        if (song != null && f.matches(song.fileName)) _mark(song, '');
      }
    }
    _saveDone();
  }

  bool get rename => _rename;
  set rename(bool value) {
    _rename = value;
    _prefs.setBool(_renameKey, value).ignore();
    _refresh();
  }

  /// Morceaux encore à nettoyer, et ceux déjà cherchés parmi eux.
  int get total => _library.sorted.where((s) => !isCleaned(s)).length;
  int get searched =>
      _library.sorted
          .where((s) => !isCleaned(s) && _found.containsKey(_key(s)))
          .length;

  void _onLibrary() {
    if (identical(_from, _library.sorted)) return;
    _refresh();
  }

  void _refresh() {
    _proposals = null;
    _duplicates = null;
    _cleaned = null;
    notifyListeners();
  }

  void _prepare() {
    final songs = _library.sorted;
    if (identical(songs, _from)) return;
    _from = songs;
    _names.clear();
    _known = knownArtists(songs);
    _genres = usualGenres(songs);
    _written = {
      for (final s in songs)
        for (final style in stylesIn(s.genre)) fold(style): style,
    };
    _recover(songs);
  }

  CleanName _nameOf(Song song) => _names[song.id] ??= cleanName(song, _known);

  List<Proposal> get proposals {
    _prepare();
    return _proposals ??= [
      for (final s in _library.sorted)
        if (!isCleaned(s))
          if (_propose(s) case final p when !p.isEmpty) p,
    ];
  }

  Proposal _propose(Song song) {
    final name = _nameOf(song);
    final locked = name.locked && !_manual.containsKey(song.id);
    var found = _found[_key(song)];
    // Internet peut compléter l'album, pas changer le titre ni l'artiste.
    if (locked &&
        found != null &&
        (nameKey(withoutGuests(found.title)) !=
                nameKey(withoutGuests(name.title)) ||
            nameKey(found.artist) != nameKey(name.artist))) {
      found = null;
    }
    var title = name.title;
    var artist = name.artist;
    var sure = name.sure;
    var why = name.why;
    final several = artistsIn(artist).length > 1;
    if (found != null && found.sure) {
      title = found.title;
      if (!several) artist = found.artist;
      sure = true;
      why = '';
    } else if (found != null && artist.isEmpty) {
      artist = found.artist;
      sure = false;
      why = 'Artiste trouvé sur internet, à confirmer';
    } else if (found != null && several) {
      // Un duo écrit à la main garde ses deux artistes.
    } else if (found != null) {
      final same =
          nameKey(withoutGuests(found.title)) ==
              nameKey(withoutGuests(title)) &&
          nameKey(found.artist) == nameKey(artist);
      if (!same) {
        title = found.title;
        artist = found.artist;
        sure = false;
        why = 'Proche sur internet, à confirmer';
      } else if ((song.album.isEmpty && found.album.isNotEmpty) ||
          (song.year == 0 && found.year.isNotEmpty)) {
        sure = false;
        why = 'Même titre et même artiste, mais pas la même durée';
      }
    }
    if (_manual[song.id] case (final t, final a)) {
      title = t;
      artist = a;
      sure = true;
      why = '';
    }
    // Un nom écrit à la main peut contredire ce qui a été trouvé.
    final trusted =
        found != null &&
        (!_manual.containsKey(song.id) ||
            nameKey(withoutGuests(found.title)) ==
                nameKey(withoutGuests(title)));
    final usual = _genres[fold(mainArtist(artist))] ?? '';
    final genre =
        usual.isNotEmpty
            ? usual
            : trusted
            ? _written[fold(found.genre)] ?? found.genre
            : '';
    final wanted = fileNameFor(title, artist);
    return Proposal(
      song: song,
      title: title,
      artist: artist,
      sure: sure,
      why: why,
      album:
          trusted && song.album.isEmpty && found.album.isNotEmpty
              ? found.album
              : null,
      year:
          trusted && song.year == 0 && found.year.isNotEmpty
              ? found.year
              : null,
      genre: song.genre.isEmpty && genre.isNotEmpty ? genre : null,
      coverId: trusted ? found.coverId : '',
      fileName:
          _rename && !locked && !sameFileName(song.fileName, wanted)
              ? wanted
              : null,
    );
  }

  /// Corrige une proposition à la main.
  void correct(Song song, String title, String artist) {
    _manual[song.id] = (title.trim(), artist.trim());
    _refresh();
  }

  /// Ne plus proposer de changer ce morceau.
  void keep(Iterable<Song> songs) {
    for (final s in songs) {
      _mark(s, '');
    }
    _saveDone();
    _refresh();
  }

  /// Proposer de nouveau ce morceau.
  void propose(Song song) {
    _done
      ..remove(_key(song))
      ..remove(_fileKey(song));
    _saveDone();
    _refresh();
  }

  static String _groupKey(List<Song> group) =>
      ([for (final s in group) _key(s)]..sort()).join(' ');

  /// Ne plus montrer ces doublons.
  void keepDoubles(List<Song> group) {
    _keptDoubles.add(_groupKey(group));
    _prefs.setStringList(_doublesKey, [..._keptDoubles]).ignore();
    _refresh();
  }

  /// Même titre, même artiste et même durée, à trois secondes près.
  List<List<Song>> get duplicates {
    _prepare();
    return _duplicates ??= _findDuplicates();
  }

  List<List<Song>> _findDuplicates() {
    final same = <String, List<Song>>{};
    for (final s in _library.sorted) {
      final p = isCleaned(s) ? null : _propose(s);
      final key =
          '${nameKey(withoutGuests(p?.title ?? s.title))}/'
          '${nameKey(p?.artist ?? s.artist)}';
      if (key != '/') (same[key] ??= []).add(s);
    }
    final groups = <List<Song>>[];
    for (final songs in same.values) {
      final left = [...songs]..sort((a, b) => a.duration.compareTo(b.duration));
      while (left.length > 1) {
        final first = left.removeAt(0);
        final group = [
          first,
          ...left.where(
            (s) => s.duration - first.duration <= const Duration(seconds: 3),
          ),
        ];
        left.removeWhere(group.contains);
        if (group.length > 1 && !_keptDoubles.contains(_groupKey(group))) {
          groups.add(group..sort(_bestFirst));
        }
      }
    }
    return groups;
  }

  /// Le mieux renseigné d'abord, puis le plus ancien.
  static int _bestFirst(Song a, Song b) {
    int filled(Song s) =>
        [
          s.artist.isNotEmpty,
          s.album.isNotEmpty,
          s.genre.isNotEmpty,
          s.year > 0,
        ].where((f) => f).length;
    final byInfo = filled(b) - filled(a);
    return byInfo != 0 ? byInfo : a.addedAt.compareTo(b.addedAt);
  }

  /// Cherche les morceaux restants, un par seconde. Se met en pause avec
  /// [pauseSearch] et reprend où elle en était.
  Future<void> startSearch() async {
    if (searching) return;
    searching = true;
    problem = null;
    notifyListeners();
    _prepare();
    // Les plus incertains d'abord.
    final left = [
      ..._library.sorted.where(
        (s) => !isCleaned(s) && !_found.containsKey(_key(s)),
      ),
    ];
    final doubtful = [...left.where((s) => !_nameOf(s).sure)];
    final others = [...left.where((s) => _nameOf(s).sure)];
    var n = 0;
    for (final song in [...doubtful, ...others]) {
      if (!searching) break;
      if (!await _searchOne(song)) {
        problem =
            'Internet ne répond pas. La recherche reprendra où elle '
            "s'est arrêtée.";
        break;
      }
      if (++n % 10 == 0) _saveFound();
      // Relire 1 600 propositions à chaque seconde ferait ramer l'écran.
      if (n % 5 == 0) {
        _refresh();
      } else {
        notifyListeners();
      }
    }
    searching = false;
    _saveFound();
    _refresh();
  }

  /// Trois essais. Faux si internet ne répond pas.
  Future<bool> _searchOne(Song song) async {
    final name = _nameOf(song);
    for (var attempt = 1; ; attempt++) {
      try {
        _found[_key(song)] = await _look(name, song);
        return true;
      } catch (e) {
        debugPrint('Recherche : $e');
        if (attempt == 3) return false;
        await Future<void>.delayed(Duration(seconds: attempt));
      }
    }
  }

  /// Le nom exact, puis une écriture proche, puis le titre seul si l'artiste
  /// n'est qu'une supposition.
  Future<FoundSong?> _look(CleanName name, Song song) async {
    final duration = song.duration;
    final (:title, :artist) = (
      title: name.title,
      artist:
          artistsIn(name.artist).length > 1
              ? mainArtist(name.artist)
              : name.artist,
    );
    final exact = bestMatch(
      await _search.search(searchQuery(title, artist, swap: !name.sure)),
      title: title,
      artist: artist,
      duration: duration,
    );
    if (exact != null && (exact.album.isNotEmpty || song.album.isNotEmpty)) {
      return exact;
    }
    final near = bestMatch(
      await _search.search(wideQuery(title, artist)),
      title: title,
      artist: artist,
      duration: duration,
      wide: true,
    );
    if (exact != null) {
      // Bon nom, mais sans album : le prendre à la même chanson.
      return near == null ? exact : exact.completedBy(near);
    }
    if (near != null || name.sure || artist.isEmpty) return near;
    return bestMatch(
      await _search.search(searchQuery(title, '')),
      title: title,
      artist: '',
      duration: duration,
    );
  }

  void pauseSearch() {
    searching = false;
    notifyListeners();
  }

  void _saveFound() {
    _prefs.setInt(_levelKey, _level).ignore();
    _prefs
        .setString(
          _foundKey,
          jsonEncode({
            for (final e in _found.entries) e.key: e.value?.toJson(),
          }),
        )
        .ignore();
  }

  void _readFound() {
    final source = _prefs.getString(_foundKey);
    if (source == null) return;
    final old = (_prefs.getInt(_levelKey) ?? 1) < _level;
    try {
      for (final e in (jsonDecode(source) as Map<String, dynamic>).entries) {
        final found =
            e.value == null
                ? null
                : FoundSong.fromJson(e.value as Map<String, dynamic>);
        if (old && (found == null || !found.sure || found.album.isEmpty)) {
          continue;
        }
        _found[e.key] = found;
      }
    } catch (e) {
      debugPrint('Recherches illisibles : $e');
    }
  }

  /// Écrit les corrections choisies dans les MP3.
  Future<EditOutcome> apply(List<Proposal> chosen) async {
    final byId = {for (final p in chosen) p.song.id: p};
    String? changed(String now, String wanted) => now == wanted ? null : wanted;
    final outcome = await _editor.apply(
      [for (final p in chosen) p.song],
      (song) {
        final p = byId[song.id]!;
        return TagEdit(
          title: changed(song.title, p.title),
          artist: changed(song.artist, p.artist),
          album: p.album,
          year: p.year,
          genre: p.genre,
        );
      },
      renameTo: (song) => byId[song.id]!.fileName,
      label: _label,
    );
    if (outcome.done > 0) {
      final now = {for (final s in _library.sorted) s.id: s};
      for (final id in outcome.ids) {
        _manual.remove(id);
        final song = now[id];
        if (song == null) continue;
        // Rien n'a bougé (nom refusé par Android) : ne pas insister.
        final before = _state(byId[id]!.song);
        _mark(song, before == _state(song) ? '' : before);
      }
      _saveDone();
      _refresh();
      _addCovers(chosen).ignore();
    }
    return outcome;
  }

  /// Ajoute dans l'app les pochettes manquantes ; les MP3 n'y gagnent rien.
  Future<void> _addCovers(List<Proposal> chosen) async {
    final now = {for (final s in _library.sorted) s.id: s};
    try {
      final folder = '${await _natif.filesDir()}/pochettes';
      for (final p in chosen) {
        final song = now[p.song.id];
        if (p.coverId.isEmpty || song == null) continue;
        if (await _covers.path(song, large: false) != null) continue;
        final file = File('$folder/${p.coverId}.jpg');
        if (await file.exists() || await _search.cover(p.coverId, file)) {
          _covers.choose([song], file.path);
        }
      }
    } catch (e) {
      debugPrint('Pochettes : $e');
    }
  }

  @override
  void dispose() {
    searching = false;
    _library.removeListener(_onLibrary);
    super.dispose();
  }
}
