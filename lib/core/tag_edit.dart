import 'dart:convert';
import 'dart:typed_data';

import 'id3.dart';
import 'library_index.dart';

/// Ce que l'utilisateur change : `null` = ne pas toucher, vide = effacer.
class TagEdit {
  const TagEdit({
    this.title,
    this.artist,
    this.album,
    this.genre,
    this.year,
    this.albumArtist,
  });

  final String? title;
  final String? artist;
  final String? album;
  final String? genre;
  final String? year;

  /// Artiste de l'album, pour garder ensemble un album à plusieurs artistes.
  final String? albumArtist;

  TagEdit withGenre(String? genre) => TagEdit(
    title: title,
    artist: artist,
    album: album,
    genre: genre,
    year: year,
    albumArtist: albumArtist,
  );

  bool get isEmpty =>
      [title, artist, album, genre, year, albumArtist].every((v) => v == null);
}

/// Début d'un MP3, lu avant modification.
class TagBytes {
  const TagBytes({required this.tag, this.tail});

  /// Étiquette ID3v2 complète, vide s'il n'y en a pas.
  final Uint8List tag;

  /// Les 128 derniers octets du fichier.
  final Uint8List? tail;
}

/// De quoi remettre un fichier comme avant.
class TagBackup {
  const TagBackup({
    required this.major,
    required this.hadTag,
    required this.ids,
    required this.frames,
  });

  factory TagBackup.fromJson(Map<String, dynamic> j) => TagBackup(
    major: j['major'] as int,
    hadTag: j['had'] as bool,
    ids: [for (final i in j['ids'] as List<dynamic>) i as String],
    frames: [
      for (final f in j['frames'] as List<dynamic>)
        Id3Frame(
          (f as List<dynamic>)[0] as String,
          base64Decode(f[1] as String),
        ),
    ],
  );

  final int major;
  final bool hadTag;

  /// Informations que la modification a pu changer.
  final List<String> ids;

  /// Leur contenu d'origine.
  final List<Id3Frame> frames;

  Map<String, dynamic> toJson() => {
    'major': major,
    'had': hadTag,
    'ids': ids,
    'frames': [
      for (final f in frames) [f.id, base64Encode(f.raw)],
    ],
  };
}

const _v22 = {
  'TIT2': 'TT2', 'TPE1': 'TP1', 'TALB': 'TAL', 'TCON': 'TCO', //
  'TYER': 'TYE', 'TPE2': 'TP2', 'TRCK': 'TRK', 'TPOS': 'TPA',
};

/// Calcule la nouvelle étiquette et de quoi annuler.
({Uint8List tag, TagBackup backup}) applyEdit(TagBytes file, TagEdit edit) {
  final hadTag = file.tag.isNotEmpty;
  final tag = hadTag ? Id3Tag.parse(file.tag) : Id3Tag.fromV1(file.tail);
  String id(String name) => tag.major == 2 ? _v22[name] ?? name : name;
  final before = [...tag.frames];
  final touched = <String>{};
  void set(String name, String text) {
    touched.add(id(name));
    tag.setText(id(name), text);
  }

  final oldArtist = tag.text(id('TPE1')) ?? '';
  final oldAlbum = tag.text(id('TALB')) ?? '';
  if (edit.title case final v?) set('TIT2', v);
  if (edit.artist case final v?) {
    set('TPE1', v);
    // « Artiste de l'album » recopié de l'ancien artiste : il suit.
    final albumArtist = tag.text(id('TPE2'));
    if (albumArtist != null && fold(albumArtist) == fold(oldArtist)) {
      set('TPE2', v);
    }
  }
  if (edit.album case final v?) {
    set('TALB', v);
    if (fold(v) != fold(oldAlbum)) {
      // Artiste d'album et numéro de piste décrivaient l'ancien album.
      set('TPE2', '');
      if (oldAlbum.isNotEmpty) {
        set('TRCK', '');
        set('TPOS', '');
      }
    }
  }
  if (edit.albumArtist case final v?) set('TPE2', v);
  if (edit.genre case final v?) set('TCON', v);
  if (edit.year case final v?) {
    set('TYER', tag.major == 4 ? '' : v);
    if (tag.major > 2) set('TDRC', tag.major == 4 ? v : '');
  }
  return (
    tag: tag.build(oldLength: file.tag.length),
    backup: TagBackup(
      major: tag.major,
      hadTag: hadTag,
      ids: touched.toList(),
      frames: [
        for (final f in before)
          if (touched.contains(f.id)) f,
      ],
    ),
  );
}

/// Étiquette remise comme avant la modification.
Uint8List applyBackup(TagBytes file, TagBackup backup) {
  if (!backup.hadTag || file.tag.isEmpty) return Uint8List(0);
  final tag = Id3Tag.parse(file.tag);
  if (tag.major != backup.major) {
    throw const Id3Exception('fichier modifié par une autre app');
  }
  tag
    ..remove(backup.ids)
    ..frames.addAll(backup.frames);
  return tag.build(oldLength: file.tag.length);
}
