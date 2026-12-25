import 'dart:typed_data';

import 'package:jtmp3/core/id3.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/core/tag_edit.dart';
import 'package:jtmp3/data/music_source.dart';
import 'package:jtmp3/data/tag_files.dart';

/// Téléphone simulé : des MP3 avec de vraies étiquettes, que la médiathèque
/// ne relit qu'après [rescan], comme Android.
class FakePhone implements TagFiles, MusicSource {
  FakePhone(List<Song> songs) {
    for (final s in songs) {
      final tag =
          Id3Tag(3, [])
            ..setText('TIT2', s.title)
            ..setText('TPE1', s.artist)
            ..setText('TALB', s.album)
            ..setText('TCON', s.genre);
      tags[s.id] = tag.build(oldLength: 0);
    }
    seen = songs;
  }

  final tags = <String, Uint8List>{};
  late List<Song> seen;
  bool accepts = true;
  bool allowed = true;
  bool grants = true;

  /// Fichiers dont l'écriture échoue.
  final broken = <String>{};
  List<String> cut = [];
  int asked = 0;
  String? image;

  @override
  Future<bool> hasPermission() async => allowed;
  @override
  Future<bool> requestPermission() async => allowed = grants;
  @override
  Future<void> openSettings() async {}
  @override
  Future<List<Song>> songs() async => [...seen];
  @override
  Future<List<Song>> trashed() async => [...bin];

  List<Song> bin = [];
  bool skipConfirmation = false;

  @override
  Future<bool> requestTrash(List<String> ids, {required bool trash}) async {
    if (!accepts) return false;
    final from = trash ? seen : bin;
    final moved = [...from.where((s) => ids.contains(s.id))];
    final left = [...from.where((s) => !ids.contains(s.id))];
    if (trash) {
      seen = left;
      bin = [...bin, ...moved];
    } else {
      bin = left;
      seen = [...seen, ...moved];
    }
    return true;
  }

  @override
  Future<bool> requestDelete(List<String> ids) async {
    if (accepts) bin = [...bin.where((s) => !ids.contains(s.id))];
    return accepts;
  }

  @override
  Future<bool> requestWrite(List<String> ids) async {
    asked++;
    return accepts;
  }

  @override
  Future<TagBytes> read(String id) async => TagBytes(tag: tags[id]!);

  @override
  Future<void> write(String id, Uint8List tag, int oldLength) async {
    if (broken.contains(id)) throw Exception('carte pleine');
    tags[id] = tag;
  }

  @override
  Future<String> rename(String id, String name) async {
    if (stuck.contains(id)) throw Exception('nom refusé');
    var given = name;
    while (seen.any((s) => s.id != id && s.fileName == given)) {
      given = given.replaceFirst('.mp3', ' (1).mp3');
    }
    names[id] = given;
    return given;
  }

  /// Noms donnés, vus après [rescan] ; fichiers impossibles à renommer.
  final names = <String, String>{};
  final stuck = <String>{};

  @override
  Future<void> rescan(List<String> ids) async {
    seen = [
      for (final s in seen)
        if (!ids.contains(s.id)) s else _read(s),
    ];
  }

  Song _read(Song s) {
    final tag = Id3Tag.parse(tags[s.id]!);
    final album = tag.text('TALB') ?? '';
    return Song(
      id: s.id,
      title: tag.text('TIT2') ?? s.fileName,
      artist: tag.text('TPE1') ?? '',
      album: album,
      albumId: album.isEmpty ? '' : '$album/${tag.text('TPE2')}',
      genre: tag.text('TCON') ?? '',
      albumArtist: tag.text('TPE2') ?? '',
      year: int.tryParse(tag.text('TYER') ?? '') ?? 0,
      uri: s.uri,
      addedAt: s.addedAt,
      duration: s.duration,
      modified: s.modified + 1,
      fileName: names[s.id] ?? s.fileName,
    );
  }

  @override
  Future<List<String>> interrupted() async => cut;
  @override
  Future<void> restore(String id) async => cut = [...cut]..remove(id);
  @override
  Future<bool> canSkipConfirmation() async => skipConfirmation;
  @override
  Future<void> askSkipConfirmation() async {}
  @override
  Future<String?> pickCover() async => image;
}
