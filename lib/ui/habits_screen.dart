import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import '../core/stats.dart';
import '../data/stats.dart';
import 'services.dart';
import 'stats_parts.dart';

String _days(int n) => n > 1 ? '${grouped(n)} jours' : '$n jour';

/// Quand et comment tu écoutes.
class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context) => StatsPage(
    title: 'Mes habitudes',
    children: (context, stats) {
      final now = stats.now;
      final since = DateTime(now.year, now.month - 3, now.day);
      final recent = [...stats.plays.where((p) => p.start.isAfter(since))];
      return [
        _Moments(plays: recent),
        const SizedBox(height: 20),
        _Numbers(stats: stats, recent: recent, since: since),
        const SizedBox(height: 16),
        _Shares(stats: stats),
        _Curiosities(stats: stats),
      ];
    },
  );
}

class _Moments extends StatelessWidget {
  const _Moments({required this.plays});

  final List<Play> plays;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final heat = heatOf(plays);
    final most = heat.expand((d) => d).reduce((a, b) => a > b ? a : b);
    final favorite = favoriteMoment(plays);
    final grey = TextStyle(fontSize: 13, color: scheme.onSurfaceVariant);
    Color color(Duration d) {
      if (d == Duration.zero) return scheme.surfaceContainerHigh;
      if (d == most) return scheme.primary;
      return Color.lerp(
        scheme.surfaceContainerHigh,
        scheme.secondary,
        0.2 + 0.8 * d.inSeconds / most.inSeconds,
      )!;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          favorite == null
              ? 'Rien ces trois derniers mois'
              : 'Surtout $favorite',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          "Plus la couleur ressort, plus tu écoutes. Trois derniers mois.",
          style: grey,
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
          child: Table(
            columnWidths: {
              0: FixedColumnWidth(MediaQuery.textScalerOf(context).scale(34)),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              for (final (i, day) in heat.indexed)
                TableRow(
                  children: [
                    Text(capital(weekdays[i].substring(0, 3)), style: grey),
                    for (final time in day)
                      Container(
                        height: 26,
                        margin: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: color(time),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            left: MediaQuery.textScalerOf(context).scale(34) + 2,
            top: 2,
          ),
          child: ExcludeSemantics(
            child: Row(
              children: [
                // Chaque heure au début de son quart de journée.
                for (final h in [0, 6, 12, 18])
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('$h h', style: grey),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers({
    required this.stats,
    required this.recent,
    required this.since,
  });

  final Stats stats;
  final List<Play> recent;
  final DateTime since;

  @override
  Widget build(BuildContext context) {
    final run = streaks(stats.plays, stats.now);
    final first = dayOf(stats.plays.first.start);
    final from = first.isAfter(since) ? first : dayOf(since);
    // Midi : un changement d'heure ne fait pas perdre un jour.
    final days =
        DateTime(
          stats.now.year,
          stats.now.month,
          stats.now.day,
          12,
        ).difference(from).inDays +
        1;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _Tile(
              color: brick,
              big: _days(run.current),
              small:
                  run.current >= run.record
                      ? "d'écoute d'affilée, ton record"
                      : "d'écoute d'affilée, ton record est ${run.record}",
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Tile(
              color: petrol,
              big: longTime(totalOf(recent) ~/ days),
              small: 'par jour en moyenne',
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.color, required this.big, required this.small});

  final Color color;
  final String big;
  final String small;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: Colors.white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              big,
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
            ),
          ),
          Text(small),
        ],
      ),
    ),
  );
}

/// Part de la bibliothèque déjà écoutée.
class _Shares extends StatelessWidget {
  const _Shares({required this.stats});

  final Stats stats;

  static const _often = 5;

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final scheme = Theme.of(context).colorScheme;
    final songs = services.library.sorted;
    if (songs.isEmpty) return const SizedBox.shrink();
    final counts = [for (final s in songs) services.listening.countOf(s)];
    final often = counts.where((n) => n >= _often).length;
    final never = counts.where((n) => n == 0).length;
    final shares = [
      (often, 'écoutés $_often fois ou plus', brick),
      (songs.length - often - never, 'écoutés moins souvent', sand),
      (never, 'jamais écoutés', scheme.outlineVariant),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatsHeading('Ta bibliothèque : ${grouped(songs.length)} morceaux'),
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                for (final (n, _, color) in shares)
                  if (n > 0)
                    Expanded(
                      flex: n,
                      child: Container(
                        height: 28,
                        color: color,
                        margin: const EdgeInsets.only(right: 2),
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final (n, label, color) in shares)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${grouped(n)} ',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: label),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Curiosities extends StatelessWidget {
  const _Curiosities({required this.stats});

  final Stats stats;

  @override
  Widget build(BuildContext context) {
    final loop = mostLooped(stats.plays);
    final skip = mostSkipped(stats.skipped);
    final back = comeback(stats.plays);
    final owls = rankAll(
      atNight(stats.plays),
      (s) => stats.shelvesOf(RankKind.artist, s),
      byTime: false,
    );
    final lines = <(String, String, Song?)>[
      if (loop != null)
        (
          'Le plus écouté en boucle',
          '${loop.song.title}, ${loop.times} fois de suite '
              'le ${dateLabel(loop.day)}',
          loop.song,
        ),
      if (skip != null)
        (
          'Le plus souvent passé',
          '${skip.song.title}, coupé ${skip.times} fois avant de compter',
          skip.song,
        ),
      if (back != null)
        (
          'Le retour inattendu',
          '${back.song.title}, réécouté après ${back.days ~/ 30} mois',
          back.song,
        ),
      if (owls.isNotEmpty && owls.first.count >= 3)
        (
          'Ton oiseau de nuit',
          '${owls.first.title}, ${playCount(owls.first.count)} entre minuit '
              'et 5 h',
          null,
        ),
    ];
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const StatsHeading('Curiosités'),
        if (lines.isEmpty)
          Text(
            'Morceau en boucle, le plus souvent passé, retrouvé après des '
            'mois : elles apparaîtront au fil de tes écoutes.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        for (final (i, (title, text, song)) in lines.indexed) ...[
          if (i > 0) const Divider(height: 1),
          InkWell(
            onTap:
                song == null || !stats.has(song)
                    ? null
                    : () => Services.of(context).playback.playFrom([song], 0),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(text, style: TextStyle(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
