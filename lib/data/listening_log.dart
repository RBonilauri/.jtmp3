import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/song.dart';
import 'natif.dart';

/// Une écoute : quel morceau, quand et combien de temps.
class Listen {
  const Listen({
    required this.start,
    required this.listened,
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.genre,
    required this.duration,
  });

  Listen.of(Song s, this.start, this.listened)
    : id = s.id,
      title = s.title,
      artist = s.artist,
      album = s.album,
      genre = s.genre,
      duration = s.duration;

  factory Listen.fromJson(Map<String, dynamic> j) => Listen(
    start: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    listened: Duration(seconds: j['s'] as int),
    id: j['id'] as String,
    title: j['t'] as String,
    artist: j['a'] as String,
    album: j['al'] as String,
    genre: j['g'] as String,
    duration: Duration(milliseconds: j['ms'] as int),
  );

  final DateTime start;
  final Duration listened;
  final String id;
  final String title;
  final String artist;
  final String album;
  final String genre;
  final Duration duration;

  Map<String, dynamic> toJson() => {
    'at': start.millisecondsSinceEpoch,
    's': listened.inSeconds,
    'id': id,
    't': title,
    'a': artist,
    'al': album,
    'g': genre,
    'ms': duration.inMilliseconds,
  };
}

/// Journal des écoutes, une par ligne, gardé sur le téléphone.
class ListeningLog extends ChangeNotifier {
  ListeningLog(this._natif) {
    _open = _find();
  }

  final Natif _natif;
  late final Future<File?> _open;

  /// Lectures et écritures à la suite, jamais ensemble.
  Future<void> _pending = Future.value();

  /// Par instant de début, une fois le fichier lu.
  Map<DateTime, Listen>? _all;

  Future<File?> _find() async {
    try {
      return File('${await _natif.filesDir()}/ecoutes.jsonl');
    } catch (e) {
      debugPrint("Journal d'écoute : $e");
      return null;
    }
  }

  /// Ajoute l'écoute. La même, plus longue, remplace la précédente à la
  /// lecture : rien n'est perdu si l'app est fermée au milieu d'un morceau.
  Future<void> add(Listen listen) =>
      _pending = _pending.then((_) async {
        try {
          final file = await _open;
          await file?.writeAsString(
            // Le retour à la ligne d'abord : une ligne coupée par une
            // fermeture n'abîme pas la suivante.
            '\n${jsonEncode(listen.toJson())}',
            mode: FileMode.append,
          );
        } catch (e) {
          debugPrint("Journal d'écoute : $e");
        }
        _all?[listen.start] = listen;
        notifyListeners();
      });

  /// Toutes les écoutes, dans l'ordre où elles ont commencé.
  Future<List<Listen>> read() async {
    if (_all == null) await (_pending = _pending.then((_) => _load()));
    return [...?_all?.values];
  }

  Future<void> _load() async {
    if (_all != null) return;
    final all = <DateTime, Listen>{};
    try {
      final file = await _open;
      if (file != null && await file.exists()) {
        for (final line in await file.readAsLines()) {
          try {
            final listen = Listen.fromJson(
              jsonDecode(line) as Map<String, dynamic>,
            );
            all[listen.start] = listen;
          } catch (_) {
            // Ligne coupée par une fermeture : les autres restent bonnes.
          }
        }
      }
      _all = all;
    } catch (e) {
      // Pas de cache : la lecture suivante réessaiera.
      debugPrint("Journal d'écoute : $e");
    }
  }
}
