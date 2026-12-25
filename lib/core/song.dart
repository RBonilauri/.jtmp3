/// Un MP3 du dossier Music.
class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.uri,
    required this.addedAt,
    required this.duration,
    this.album = '',
    this.albumId = '',
    this.track = 0,
    this.modified = 0,
    this.genre = '',
    this.year = 0,
    this.fileName = '',
    this.albumArtist = '',
  });

  final String id;
  final String title;

  /// Vide si le fichier n'indique pas d'artiste.
  final String artist;

  /// Artiste à afficher : « Kavinsky; Lovefoxxx » devient
  /// « Kavinsky & Lovefoxxx ».
  String get by => artist
      .split(';')
      .map((a) => a.trim())
      .where((a) => a.isNotEmpty)
      .join(' & ');

  /// Adresse `content://` donnée par Android.
  final String uri;
  final DateTime addedAt;
  final Duration duration;

  /// Vide si le fichier n'indique pas d'album.
  final String album;
  final String albumId;

  /// Rang dans l'album (disque × 1000 + piste), 0 si inconnu.
  final int track;

  /// Date de modification du fichier : une pochette changée est relue.
  final int modified;

  /// Style, vide si inconnu.
  final String genre;

  /// 0 si inconnue.
  final int year;
  final String fileName;

  /// « Artistes divers » pour un album à plusieurs artistes.
  final String albumArtist;

  factory Song.fromMap(Map<Object?, Object?> map) {
    final artist = (map['artist'] as String? ?? '').trim();
    final genre = (map['genre'] as String? ?? '').trim();
    final album = (map['album'] as String? ?? '').trim();
    // Sans album, Android donne le nom du dossier.
    final named = album != '<unknown>' && album.toLowerCase() != 'music';
    return Song(
      album: named ? album : '',
      albumId: named ? '${map['albumId'] ?? ''}' : '',
      track: (map['track'] as num?)?.toInt() ?? 0,
      modified: (map['modified'] as num?)?.toInt() ?? 0,
      genre: genre == '<unknown>' ? '' : genre,
      year: (map['year'] as num?)?.toInt() ?? 0,
      fileName: map['fileName'] as String? ?? '',
      albumArtist: (map['albumArtist'] as String? ?? '').trim(),
      id: '${map['id']}',
      title: (map['title'] as String? ?? '').trim(),
      artist: artist == '<unknown>' ? '' : artist,
      uri: map['uri']! as String,
      addedAt: DateTime.fromMillisecondsSinceEpoch(
        ((map['added'] as num?)?.toInt() ?? 0) * 1000,
      ),
      duration: Duration(milliseconds: (map['duration'] as num?)?.toInt() ?? 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'album': album,
    'albumId': albumId,
    'uri': uri,
    'added': addedAt.millisecondsSinceEpoch,
    'ms': duration.inMilliseconds,
    'modified': modified,
    'fileName': fileName,
  };

  factory Song.fromJson(Map<String, dynamic> j) => Song(
    id: j['id'] as String,
    title: j['title'] as String,
    artist: j['artist'] as String,
    album: j['album'] as String,
    albumId: j['albumId'] as String,
    uri: j['uri'] as String,
    addedAt: DateTime.fromMillisecondsSinceEpoch(j['added'] as int),
    duration: Duration(milliseconds: j['ms'] as int),
    modified: j['modified'] as int,
    fileName: j['fileName'] as String,
  );
}
