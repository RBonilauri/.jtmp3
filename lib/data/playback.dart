import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/play_order.dart';
import '../core/song.dart';

/// Lecture en cours. Les écrans n'utilisent que cette classe.
abstract class Playback extends ChangeNotifier {
  /// Liste de lecture dans l'ordre où elle sera jouée.
  List<QueueItem> get queue;

  /// Place du morceau en cours dans [queue], `null` si rien n'est lancé.
  int? get index;
  Song? get current => index == null ? null : queue[index!].song;

  bool get playing;
  PlayMode get mode;
  ValueListenable<Duration> get position;

  /// Position exacte, pour les images qui suivent le son.
  Duration get now;
  Duration get duration;

  /// Numéro donné par Android au son en cours, pour y poser l'égaliseur.
  ValueListenable<int?> get audioSession;

  /// Volume de la lecture, de 0 à 1, sans toucher à celui du téléphone.
  Future<void> setVolume(double volume);

  /// Message à montrer si un fichier est illisible, sinon `null`.
  ValueListenable<String?> get error;

  Future<void> playFrom(List<Song> songs, int index);
  Future<void> toggle();

  /// Lance [songs] selon le mode : au hasard en aléatoire, sinon du début.
  Future<void> playAll(List<Song> songs) async {
    if (songs.isEmpty) return;
    final shuffled = mode == PlayMode.shuffle;
    await playFrom(songs, shuffled ? Random().nextInt(songs.length) : 0);
  }

  /// Passe en aléatoire et lance un morceau de [songs] au hasard.
  Future<void> shuffleAll(List<Song> songs) async {
    if (songs.isEmpty) return;
    await setMode(PlayMode.shuffle);
    await playAll(songs);
  }

  /// Places dans [queue] des morceaux dans leur ordre d'avant le mode aléatoire.
  List<int> get originalOrder;

  /// Remet une liste en place sans la lancer. Sans effet si une autre a déjà
  /// été choisie. [order] vient de [originalOrder].
  Future<void> restore(
    List<Song> songs,
    int index,
    Duration position, {
    PlayMode mode = PlayMode.auto,
    List<int>? order,
  });
  Future<void> next();

  /// Revient au début, ou au morceau d'avant dans les 5 premières secondes.
  Future<void> previous();
  Future<void> seek(Duration position);
  Future<void> setMode(PlayMode mode);

  /// Montre les nouvelles infos des morceaux de la file.
  void updateSongs(Map<String, Song> byId);

  /// Enlève de la file des morceaux supprimés, même celui en cours.
  Future<void> forget(Set<String> ids);

  /// Libère les fichiers [ids] pendant [action], puis reprend la lecture au
  /// même endroit si l'un d'eux était en cours.
  Future<void> whileReleased(Set<String> ids, Future<void> Function() action);

  Future<void> jumpTo(QueueItem item);
  Future<void> playNext(Song song);
  Future<void> removeFromQueue(QueueItem item);

  /// Place [item] à l'index [to] de [queue], une fois retiré de sa place.
  Future<void> moveInQueue(QueueItem item, int to);
}
