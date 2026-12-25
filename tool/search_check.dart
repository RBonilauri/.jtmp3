// Vérifie en vrai la recherche de titres : dart run tool/search_check.dart
import 'package:jtmp3/core/music_match.dart';
import 'package:jtmp3/data/music_search.dart';

Future<void> main() async {
  final search = MusicBrainz();
  for (final (title, artist, seconds) in [
    ('Nightcal', 'Kavinsky', 255),
    ('Alrigth', 'Kendrik Lamar', 219),
    ('Kashmir (Remaster)', 'Led Zepplin', 511),
  ]) {
    final json = await _patient(search, wideQuery(title, artist));
    final found = bestMatch(
      json,
      title: title,
      artist: artist,
      duration: Duration(seconds: seconds),
      wide: true,
    );
    // ignore: avoid_print
    print('large : $artist / $title -> ${found?.toJson()}');
  }
  for (final (title, artist, seconds, swap) in [
    ('Nightcall (feat. Lovefoxxx)', 'Kavinsky', 255, false),
    ('Kashmir', 'Led Zeppelin', 511, false),
    ('Led Zeppelin', 'Kashmir', 511, true),
    ('Wolves', 'Kanye West', 301, false),
    ('We Major (feat. Nas & Really Doe)', 'Kanye West', 448, false),
    ('Alright', 'Kendrick Lamar', 219, false),
    ('Viens', 'Youssoupha', 0, false),
  ]) {
    final json = await _patient(search, searchQuery(title, artist, swap: swap));
    final found = bestMatch(
      json,
      title: title,
      artist: artist,
      duration: Duration(seconds: seconds),
    );
    // ignore: avoid_print
    print('$artist / $title -> ${found?.toJson()}');
  }
}

/// Le serveur est souvent occupé pour les machines de GitHub.
Future<Map<String, dynamic>> _patient(MusicBrainz search, String query) async {
  for (var attempt = 1; ; attempt++) {
    try {
      return await search.search(query);
    } catch (_) {
      if (attempt == 8) rethrow;
      await Future<void>.delayed(const Duration(seconds: 5));
    }
  }
}
