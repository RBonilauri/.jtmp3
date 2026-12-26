import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import '../core/song_group.dart';
import '../core/stats.dart';
import '../data/stats.dart';
import 'collection_screen.dart';
import 'services.dart';
import 'stats_parts.dart';

/// Une ligne : toucher lit le morceau, ou ouvre l'artiste.
typedef _Line = ({String title, String text, Song? song, Ranked? artist});

String _months(int days) => '${days ~/ 30} mois';

/// Ce que les écoutes ont de drôle ou d'inattendu. Chaque ligne n'apparaît
/// que s'il y a vraiment quelque chose à dire.
class Curiosities extends StatelessWidget {
  const Curiosities({super.key, required this.stats});

  final Stats stats;

  List<(String, List<_Line?>)> _find(BuildContext context) {
    final plays = stats.plays;
    Iterable<Shelf> artists(Song s) => stats.shelvesOf(RankKind.artist, s);
    Ranked? topOf(Iterable<Play> some) =>
        rankAll(
          some,
          artists,
          byTime: false,
        ).where((r) => r.count >= 3).firstOrNull;
    _Line line(String title, String text, {Song? song, Ranked? artist}) => (
      title: title,
      text: text,
      song: song,
      artist: artist,
    );

    final total = totalOf(plays);
    return [
      (
        'Records',
        [
          if (biggestDay(plays) case final d?)
            line(
              'Ta plus grosse journée',
              '${longTime(d.time)} de musique le ${dateLabel(d.day)}',
            )
          else
            null,
          if (longestSession(plays) case final s?)
            line(
              'Ta plus longue séance',
              '${longTime(s.time)} sans vraie pause le ${dateLabel(s.start)}, '
                  '${s.songs} morceaux',
            )
          else
            null,
          if (mostVariedDay(plays, (s) => stats.shelvesOf(RankKind.genre, s))
              case final d?)
            line(
              'Ta journée caméléon',
              '${d.styles} styles différents le ${dateLabel(d.day)}',
            )
          else
            null,
          if (favoriteDecade(plays) case final d?)
            line(
              'Ta décennie',
              'Les années ${d.decade}, ${d.percent} % de ton écoute',
            )
          else
            null,
          if (total >= const Duration(days: 1))
            line(
              'Tout à la suite',
              '${total.inDays} jour${total.inDays > 1 ? 's' : ''} et '
                  '${total.inHours % 24} h de musique, sans dormir',
            )
          else
            null,
        ],
      ),
      (
        'Morceaux',
        [
          if (mostLooped(plays) case final l?)
            line(
              'Le plus écouté en boucle',
              '${l.song.title}, ${l.times} fois de suite '
                  'le ${dateLabel(l.day)}',
              song: l.song,
            )
          else
            null,
          if (crush(plays) case final c?)
            line(
              'Le coup de foudre',
              '${c.song.title}, ${playCount(c.times)} la semaine de sa '
                  'découverte',
              song: c.song,
            )
          else
            null,
          if (mostFaithful(plays) case final f?)
            line(
              'Le fidèle',
              '${f.song.title}, écouté ${f.days} jours différents',
              song: f.song,
            )
          else
            null,
          if (inseparable(plays) case final i?)
            line(
              'Les inséparables',
              '${i.first.title}, puis ${i.second.title}, ${i.times} fois',
              song: i.first,
            )
          else
            null,
          if (mostSkipped(stats.skipped) case final s?)
            line(
              'Le plus souvent passé',
              '${s.song.title}, coupé ${s.times} fois avant de compter',
              song: s.song,
            )
          else
            null,
          if (comeback(plays) case final b?)
            line(
              'Le retour inattendu',
              '${b.song.title}, réécouté après ${_months(b.days)}',
              song: b.song,
            )
          else
            null,
          if (forgotten(plays, stats.now) case final f?)
            line(
              'Le grand oublié',
              '${f.song.title}, ${playCount(f.times)} puis plus rien depuis '
                  '${_months(f.days)}',
              song: f.song,
            )
          else
            null,
          if (oldestHeard(plays) case final o?)
            line('Le plus ancien', '${o.title}, ${o.year}', song: o)
          else
            null,
          if (longestHeard(plays) case final l?)
            line(
              'Le marathon',
              '${l.title}, ${longTime(l.duration)} écoutées en entier',
              song: l,
            )
          else
            null,
        ],
      ),
      (
        'Artistes',
        [
          if (topOf(atDawn(plays)) case final r?)
            line(
              'Ton réveil',
              '${r.title}, ${playCount(r.count)} entre 5 h et 9 h',
              artist: r,
            )
          else
            null,
          if (topOf(atNight(plays)) case final r?)
            line(
              'Ton oiseau de nuit',
              '${r.title}, ${playCount(r.count)} entre minuit et 5 h',
              artist: r,
            )
          else
            null,
          if (weekendArtist(plays, artists) case final r?)
            line(
              'Ton artiste du week-end',
              '${r.title}, presque jamais en semaine',
              artist: r,
            )
          else
            null,
          if (oneSongArtist(plays, artists, {
                for (final g in Services.of(
                  context,
                ).library.allOf(GroupKind.artist))
                  g.id: g.songs.length,
              })
              case final o?)
            line(
              "L'artiste d'un seul titre",
              '${o.artist.title} : ${o.owned} morceaux, mais tu ne lances '
                  'que ${o.artist.song.title}',
              artist: o.artist,
            )
          else
            null,
        ],
      ),
    ];
  }

  VoidCallback? _action(BuildContext context, _Line line) {
    if (line.song case final song? when stats.has(song)) {
      return () => Services.of(context).playback.playFrom([song], 0);
    }
    if (line.artist case final artist?) {
      final group = stats.groupOf(RankKind.artist, artist);
      if (group != null) return () => openGroup(context, group);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    final sections = _find(context);
    final hidden = sections.expand((s) => s.$2).where((l) => l == null).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const StatsHeading('Curiosités'),
        for (final (name, all) in sections)
          if (all.nonNulls.toList() case final lines when lines.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                name,
                style: TextStyle(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (final (i, line) in lines.indexed) ...[
              if (i > 0) const Divider(height: 1),
              InkWell(
                onTap: _action(context, line),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(line.text, style: muted),
                    ],
                  ),
                ),
              ),
            ],
          ],
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              hidden > 1
                  ? '$hidden autres curiosités apparaîtront au fil de tes '
                      'écoutes.'
                  : 'Une autre curiosité apparaîtra au fil de tes écoutes.',
              style: muted,
            ),
          ),
      ],
    );
  }
}
