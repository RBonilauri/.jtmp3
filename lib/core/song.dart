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
  });

  final String id;
  final String title;

  /// Vide si le fichier n'indique pas d'artiste.
  final String artist;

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

  factory Song.fromMap(Map<Object?, Object?> map) {
    final artist = (map['artist'] as String? ?? '').trim();
    final album = (map['album'] as String? ?? '').trim();
    // Sans album, Android donne le nom du dossier.
    final named = album != '<unknown>' && album.toLowerCase() != 'music';
    return Song(
      album: named ? album : '',
      albumId: named ? '${map['albumId'] ?? ''}' : '',
      track: (map['track'] as num?)?.toInt() ?? 0,
      modified: (map['modified'] as num?)?.toInt() ?? 0,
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
}
