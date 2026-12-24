import 'dart:math';

import 'song.dart';

/// Ce que fait le bouton de gauche de la page de lecture, dans l'ordre.
enum PlayMode {
  auto('Lecture auto'),
  shuffle('Aléatoire'),
  repeatOne('Musique en boucle');

  const PlayMode(this.label);
  final String label;

  PlayMode get next => values[(index + 1) % values.length];
}

/// Une place dans la liste de lecture. Le même morceau peut y être deux fois.
class QueueItem {
  QueueItem(this.song);

  /// Change quand les infos du fichier sont modifiées.
  Song song;
}

/// Jusqu'à cette durée, « précédent » passe au morceau d'avant ; ensuite, il
/// revient au début du morceau.
const restartAfter = Duration(seconds: 5);

/// Où aller avec « précédent » : `null` pour revenir au début du morceau.
int? previousTarget(int index, Duration position) =>
    index > 0 && position <= restartAfter ? index - 1 : null;

/// Liste de lecture et place du morceau en cours.
typedef PlayOrder = ({List<QueueItem> items, int index});

/// Ordre de lecture de [original] autour de [current], selon [mode].
///
/// En aléatoire, le morceau en cours passe en tête et tous les autres suivent,
/// mélangés : chacun est joué une seule fois.
PlayOrder orderFor(
  List<QueueItem> original,
  QueueItem current,
  PlayMode mode, [
  Random? random,
]) {
  if (mode != PlayMode.shuffle) {
    return (items: List.of(original), index: original.indexOf(current));
  }
  final others =
      original.where((i) => !identical(i, current)).toList()..shuffle(random);
  return (items: [current, ...others], index: 0);
}
