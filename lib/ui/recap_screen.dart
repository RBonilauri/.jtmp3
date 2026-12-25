import 'package:material_ui/material_ui.dart';

import '../core/stats.dart';
import '../data/stats.dart';
import 'services.dart';
import 'stats_parts.dart';

typedef _Card = ({String over, String big, String small});

/// Le mois en quelques cartes plein écran.
class RecapScreen extends StatefulWidget {
  const RecapScreen({super.key, required this.month});

  final Period month;

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  var _at = 0;
  late final _cards = _build(Services.of(context).stats);

  List<_Card> _build(Stats stats) {
    final month = widget.month;
    final plays = stats.during(month);
    final running = month.contains(stats.now);
    final name = months[month.start.month - 1];
    final of = RegExp('^[aeiouyàâéèêëîïôöûü]').hasMatch(name) ? "d'" : 'de ';
    final artists = stats.top(RankKind.artist, month);
    final songs = stats.top(RankKind.song, month, byTime: false);
    final days = {for (final p in plays) dayOf(p.start)}.length;
    final loop = mostLooped(plays);
    // Entendus avant le mois : tout le reste est une découverte.
    final before = {
      for (final p in stats.plays)
        if (p.start.isBefore(month.start))
          for (final a in stats.shelvesOf(RankKind.artist, p.song)) a.id,
    };
    final fresh =
        before.isEmpty
            ? const <Ranked>[]
            : [...artists.where((r) => !before.contains(r.id))];
    final byDay = <DateTime, Duration>{};
    for (final p in plays) {
      final day = dayOf(p.start);
      byDay[day] = (byDay[day] ?? Duration.zero) + p.listened;
    }
    final best = byDay.entries.reduce((a, b) => b.value > a.value ? b : a);
    return [
      (
        over:
            running ? 'Ton mois $of$name, pour le moment' : 'Ton mois $of$name',
        big: '${longTime(totalOf(plays))} de musique',
        small:
            '${playCount(plays.length)}, sur $days jour${days > 1 ? 's' : ''}.',
      ),
      if (artists.isNotEmpty)
        (
          over: 'Ton artiste du mois',
          big: artists.first.title,
          small:
              '${longTime(artists.first.time)} ensemble, et '
              '${playCount(artists.first.count)}.',
        ),
      (
        over: 'Ton morceau du mois',
        big: songs.first.title,
        small:
            '${playCount(songs.first.count)}'
            '${loop?.song.id == songs.first.song.id ? ', dont ${loop!.times} '
                    'de suite le ${dateLabel(loop.day)}' : ''}.',
      ),
      if (fresh.isNotEmpty)
        (
          over: 'Ta découverte du mois',
          big: fresh.first.title,
          small:
              'Première fois ce mois-ci, et déjà '
              '${playCount(fresh.first.count)}.',
        ),
      (
        over: 'Ta plus grosse journée',
        big: capital(
          '${weekdays[best.key.weekday - 1]} ${dateLabel(best.key)}',
        ),
        small: '${longTime(best.value)} de musique ce jour-là.',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final card = _cards[_at];
    final look = _looks[_at % _looks.length];
    final size = switch (card.big.length) {
      > 28 => 36.0,
      > 14 => 46.0,
      _ => 60.0,
    };
    final last = _at == _cards.length - 1;
    void go(int at) => setState(() => _at = at);
    return Scaffold(
      backgroundColor: look.background,
      body: CustomPaint(
        painter: _Rings(look),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  label: 'Carte ${_at + 1} sur ${_cards.length}',
                  child: Row(
                    children: [
                      for (var i = 0; i < _cards.length; i++)
                        Expanded(
                          child: Container(
                            height: 4,
                            margin: EdgeInsets.only(left: i > 0 ? 5 : 0),
                            decoration: BoxDecoration(
                              color:
                                  i <= _at
                                      ? look.text
                                      : look.text.withValues(alpha: 0.33),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IconButton(
                    tooltip: 'Fermer',
                    color: look.text,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey(_at),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(color: look.text),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            card.over,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            card.big,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: size,
                              height: 1,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -size / 30,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            card.small,
                            style: const TextStyle(fontSize: 18),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (_at > 0) ...[
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 52),
                            backgroundColor: look.background,
                            foregroundColor: look.text,
                            side: BorderSide(color: look.text, width: 2),
                          ),
                          onPressed: () => go(_at - 1),
                          child: const Text('Précédent'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          backgroundColor: look.text,
                          foregroundColor: look.background,
                        ),
                        onPressed:
                            () =>
                                last
                                    ? Navigator.of(context).pop()
                                    : go(_at + 1),
                        child: Text(last ? 'Terminer' : 'Suivant'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

typedef _Look = ({Color background, Color text, double x, List<Color> rings});

const _looks = <_Look>[
  (
    background: brick,
    text: Colors.white,
    x: 0.64,
    rings: [petrol, coral, apricot, brick, ink, sand],
  ),
  (
    background: sand,
    text: ink,
    x: 0.33,
    rings: [brick, apricot, petrol, sand, coral, ink],
  ),
  (
    background: petrol,
    text: Colors.white,
    x: 0.72,
    rings: [mist, ink, sand, petrol, apricot, brick],
  ),
  (
    background: ink,
    text: Colors.white,
    x: 0.5,
    rings: [coral, mist, ink, sand, petrol, apricot],
  ),
  (
    background: apricot,
    text: ink,
    x: 0.4,
    rings: [petrol, sand, brick, apricot, ink, coral],
  ),
];

/// Disque aux couleurs de la carte, sous le texte.
class _Rings extends CustomPainter {
  const _Rings(this.look);

  final _Look look;

  static const _sizes = [250, 208, 160, 112, 66, 26];

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 390;
    // Le haut du disque reste sous le texte, quel que soit l'écran.
    final radius = _sizes.first * unit;
    final center = Offset(
      size.width * look.x,
      (size.height * 0.4 + radius).clamp(0, size.height * 0.8),
    );
    for (final (i, r) in _sizes.indexed) {
      canvas.drawCircle(center, r * unit, Paint()..color = look.rings[i]);
    }
  }

  @override
  bool shouldRepaint(_Rings old) => old.look != look;
}
