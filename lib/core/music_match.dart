import 'dart:math';

import 'genres.dart';
import 'song_group.dart';
import 'title_cleaner.dart';

/// Informations trouvées sur internet pour un morceau.
class FoundSong {
  const FoundSong({
    required this.title,
    required this.artist,
    required this.sure,
    this.album = '',
    this.year = '',
    this.coverId = '',
    this.genre = '',
  });

  factory FoundSong.fromJson(Map<String, dynamic> j) => FoundSong(
    title: j['t'] as String,
    artist: j['a'] as String,
    sure: j['s'] as bool,
    album: j['al'] as String,
    year: j['y'] as String,
    coverId: j['c'] as String,
    genre: j['g'] as String? ?? '',
  );

  final String title;
  final String artist;
  final String album;
  final String year;
  final String genre;

  /// Album dans la base de pochettes, vide si inconnu.
  final String coverId;

  /// Titre, artiste et durée correspondent.
  final bool sure;

  /// Reprend l'album de [other] si c'est la même chanson.
  FoundSong completedBy(FoundSong other) =>
      other.album.isEmpty ||
              nameKey(withoutGuests(other.title)) !=
                  nameKey(withoutGuests(title)) ||
              nameKey(mainArtist(other.artist)) != nameKey(mainArtist(artist))
          ? this
          : FoundSong(
            title: title,
            artist: artist,
            sure: sure,
            album: other.album,
            year: other.year,
            coverId: other.coverId,
            genre: genre.isEmpty ? other.genre : genre,
          );

  Map<String, dynamic> toJson() => {
    't': title,
    'a': artist,
    's': sure,
    'al': album,
    'y': year,
    'c': coverId,
    'g': genre,
  };
}

String _quoted(String text) =>
    '"${text.replaceAllMapped(RegExp(r'["\\]'), (m) => '\\${m[0]}')}"';

/// Recherche MusicBrainz ; [swap] essaie aussi « Titre - Artiste ».
String searchQuery(String title, String artist, {bool swap = false}) {
  final song = _quoted(withoutGuests(title));
  if (artist.isEmpty) return 'recording:$song';
  final by = _quoted(artist);
  final direct = 'recording:$song AND artist:$by';
  return swap ? '($direct) OR (recording:$by AND artist:$song)' : direct;
}

/// Titre réduit à l'essentiel : sans invités ni précisions, sauf la version.
String _core(String title) =>
    withoutGuests(title)
        .replaceAllMapped(
          RegExp(r'[(\[]([^()\[\]]*)[)\]]'),
          (m) => _versionsKept(m[1]!).isEmpty ? ' ' : m[0]!,
        )
        .trim();

/// Un remaster reste la même chanson.
Set<String> _versionsKept(String title) =>
    versionsOf(title)..removeAll(const {'remaster', 'remastered', 'version'});

/// Recherche large : mots dans le désordre, à une faute près.
String wideQuery(String title, String artist) {
  String words(String text) => text
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .map((w) => w.length > 4 ? '$w~1' : '"$w"')
      .join(' ');
  final core = words(_core(title));
  final song = 'recording:(${core.isEmpty ? words(title) : core})';
  final by = words(mainArtist(artist));
  return by.isEmpty ? song : '$song AND artist:($by)';
}

/// Ressemblance de deux noms, de 0 à 1.
double likeness(String a, String b) {
  final x = nameKey(a);
  final y = nameKey(b);
  if (x.isEmpty || y.isEmpty) return 0;
  if (x == y) return 1;
  final short = x.length < y.length ? x : y;
  final long = x.length < y.length ? y : x;
  if (short.length >= 4 &&
      short.length * 2 >= long.length &&
      long.startsWith(short)) {
    return 0.85;
  }
  var row = List.generate(y.length + 1, (i) => i);
  for (var i = 1; i <= x.length; i++) {
    final next = [i];
    for (var j = 1; j <= y.length; j++) {
      next.add(
        min(
          min(next[j - 1], row[j]) + 1,
          row[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1),
        ),
      );
    }
    row = next;
  }
  return 1 - row.last / long.length;
}

/// Meilleur résultat de la réponse [json], `null` si rien ne correspond.
/// [wide] accepte une écriture proche, toujours à vérifier.
FoundSong? bestMatch(
  Map<String, dynamic> json, {
  required String title,
  required String artist,
  required Duration duration,
  bool wide = false,
}) {
  final wantedTitle = nameKey(withoutGuests(title));
  final wantedArtist = nameKey(artist);
  final versions = _versionsKept(title);
  FoundSong? best;
  var bestScore = double.negativeInfinity;
  for (final r
      in (json['recordings'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>()) {
    final name = r['title'] as String? ?? '';
    final credits =
        (r['artist-credit'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
    if (name.isEmpty || credits.isEmpty) continue;
    final by =
        [
          for (final c in credits) '${c['name'] ?? ''}${c['joinphrase'] ?? ''}',
        ].join();
    final artists = {
      nameKey(by),
      for (final c in credits) nameKey('${c['name'] ?? ''}'),
    };
    final key = nameKey(withoutGuests(name));
    final direct =
        key == wantedTitle &&
        (wantedArtist.isEmpty || artists.contains(wantedArtist));
    final swapped = key == wantedArtist && artists.contains(wantedTitle);
    var close = 1.0;
    if (!direct && !swapped) {
      if (!wide) continue;
      close = likeness(_core(name), _core(title));
      final byLike =
          wantedArtist.isEmpty
              ? 1.0
              : [
                by,
                for (final c in credits) '${c['name'] ?? ''}',
              ].map((n) => likeness(n, mainArtist(artist))).reduce(max);
      if (close < 0.8 || byLike < 0.8) continue;
      close = min(close, byLike);
    }
    // Un concert n'est pas la version studio.
    final kind = '${r['disambiguation'] ?? ''}';
    if (!swapped && !_same(_versionsKept('$name $kind'), versions)) continue;

    final length = (r['length'] as num?)?.toInt() ?? 0;
    final gap =
        length == 0 || duration == Duration.zero
            ? null
            : (length - duration.inMilliseconds).abs() / 1000;
    // Sans artiste, seul le même titre à la même durée est crédible.
    if (wantedArtist.isEmpty && (gap == null || gap > (wide ? 5 : 3))) continue;
    final release = _bestRelease(r['releases']);
    final score =
        (gap == null ? 0.0 : 30 - gap.clamp(0, 30)) +
        (release == null ? 0 : 20) -
        (1 - close) * 100;
    if (score <= bestScore) continue;
    bestScore = score;
    best = FoundSong(
      title: _withGuests(name, title, credits),
      artist: _artistFor(credits, wantedArtist, title),
      sure: !wide && wantedArtist.isNotEmpty && (gap == null || gap <= 30),
      album: release?.title ?? '',
      year: release?.year ?? '',
      coverId: release?.group ?? '',
      genre: genreFromTags([
        for (final t
            in (r['tags'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>())
          ('${t['name'] ?? ''}', (t['count'] as num?)?.toInt() ?? 0),
      ]),
    );
  }
  return best;
}

bool _same(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

/// « Nas feat. Lauryn Hill » : seul Nas est l'artiste.
String _mainCredit(List<Map<String, dynamic>> credits) {
  final out = StringBuffer();
  for (final c in credits) {
    out.write(c['name'] ?? '');
    final join = '${c['joinphrase'] ?? ''}';
    if (RegExp(
      r'\b(?:feat|ft|featuring)\b',
      caseSensitive: false,
    ).hasMatch(join)) {
      break;
    }
    out.write(join);
  }
  return '$out'.trim();
}

/// Un invité déjà cité dans le titre n'est pas répété dans l'artiste.
String _artistFor(
  List<Map<String, dynamic>> credits,
  String wanted,
  String title,
) {
  final alone =
      credits
          .map((c) => '${c['name'] ?? ''}')
          .where((name) => nameKey(name) == wanted)
          .firstOrNull;
  return alone != null && withoutGuests(title) != title
      ? alone
      : _mainCredit(credits);
}

/// Garde les invités du titre d'origine, ou prend ceux du résultat.
String _withGuests(
  String found,
  String original,
  List<Map<String, dynamic>> credits,
) {
  final known = RegExp(r'\(feat\. [^()]+\)').firstMatch(original)?[0];
  final base = withoutGuests(found);
  if (known != null) return '$base $known';
  final all =
      [
        for (final c in credits) '${c['name'] ?? ''}${c['joinphrase'] ?? ''}',
      ].join();
  final main = _mainCredit(credits);
  if (all.trim() == main) return base;
  final guests =
      all
          .substring(main.length)
          .replaceFirst(
            RegExp(
              r'^\s*[(]?(?:feat|ft|featuring)\b\.?\s*',
              caseSensitive: false,
            ),
            '',
          )
          .replaceAll(RegExp(r'[()]'), '')
          .trim();
  return guests.isEmpty ? base : '$base (feat. $guests)';
}

({String title, String year, String group})? _bestRelease(Object? list) {
  ({String title, String year, String group})? best;
  var bestRank = 99;
  for (final r
      in (list as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
    if ((r['status'] as String? ?? 'Official') != 'Official') continue;
    final group = r['release-group'] as Map<String, dynamic>? ?? const {};
    final extra = group['secondary-types'] as List<dynamic>? ?? const [];
    final rank = switch (group['primary-type']) {
      _ when extra.isNotEmpty => 4,
      'Album' => 0,
      'EP' => 1,
      'Single' => 2,
      _ => 3,
    };
    // Une compilation n'est pas l'album du morceau.
    if (rank == 4) continue;
    final date = r['date'] as String? ?? '';
    final year = date.length >= 4 ? date.substring(0, 4) : '';
    final older =
        year.isNotEmpty &&
        (best == null || best.year.isEmpty || year.compareTo(best.year) < 0);
    if (rank < bestRank || (rank == bestRank && older)) {
      bestRank = rank;
      best = (
        title: r['title'] as String? ?? '',
        year: year,
        group: group['id'] as String? ?? '',
      );
    }
  }
  return best;
}
