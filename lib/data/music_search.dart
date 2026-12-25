import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Base de données musicale sur internet.
abstract interface class MusicSearch {
  /// Réponse à [query] au format MusicBrainz.
  Future<Map<String, dynamic>> search(String query);

  /// Télécharge la pochette [id] dans [file]. Faux si elle n'existe pas.
  Future<bool> cover(String id, File file);
}

/// MusicBrainz et Cover Art Archive : libres, sans compte. Une demande par
/// seconde au plus, avec le nom de l'app.
class MusicBrainz implements MusicSearch {
  MusicBrainz({http.Client? client}) : _client = client ?? http.Client();

  static const _headers = {
    'User-Agent': 'jtmp3/1.6 ( https://github.com/RBonilauri/.jtmp3 )',
    'Accept': 'application/json',
  };
  static const _pause = Duration(milliseconds: 1100);

  final http.Client _client;
  DateTime _next = DateTime(2000);

  @override
  Future<Map<String, dynamic>> search(String query) async {
    for (var attempt = 0; ; attempt++) {
      final wait = _next.difference(DateTime.now());
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      _next = DateTime.now().add(_pause);
      final response = await _client
          .get(
            Uri.https('musicbrainz.org', '/ws/2/recording', {
              'query': query,
              'fmt': 'json',
              'limit': '15',
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        return jsonDecode(utf8.decode(response.bodyBytes))
            as Map<String, dynamic>;
      }
      // Serveur chargé : ralentir avant d'insister.
      if (response.statusCode != 503 || attempt == 3) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      _next = DateTime.now().add(Duration(seconds: 5 * (attempt + 1)));
    }
  }

  @override
  Future<bool> cover(String id, File file) async {
    final response = await _client
        .get(
          Uri.https('coverartarchive.org', '/release-group/$id/front-500'),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 404) return false;
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    await file.parent.create(recursive: true);
    await file.writeAsBytes(response.bodyBytes);
    return true;
  }
}
