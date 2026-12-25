import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/music_match.dart';
import '../core/song.dart';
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
  final String coverId;

  /// Nouveau nom du fichier, `null` s'il est déjà bon.
  final String? fileName;

  bool get changesTags =>
      title != song.title ||
      artist != song.artist ||
      album != null ||
      year != null;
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
    _kept = {...?_prefs.getStringList(_keptKey)};
    _readFound();
    _library.addListener(_onLibrary);
  }

  static const _renameKey = 'clean.rename';
  static const _keptKey = 'clean.kept';
  static const _foundKey = 'clean.found';

  final SharedPreferences _prefs;
  final LibraryController _library;
  final TagEditor _editor;
  final CoverStore _covers;
  final MusicSearch _search;
  final Natif _natif;

  bool _rename;

  /// Morceaux que l'utilisateur veut laisser tels quels.
  late Set<String> _kept;

  /// Résultats par morceau ; `null` : cherché, rien trouvé.
  final _found = <String, FoundSong?>{};
  final _names = <String, CleanName>{};
  final _manual = <String, (String, String)>{};
  Set<String> _known = const {};
  List<Song>? _from;
  List<Proposal>? _proposals;
  List<List<Song>>? _duplicates;

  /// Recherche en cours sur internet.
  bool searching = false;

  /// Raison d'un arrêt de la recherche, sinon `null`.
  String? problem;

  static String _key(Song s) => '${s.id}/${s.duration.inMilliseconds}';

  bool get rename => _rename;
  set rename(bool value) {
    _rename = value;
    _prefs.setBool(_renameKey, value).ignore();
    _refresh();
  }

  int get total => _library.sorted.length;
  int get searched =>
      _library.sorted.where((s) => _found.containsKey(_key(s))).length;

  void _onLibrary() {
    if (identical(_from, _library.sorted)) return;
    _refresh();
  }

  void _refresh() {
    _proposals = null;
    _duplicates = null;
    notifyListeners();
  }

  void _prepare() {
    final songs = _library.sorted;
    if (identical(songs, _from)) return;
    _from = songs;
    _names.clear();
    _known = knownArtists(songs);
  }

  CleanName _nameOf(Song song) => _names[song.id] ??= cleanName(song, _known);

  List<Proposal> get proposals {
    _prepare();
    return _proposals ??= [
      for (final s in _library.sorted)
        if (!_kept.contains(_key(s)))
          if (_propose(s) case final p when !p.isEmpty) p,
    ];
  }

  Proposal _propose(Song song) {
    final name = _nameOf(song);
    final found = _found[_key(song)];
    var title = name.title;
    var artist = name.artist;
    var sure = name.sure;
    var why = name.why;
    if (found != null && found.sure) {
      title = found.title;
      artist = found.artist;
      sure = true;
      why = '';
    } else if (found != null && artist.isEmpty) {
      artist = found.artist;
      sure = false;
      why = 'Artiste trouvé sur internet, à confirmer';
    }
    if (_manual[song.id] case (final t, final a)) {
      title = t;
      artist = a;
      sure = true;
      why = '';
    }
    final trusted = found != null && found.sure;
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
      coverId: trusted ? found.coverId : '',
      fileName: _rename && !sameFileName(song.fileName, wanted) ? wanted : null,
    );
  }

  /// Corrige une proposition à la main.
  void correct(Song song, String title, String artist) {
    _manual[song.id] = (title.trim(), artist.trim());
    _refresh();
  }

  /// Ne plus proposer de changer ce morceau.
  void keep(Song song) {
    _kept.add(_key(song));
    _prefs.setStringList(_keptKey, [..._kept]).ignore();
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
      final p = _propose(s);
      final key = '${nameKey(withoutGuests(p.title))}/${nameKey(p.artist)}';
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
        if (group.length > 1) groups.add(group..sort(_bestFirst));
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
      ..._library.sorted.where((s) => !_found.containsKey(_key(s))),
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
        _found[_key(song)] = bestMatch(
          await _search.search(
            searchQuery(name.title, name.artist, swap: !name.sure),
          ),
          title: name.title,
          artist: name.artist,
          duration: song.duration,
        );
        return true;
      } catch (e) {
        debugPrint('Recherche : $e');
        if (attempt == 3) return false;
        await Future<void>.delayed(Duration(seconds: attempt));
      }
    }
  }

  void pauseSearch() {
    searching = false;
    notifyListeners();
  }

  void _saveFound() =>
      _prefs
          .setString(
            _foundKey,
            jsonEncode({
              for (final e in _found.entries) e.key: e.value?.toJson(),
            }),
          )
          .ignore();

  void _readFound() {
    final source = _prefs.getString(_foundKey);
    if (source == null) return;
    try {
      for (final e in (jsonDecode(source) as Map<String, dynamic>).entries) {
        _found[e.key] =
            e.value == null
                ? null
                : FoundSong.fromJson(e.value as Map<String, dynamic>);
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
        );
      },
      renameTo: (song) => byId[song.id]!.fileName,
      label: 'Nettoyage',
    );
    if (outcome.done > 0) {
      _manual.clear();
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
