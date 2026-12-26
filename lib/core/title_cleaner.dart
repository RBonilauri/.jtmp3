import 'dart:convert';

import 'library_index.dart';
import 'song.dart';
import 'song_group.dart';

/// Titre et artiste proposés pour un morceau.
class CleanName {
  const CleanName(
    this.title,
    this.artist, {
    required this.sure,
    this.why = '',
    this.locked = false,
  });

  final String title;
  final String artist;

  /// Faux s'il vaut mieux que l'utilisateur vérifie, et pourquoi.
  final bool sure;
  final String why;

  /// Le titre a un tiret, mais l'artiste du fichier n'est d'aucun côté :
  /// on garde les deux tels quels, ainsi que le nom du fichier.
  final bool locked;
}

/// Mots qui décrivent la vidéo ou le site, jamais la chanson.
const _junk = {
  'official', 'officiel', 'officielle', 'music', 'video', 'videoclip', //
  'clip', 'audio', 'lyric', 'lyrics', 'paroles', 'visualizer', 'visualiser',
  'hd', 'hq', '4k', '1080p', '720p', 'mv', 'm/v', 'explicit', 'free',
  'download', 'dl', 'out', 'now', 'full', 'song', 'high', 'quality', 'vostfr',
  'kbps', '128', '192', '256', '320', '128kbps', '192kbps', '320kbps', 'mp3',
  'with', 'avec', 'the', 'le', 'en', 'and', 'new', 'premiere', 'exclusive',
  'ncs', 'release', 'copyright', 'no', 'traduction', 'vevo', 'color', 'coded',
};

/// Mots trop courants pour justifier seuls un nettoyage.
const _weak = {
  'music', 'free', 'out', 'now', 'full', 'song', 'high', 'quality', 'with', //
  'avec', 'the', 'le', 'en', 'and', 'new', 'no', 'exclusive', 'color', 'dl',
};

/// Mots qui distinguent une version : ils restent toujours dans le titre.
const _versions = {
  'live', 'remix', 'acoustic', 'acoustique', 'instrumental', 'instru', //
  'edit', 'demo', 'cover', 'mix', 'reprise', 'slowed', 'sped', 'version',
  'karaoke', 'unplugged', 'extended', 'bootleg', 'mashup', 'remastered',
  'remaster',
};

final _spaces = RegExp(r'\s+');
final _brackets = RegExp(r'[(\[{【]([^()\[\]{}【】]*)[)\]}】]');
final _site = RegExp(
  r'(?:^|[\s\[(])(?:www\.)?[\w-]+\.(?:com|net|org|io|cc|co|fr|to)\b[\])]?'
  r'(?:\s*[-_]+\s*)?',
  caseSensitive: false,
);
final _feat = RegExp(
  // Entre parenthèses, jusqu'à la fermeture ; sinon jusqu'à un tiret, une
  // parenthèse ou la fin : « Nora feat. Ali - Granit » garde « Granit ».
  r'[(\[]\s*(?:feat|ft|featuring)\b\.?\s+([^()\[\]]+?)\s*[)\]]'
  r'|\b(?:feat|ft|featuring)\b\.?\s+([^()\[\]]+?)\s*'
  r'(?:[)\]]|$|(?=[(\[])|(?=\s[-–—|]\s))',
  caseSensitive: false,
);
final _producer = RegExp(
  r'\s*[-–|,]?\s*[(\[]?\bprod(?:uced|uit)?\.?\s*(?:by|par)?[\s.:]+[^()\[\]]*[)\]]?\s*$',
  caseSensitive: false,
);
final _tags = RegExp(r'(?:\s+#[^\s#]+)+\s*$');
final _separator = RegExp(r'\s+[-–—|~]\s+|\s+[-–—]|[–—]\s+|(?<=\S)-\s+');

List<String> _words(String text) => [
  ...fold(text).split(RegExp(r'[^\w/À-ɏ]+')).where((w) => w.isNotEmpty),
];

bool _isJunk(String text) {
  final words = _words(text);
  return words.isNotEmpty &&
      words.every(
        (w) => _junk.contains(w) || RegExp(r'^(19|20)\d\d$').hasMatch(w),
      ) &&
      words.any((w) => _junk.contains(w) && !_weak.contains(w));
}

/// Version annoncée par un titre : « live », « remix »...
Set<String> versionsOf(String title) =>
    _words(title).where(_versions.contains).toSet();

/// Lettres et chiffres seulement, pour comparer deux écritures d'un nom.
String nameKey(String text) => fold(text)
    .replaceAll('&', 'and')
    .replaceAll(r'$', 's')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// Texte après « feat. », `null` sans invité.
String? guestPart(String text) => _guest(_feat.firstMatch(text));

String? _guest(Match? m) => (m?[1] ?? m?[2])?.trim();

/// Coupe « Amy Macdonald - This Is the Life » au premier tiret, `null` s'il
/// n'y a rien à couper.
({String artist, String title})? cutArtist(String text) {
  final cut = _separator.firstMatch(text);
  if (cut == null) return null;
  final artist = text.substring(0, cut.start).trim();
  final title = text.substring(cut.end).trim();
  return artist.isEmpty || title.isEmpty
      ? null
      : (artist: artist, title: title);
}

/// Titre sans ses invités.
String withoutGuests(String title) =>
    title.replaceAll(_feat, ' ').replaceAll(_spaces, ' ').trim();

/// Caractères asiatiques au hasard ou accents éclatés (« Ã© »).
bool _garbled(String text, String fileName) {
  final asian = RegExp(r'[\u3000-\u9fff\uac00-\ud7af\uf900-\ufaff\ufffd]');
  return asian.hasMatch(text) && !asian.hasMatch(fileName);
}

String _repairAccents(String text) {
  if (!RegExp('[ÃÂâ][\u0080-\u00bf€™œ“”]').hasMatch(text)) return text;
  try {
    return utf8.decode(latin1.encode(text));
  } catch (_) {
    return text;
  }
}

String _baseName(String fileName) => fileName
    .replaceAll(RegExp(r'(?:\.mp3)+$', caseSensitive: false), '')
    .replaceAll(RegExp(r'\s*\(\d{1,2}\)$'), '');

/// Enlève d'un texte tout ce qui n'est ni le titre ni l'artiste.
String _strip(String source) {
  var text = _repairAccents(source)
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp("&#0?39;|&apos;"), "'")
      .replaceAll(RegExp(r'\.mp3$', caseSensitive: false), '');
  if (!text.contains(' ')) text = text.replaceAll('_', ' ');
  text = text.replaceAll(_site, ' ');
  text = text.replaceAllMapped(
    _brackets,
    (m) =>
        _isJunk(m[1]!) || m[1]!.trim().isEmpty || _producer.hasMatch(m[1]!)
            ? ' '
            : m[0]!,
  );
  for (var before = ''; before != text;) {
    before = text;
    text = text.replaceAll(_tags, '').replaceAll(_producer, '').trim();
    // « ... | Official Video » ou « ... - Clip officiel », puis en fin de titre.
    final cut = RegExp(r'^(.+?)\s*[-–—|~]\s*([^-–—|~]+)$').firstMatch(text);
    if (cut != null && _isJunk(cut[2]!)) text = cut[1]!;
    final words = text.split(_spaces);
    for (var n = words.length - 1; n >= 2; n--) {
      final end = words.sublist(words.length - n).join(' ');
      if (words.length - n >= 1 && _isJunk(end)) {
        text = words.sublist(0, words.length - n).join(' ');
        break;
      }
    }
  }
  return text
      .replaceAll(_spaces, ' ')
      .replaceAll(RegExp(r'^[\s@\-–—|_.]+(?=\S)|[\s\-–—|_,]+$'), '')
      .trim();
}

/// Nom d'une chaîne vidéo ramené à l'artiste.
String _channel(String artist) =>
    _repairAccents(artist)
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*(?:VEVO|Official|Officiel)$'), '')
        .replaceAll(RegExp(r'^@'), '')
        .trim();

/// Met les invités au même format : « Titre (feat. Untel) ».
({String title, String artist}) _guests(String title, String artist) {
  String? guests;
  String take(String text) =>
      text
          .replaceAllMapped(_feat, (m) {
            guests ??= _guest(m);
            return ' ';
          })
          .replaceAll(_spaces, ' ')
          .trim();
  final cleanTitle = take(title);
  final cleanArtist = take(artist);
  return (
    title: guests == null ? cleanTitle : '$cleanTitle (feat. $guests)',
    artist: cleanArtist,
  );
}

/// Artistes dont on est sûr : écrits dans les fichiers, ou placés devant
/// plusieurs titres.
Set<String> knownArtists(Iterable<Song> songs) {
  final known = <String>{};
  final before = <String, int>{};
  for (final s in songs) {
    if (s.artist.isNotEmpty) {
      known
        ..add(nameKey(_channel(s.artist)))
        ..add(nameKey(mainArtist(_channel(s.artist))));
    }
    final parts = _strip(s.title).split(_separator);
    if (parts.length > 1) {
      final key = nameKey(mainArtist(parts.first));
      before[key] = (before[key] ?? 0) + 1;
    }
  }
  for (final e in before.entries) {
    if (e.value > 1) known.add(e.key);
  }
  return known..remove('');
}

/// Propose un titre et un artiste propres.
CleanName cleanName(Song song, Set<String> known) {
  final file = _baseName(song.fileName);
  final broken =
      song.title.isEmpty ||
      _garbled(song.title, song.fileName) ||
      _garbled(song.artist, song.fileName);
  final text = _strip(broken ? file : song.title);
  final tagged = broken ? '' : _channel(song.artist);
  CleanName result(
    String title,
    String artist,
    bool sure, [
    String why = '',
    bool locked = false,
  ]) {
    final g = _guests(title, artist);
    // Un titre devenu vide : ne rien toucher.
    return g.title.isEmpty
        ? CleanName(song.title, song.artist, sure: true)
        : CleanName(
          g.title,
          g.artist,
          sure: sure && !broken,
          why: broken ? 'Repris du nom du fichier' : why,
          locked: locked,
        );
  }

  bool isKnown(String name) =>
      known.contains(nameKey(name)) ||
      known.contains(nameKey(mainArtist(name)));

  final parts = [
    ...text.split(_separator).map((p) => p.trim()).where((p) => p.isNotEmpty),
  ];
  if (parts.length < 2) {
    // « Kashmir-Led Zeppelin » : seulement si un côté est un artiste connu.
    final cut = text.split('-').map((p) => p.trim()).toList();
    if (tagged.isEmpty && cut.length == 2 && cut.every((p) => p.length > 1)) {
      if (isKnown(cut[1]) && !isKnown(cut[0])) {
        return result(cut[0], cut[1], false, 'Artiste reconnu après le tiret');
      }
      if (isKnown(cut[0]) && !isKnown(cut[1])) {
        return result(cut[1], cut[0], false, 'Artiste reconnu avant le tiret');
      }
    }
    return result(text, tagged, true);
  }

  // Ce qui suit un deuxième tiret : « Live » passe entre parenthèses.
  String join(Iterable<String> pieces) {
    final list = pieces.toList();
    final last = list.last;
    return list.length > 1 && versionsOf(last).isNotEmpty
        ? '${list.sublist(0, list.length - 1).join(' - ')} ($last)'
        : list.join(' - ');
  }

  final first = parts.first;
  final last = parts.last;
  if (tagged.isNotEmpty) {
    // « Nas - Titre » par « Nas & Lauryn Hill » : c'est le même artiste. Mais
    // « Nas & Ali - Titre » par « Nas » reste entier, sinon Ali serait perdu.
    final keys = {
      nameKey(tagged),
      nameKey(mainArtist(tagged)),
      for (final a in tagged.split(';')) nameKey(a),
    }..remove('');
    bool same(String name) => keys.contains(nameKey(withoutGuests(name)));
    // « Nas feat. Ali - Titre » : l'invité passe dans le titre.
    String keepGuest(String title, String removed) {
      final guest = guestPart(removed);
      return guest == null || guestPart(title) != null
          ? title
          : '$title (feat. $guest)';
    }

    // Le titre écrit parfois mieux le nom : « KanyeWest » et « Kanye West ».
    if (same(first)) {
      return result(
        keepGuest(join(parts.skip(1)), first),
        nameKey(first) == nameKey(tagged) &&
                first.contains(' ') &&
                !tagged.contains(' ')
            ? first
            : tagged,
        true,
      );
    }
    if (same(last)) {
      return result(
        keepGuest(join(parts.take(parts.length - 1)), last),
        tagged,
        true,
      );
    }
    // « Titre - Live » n'a pas d'artiste dans le titre. Sinon, un autre nom
    // que l'artiste du fichier : ne rien enlever.
    final version = parts.length == 2 && versionsOf(last).isNotEmpty;
    return result(join(parts), tagged, true, '', !version);
  }
  // « Titre - Live » sans artiste.
  if (parts.length == 2 && _words(last).every(_versions.contains)) {
    return result(join(parts), '', true);
  }
  if (isKnown(first)) return result(join(parts.skip(1)), first, true);
  if (isKnown(last)) {
    return result(
      join(parts.take(parts.length - 1)),
      last,
      false,
      'Artiste reconnu après le tiret',
    );
  }
  return result(
    join(parts.skip(1)),
    first,
    false,
    'Artiste supposé avant le tiret',
  );
}

/// Nom de fichier « Artiste - Titre.mp3 », accepté par Android.
String fileNameFor(String title, String artist) {
  final by = artist.replaceAll(RegExp(r'\s*;\s*'), ' & ');
  final name = (artist.isEmpty ? title : '$by - $title')
      .replaceAll(RegExp(r'\s*[/\\|]\s*'), ' - ')
      .replaceAll(':', ' -')
      .replaceAll('"', "'")
      .replaceAll(RegExp(r'[*?<>\u0000-\u001f]'), '')
      .replaceAll(_spaces, ' ')
      .trim()
      .replaceAll(RegExp(r'^\.+|\.+$'), '');
  final short = name.length > 120 ? name.substring(0, 120).trim() : name;
  return '${short.isEmpty ? 'Sans titre' : short}.mp3';
}

/// Le fichier porte déjà ce nom, au numéro « (1) » d'Android près.
bool sameFileName(String current, String wanted) =>
    _baseName(current) == _baseName(wanted);
