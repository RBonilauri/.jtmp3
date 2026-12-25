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
  });

  factory FoundSong.fromJson(Map<String, dynamic> j) => FoundSong(
    title: j['t'] as String,
    artist: j['a'] as String,
    sure: j['s'] as bool,
    album: j['al'] as String,
    year: j['y'] as String,
    coverId: j['c'] as String,
  );

  final String title;
  final String artist;
  final String album;
  final String year;

  /// Album dans la base de pochettes, vide si inconnu.
  final String coverId;

  /// Titre, artiste et durée correspondent.
  final bool sure;

  Map<String, dynamic> toJson() => {
    't': title,
    'a': artist,
    's': sure,
    'al': album,
    'y': year,
    'c': coverId,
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

/// Meilleur résultat de la réponse [json], `null` si rien ne correspond.
FoundSong? bestMatch(
  Map<String, dynamic> json, {
  required String title,
  required String artist,
  required Duration duration,
}) {
  final wantedTitle = nameKey(withoutGuests(title));
  final wantedArtist = nameKey(artist);
  final versions = versionsOf(title);
  FoundSong? best;
  var bestScore = -1.0;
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
    if (!direct && !swapped) continue;
    // Un concert n'est pas la version studio.
    final kind = '${r['disambiguation'] ?? ''}';
    if (!swapped && !_same(versionsOf('$name $kind'), versions)) continue;

    final length = (r['length'] as num?)?.toInt() ?? 0;
    final gap =
        length == 0 || duration == Duration.zero
            ? null
            : (length - duration.inMilliseconds).abs() / 1000;
    // Sans artiste, seul le même titre à la même durée est crédible.
    if (wantedArtist.isEmpty && (gap == null || gap > 3)) continue;
    final close = gap != null && gap <= 15;
    final release = close ? _bestRelease(r['releases']) : null;
    final score =
        (gap == null ? 0 : 30 - gap.clamp(0, 30)) + (release == null ? 0 : 20);
    if (score <= bestScore) continue;
    bestScore = score.toDouble();
    best = FoundSong(
      title: _withGuests(name, title, credits),
      artist: _artistFor(credits, wantedArtist, title),
      sure: wantedArtist.isNotEmpty && (gap == null || gap <= 30),
      album: release?.title ?? '',
      year: release?.year ?? '',
      coverId: release?.group ?? '',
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
