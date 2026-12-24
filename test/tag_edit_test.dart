import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/edit_form.dart';
import 'package:jtmp3/core/id3.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/core/song_group.dart';
import 'package:jtmp3/core/tag_edit.dart';

Uint8List tagOf(int major, Map<String, String> texts) {
  final tag = Id3Tag(major, []);
  texts.forEach(tag.setText);
  return tag.build(oldLength: 0);
}

Song song(String id, {String artist = '', String album = '', String al = ''}) =>
    Song(
      id: id,
      title: id,
      artist: artist,
      album: album,
      albumId: al,
      uri: '',
      addedAt: DateTime(2026),
      duration: Duration.zero,
    );

void main() {
  for (final major in [3, 4]) {
    test('2.$major : accents, reste conservé, annulation exacte', () {
      final before = tagOf(major, {
        'TIT2': 'Bitume lyrics',
        'TPE1': 'nora',
        'TPE2': 'Nora',
        'TXXX': 'autre',
      });
      final r = applyEdit(
        TagBytes(tag: before),
        const TagEdit(title: 'Été さくら', artist: 'Nora Velin', genre: 'Rap'),
      );
      // La place libre suffit : la taille ne change pas.
      expect(r.tag.length, before.length);
      final after = Id3Tag.parse(r.tag);
      expect(after.text('TIT2'), 'Été さくら');
      expect(after.text('TPE1'), 'Nora Velin');
      expect(after.text('TPE2'), 'Nora Velin');
      expect(after.text('TCON'), 'Rap');
      expect(after.text('TXXX'), 'autre');
      final backup = TagBackup.fromJson(
        jsonDecode(jsonEncode(r.backup.toJson())) as Map<String, dynamic>,
      );
      final undone = Id3Tag.parse(applyBackup(TagBytes(tag: r.tag), backup));
      expect(undone.text('TIT2'), 'Bitume lyrics');
      expect(undone.text('TPE1'), 'nora');
      expect(undone.text('TCON'), isNull);
    });
  }

  test('changer d’album oublie la piste et l’artiste de l’ancien', () {
    final before = tagOf(3, {'TALB': 'A', 'TPE2': 'X', 'TRCK': '4'});
    Id3Tag edit(TagEdit e) =>
        Id3Tag.parse(applyEdit(TagBytes(tag: before), e).tag);
    final moved = edit(const TagEdit(album: 'B'));
    expect((moved.text('TPE2'), moved.text('TRCK')), (null, null));
    final same = edit(const TagEdit(album: 'a'));
    expect((same.text('TPE2'), same.text('TRCK')), ('X', '4'));
    final various = edit(const TagEdit(album: 'B', albumArtist: 'Divers'));
    expect(various.text('TPE2'), 'Divers');
  });

  test('sans étiquette : créée, puis enlevée en annulant', () {
    final file = TagBytes(tag: Uint8List(0));
    final r = applyEdit(file, const TagEdit(artist: 'Nora'));
    expect(Id3Tag.parse(r.tag).text('TPE1'), 'Nora');
    expect(applyBackup(TagBytes(tag: r.tag), r.backup), isEmpty);
  });

  test('étiquette abîmée refusée', () {
    final bad = tagOf(3, {'TIT2': 'x'})..[14] = 0x7f;
    expect(
      () => applyEdit(TagBytes(tag: bad), const TagEdit(title: 'y')),
      throwsA(isA<Id3Exception>()),
    );
  });

  test('champ inchangé, vide ou effacé', () {
    expect(changed('Nora', ' Nora '), isNull);
    expect(changed('Nora', ''), '');
    expect(changed(null, ''), isNull);
    expect(changed(null, 'Ali'), 'Ali');
  });

  test('propositions : début d’abord, puis les plus fréquentes', () {
    final all = ['Ali', 'Zoé', 'Zoé', 'Moha Ali', '', 'Alix', 'Alix'];
    expect(suggestions(all, 'ali'), ['Alix', 'Ali', 'Moha Ali']);
    expect(suggestions(all, '', max: 2), ['Alix', 'Zoé']);
  });

  test('album à plusieurs artistes gardé ensemble', () {
    final songs = [song('1', artist: 'Ali'), song('2', artist: 'Zoé')];
    expect(albumArtistFor('Été', null, songs, const []), variousArtists);
    expect(albumArtistFor('Été', 'Ali', songs, const []), isNull);
    expect(albumArtistFor(null, 'Ali', songs, const []), isNull);
    final existing = albumsOf([
      song('3', artist: 'A', album: 'Été', al: '5'),
      song('4', artist: 'B', album: 'Été', al: '5'),
    ]);
    expect(
      albumArtistFor('été', null, [songs.first], existing),
      variousArtists,
    );
  });

  test('invités retirés du nom d’artiste principal', () {
    expect(mainArtist('Nora Velin feat. Ali'), 'Nora Velin');
    expect(mainArtist('Nora Velin, Ali'), 'Nora Velin');
    expect(mainArtist('Daft'), 'Daft');
  });
}
