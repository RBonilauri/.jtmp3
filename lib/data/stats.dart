import 'package:flutter/foundation.dart';

import '../core/artists.dart';
import '../core/genres.dart';
import '../core/library_index.dart';
import '../core/playlist.dart';
import '../core/song.dart';
import '../core/song_group.dart';
import '../core/stats.dart';
import 'library_controller.dart';
import 'listening_log.dart';

enum RankKind {
  artist('Artistes'),
  song('Morceaux'),
  album('Albums'),
  genre('Styles');

  const RankKind(this.label);
  final String label;

  GroupKind? get group => switch (this) {
    artist => GroupKind.artist,
    album => GroupKind.album,
    genre => GroupKind.genre,
    song => null,
  };
}

/// Écoutes du journal, rattachées aux morceaux du téléphone : un titre
/// corrigé depuis est compté sous son nouveau nom.
class Stats extends ChangeNotifier {
  Stats(this._log, this._library, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ListeningLog _log;
  final LibraryController _library;
  final DateTime Function() _clock;

  DateTime get now => _clock();

  /// Le journal a été lu.
  bool ready = false;

  /// Écoutes comptées, de la plus ancienne à la plus récente.
  List<Play> plays = const [];

  /// Morceaux coupés avant de compter.
  List<Play> skipped = const [];

  Map<String, SongGroup> _albums = const {};
  Set<String> _present = const {};
  List<Song>? _from;
  bool _started = false;

  /// À appeler à l'ouverture d'un écran de stats : rien n'est lu avant.
  Future<void> load() async {
    if (_started) return;
    _started = true;
    _log.addListener(_refresh);
    _library.addListener(_onLibrary);
    await _refresh();
  }

  /// Une recherche ou un tri de page ne change pas les morceaux.
  void _onLibrary() {
    if (!identical(_library.sorted, _from)) _refresh();
  }

  Future<void> _refresh() async {
    final listens = await _log.read();
    final all = _from = _library.sorted;
    final lookup = SongLookup(all);
    _present = {for (final s in all) s.id};
    _albums = {
      for (final g in _library.allOf(GroupKind.album))
        for (final s in g.songs) s.id: g,
    };
    final found = <Listen, Song>{};
    for (final l in listens) {
      found[l] =
          lookup.findRenamed(
            SongRef(l.id, l.title, l.artist, l.duration.inMilliseconds),
          ) ??
          Song(
            id: l.id,
            title: l.title,
            artist: l.artist,
            album: l.album,
            genre: l.genre,
            uri: '',
            addedAt: l.start,
            duration: l.duration,
          );
    }
    final every = [
      for (final MapEntry(key: l, value: song) in found.entries)
        Play(song, l.start, l.listened),
    ]..sort((a, b) => a.start.compareTo(b.start));
    plays = [...every.where((p) => p.counted)];
    skipped = [...every.where((p) => !p.counted)];
    ready = true;
    notifyListeners();
  }

  List<Play> during(Period period) =>
      period.kind == PeriodKind.all
          ? plays
          : [...plays.where((p) => period.contains(p.start))];

  /// Le morceau est encore sur le téléphone.
  bool has(Song song) => _present.contains(song.id);

  Shelf? shelfOf(RankKind kind, Song song) {
    switch (kind) {
      case RankKind.song:
        return (id: song.id, title: song.title, subtitle: song.by);
      case RankKind.artist:
        return shelvesOf(kind, song).firstOrNull;
      case RankKind.genre:
        return shelvesOf(kind, song).firstOrNull;
      case RankKind.album:
        if (song.album.isEmpty) return null;
        final g = _albums[song.id];
        return (
          id: g?.id ?? fold(song.album),
          title: g?.title ?? song.album,
          subtitle: g?.subtitle ?? song.by,
        );
    }
  }

  static Shelf _shelf(String name) => (
    id: fold(name),
    title: name,
    subtitle: '',
  );

  /// Places d'un morceau : une par artiste d'un duo, une par grand style.
  Iterable<Shelf> shelvesOf(RankKind kind, Song song) => switch (kind) {
    RankKind.artist => artistsIn(song.artist).map(_shelf),
    RankKind.genre =>
      {
        for (final s in stylesIn(song.genre).map(_library.styles.rootOf))
          fold(s): _shelf(s),
      }.values,
    _ => [if (shelfOf(kind, song) case final shelf?) shelf],
  };

  /// Détail d'un grand style.
  List<Ranked> subStylesOf(Ranked style, Period period, {bool byTime = true}) =>
      rankAll(
        during(period),
        (song) => stylesIn(song.genre)
            .where(
              (s) =>
                  fold(s) != style.id &&
                  fold(_library.styles.rootOf(s)) == style.id,
            )
            .map(_shelf),
        byTime: byTime,
      );

  List<Ranked> top(RankKind kind, Period period, {bool byTime = true}) =>
      rankAll(
        during(period),
        (s) => shelvesOf(kind, s),
        byTime: byTime,
        before:
            period.kind == PeriodKind.all ? const [] : during(period.previous),
      );

  SongGroup? groupOf(RankKind kind, Ranked r) =>
      kind.group == null
          ? null
          : _library.allOf(kind.group!).where((g) => g.id == r.id).firstOrNull;

  /// Mois à résumer : le dernier terminé, sinon celui en cours.
  Period get recap {
    final current = Period.of(PeriodKind.month, now);
    return during(current.previous).isEmpty ? current : current.previous;
  }

  @override
  void dispose() {
    _log.removeListener(_refresh);
    _library.removeListener(_onLibrary);
    super.dispose();
  }
}
