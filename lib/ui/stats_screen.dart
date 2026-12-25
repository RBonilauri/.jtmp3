import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/stats.dart';
import '../data/stats.dart';
import 'collection_screen.dart';
import 'cover.dart';
import 'habits_screen.dart';
import 'recap_screen.dart';
import 'services.dart';
import 'stats_parts.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

void openStats(BuildContext context) {
  FocusScope.of(context).unfocus();
  _open(context, const StatsScreen());
}

/// Ouvre l'artiste, l'album ou le style, ou lit le morceau.
VoidCallback? _action(
  BuildContext context,
  Stats stats,
  RankKind kind,
  List<Ranked> all,
  int i,
) {
  final r = all[i];
  if (kind == RankKind.song) {
    if (!stats.has(r.song)) return null;
    final songs = [
      for (final other in all)
        if (stats.has(other.song)) other.song,
    ];
    return () =>
        Services.of(context).playback.playFrom(songs, songs.indexOf(r.song));
  }
  final group = stats.groupOf(kind, r);
  return group == null ? null : () => openGroup(context, group);
}

String _places(int n) => n > 1 ? '$n places' : '1 place';

/// Vue d'ensemble : temps d'écoute et têtes de classement.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  PeriodKind _kind = PeriodKind.week;
  Period? _chosen;

  @override
  Widget build(BuildContext context) => StatsPage(
    title: 'Stats',
    children: (context, stats) {
      final period = _chosen ?? Period.of(_kind, stats.now);
      final plays = stats.during(period);
      final recap =
          _kind == PeriodKind.month && plays.isNotEmpty ? period : stats.recap;
      return [
        SegmentedButton<PeriodKind>(
          showSelectedIcon: false,
          segments: [
            for (final k in PeriodKind.values)
              ButtonSegment(
                value: k,
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(k.label)),
              ),
          ],
          selected: {_kind},
          onSelectionChanged:
              (chosen) => setState(() {
                _kind = chosen.first;
                _chosen = null;
              }),
        ),
        _PeriodBar(
          period: period,
          stats: stats,
          onChanged: (p) => setState(() => _chosen = p),
        ),
        _TimePanel(period: period, plays: plays, stats: stats),
        if (plays.isNotEmpty) ...[
          _Artist(stats: stats, period: period),
          _Songs(stats: stats, period: period),
          _AlbumRow(stats: stats, period: period),
          _Genres(stats: stats, period: period),
        ],
        const SizedBox(height: 20),
        const Divider(height: 1),
        _Link(
          label: "Mes habitudes d'écoute",
          onTap: () => _open(context, const HabitsScreen()),
        ),
        const Divider(height: 1),
        _Link(
          label: 'Rétro : ${recap.label(stats.now).toLowerCase()}',
          onTap: () => _open(context, RecapScreen(month: recap)),
        ),
      ];
    },
  );
}

class _Link extends StatelessWidget {
  const _Link({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
            Icon(Icons.chevron_right, color: color),
          ],
        ),
      ),
    );
  }
}

/// Période affichée, avec de quoi remonter dans le temps.
class _PeriodBar extends StatelessWidget {
  const _PeriodBar({
    required this.period,
    required this.stats,
    required this.onChanged,
  });

  final Period period;
  final Stats stats;
  final ValueChanged<Period> onChanged;

  @override
  Widget build(BuildContext context) {
    final all = period.kind == PeriodKind.all;
    final first = stats.plays.first.start;
    final label = Text(
      all
          ? 'Depuis le ${dateLabel(first, year: true)}'
          : period.label(stats.now),
      textAlign: TextAlign.center,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Row(
        children: [
          if (!all)
            IconButton(
              tooltip: 'Période précédente',
              onPressed:
                  first.isBefore(period.start)
                      ? () => onChanged(period.previous)
                      : null,
              icon: const Icon(Icons.chevron_left),
            ),
          Expanded(child: label),
          if (!all)
            IconButton(
              tooltip: 'Période suivante',
              onPressed:
                  period.contains(stats.now)
                      ? null
                      : () => onChanged(period.next),
              icon: const Icon(Icons.chevron_right),
            ),
        ],
      ),
    );
  }
}

class _TimePanel extends StatelessWidget {
  const _TimePanel({
    required this.period,
    required this.plays,
    required this.stats,
  });

  final Period period;
  final List<Play> plays;
  final Stats stats;

  String _summary() {
    if (plays.isEmpty) return "Rien d'écouté sur cette période";
    final found = discoveries(stats.plays, period);
    final different = {for (final p in plays) p.song.id}.length;
    final detail = switch (found) {
      null ||
      0 => different > 1 ? '${grouped(different)} morceaux différents' : null,
      1 => 'dont 1 morceau découvert',
      _ => 'dont ${grouped(found)} morceaux découverts',
    };
    return [playCount(plays.length), if (detail != null) detail].join(', ');
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
    decoration: BoxDecoration(
      color: petrol,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            longTime(totalOf(plays)),
            style: const TextStyle(
              fontSize: 50,
              height: 1.1,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.5,
              color: Colors.white,
            ),
          ),
        ),
        Text(
          _summary(),
          style: const TextStyle(fontSize: 15, color: petrolText),
        ),
        if (plays.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Bars(bars: barsOf(plays, period)),
        ],
      ],
    ),
  );
}

class _Bars extends StatelessWidget {
  const _Bars({required this.bars});

  final List<({String label, String name, Duration time})> bars;

  @override
  Widget build(BuildContext context) {
    final most = bars.map((b) => b.time).reduce((a, b) => a > b ? a : b);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final b in bars)
          Expanded(
            child: Semantics(
              label: '${b.name} : ${longTime(b.time)}',
              excludeSemantics: true,
              child: Tooltip(
                message: '${capital(b.name)} : ${longTime(b.time)}',
                triggerMode: TooltipTriggerMode.tap,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: bars.length > 7 ? 2 : 4,
                  ),
                  child: Column(
                    children: [
                      Container(
                        height:
                            4 +
                            76 *
                                b.time.inSeconds /
                                (most.inSeconds == 0 ? 1 : most.inSeconds),
                        decoration: BoxDecoration(
                          color: b.time == most ? apricot : petrolBar,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                            bottom: Radius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          b.label,
                          style: const TextStyle(
                            fontSize: 12,
                            color: petrolText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Ce qui a changé depuis la période d'avant ; vide si rien à comparer.
String _moved(Ranked r, Period period, Stats stats) {
  if (period.kind == PeriodKind.all || stats.during(period.previous).isEmpty) {
    return '';
  }
  return switch (r.move) {
    null => 'Pas là la période d’avant',
    0 => 'Même place',
    > 0 => '${_places(r.move!)} de mieux',
    _ => '${_places(-r.move!)} de moins',
  };
}

class _Artist extends StatelessWidget {
  const _Artist({required this.stats, required this.period});

  final Stats stats;
  final Period period;

  @override
  Widget build(BuildContext context) {
    final all = stats.top(RankKind.artist, period);
    if (all.isEmpty) return const SizedBox.shrink();
    final r = all.first;
    final scheme = Theme.of(context).colorScheme;
    final moved = _moved(r, period, stats);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        StatsHeading(
          'Artiste le plus écouté',
          trailing: _SeeAll(kind: RankKind.artist, period: period),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(48),
          onTap: _action(context, stats, RankKind.artist, all, 0),
          child: Row(
            children: [
              Cover(song: r.song, size: 96, radius: 48),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 24,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${longTime(r.time)} · ${playCount(r.count)}',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    if (moved.isNotEmpty)
                      Text(
                        moved,
                        style: TextStyle(
                          color: scheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.kind, required this.period});

  final RankKind kind;
  final Period period;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed:
        () => _open(context, RankingScreen(period: period, initial: kind)),
    child: Text('Voir tout', semanticsLabel: 'Voir tout : ${kind.label}'),
  );
}

class _Songs extends StatelessWidget {
  const _Songs({required this.stats, required this.period});

  final Stats stats;
  final Period period;

  @override
  Widget build(BuildContext context) {
    final all = stats.top(RankKind.song, period, byTime: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        StatsHeading(
          'Morceaux',
          trailing: _SeeAll(kind: RankKind.song, period: period),
        ),
        for (final (i, r) in all.take(3).indexed)
          RankLine(
            place: i + 1,
            title: r.title,
            subtitle: r.shelf.subtitle,
            value: playCount(r.count),
            onTap: _action(context, stats, RankKind.song, all, i),
          ),
      ],
    );
  }
}

class _AlbumRow extends StatelessWidget {
  const _AlbumRow({required this.stats, required this.period});

  final Stats stats;
  final Period period;

  @override
  Widget build(BuildContext context) {
    final all = stats.top(RankKind.album, period);
    if (all.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        StatsHeading(
          'Albums',
          trailing: _SeeAll(kind: RankKind.album, period: period),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(
                child:
                    i >= all.length
                        ? const SizedBox.shrink()
                        : InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _action(
                            context,
                            stats,
                            RankKind.album,
                            all,
                            i,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AspectRatio(
                                aspectRatio: 1,
                                child: Cover(song: all[i].song, radius: 12),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                all[i].title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                longTime(all[i].time),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Genres extends StatelessWidget {
  const _Genres({required this.stats, required this.period});

  final Stats stats;
  final Period period;

  static const _colors = [
    (brick, Colors.white),
    (petrol, Colors.white),
    (sand, ink),
    (Color(0xFFCBD6D5), ink),
  ];

  @override
  Widget build(BuildContext context) {
    final all = stats.top(RankKind.genre, period);
    final scheme = Theme.of(context).colorScheme;
    final total = all.fold(Duration.zero, (sum, r) => sum + r.time);
    final without =
        stats.during(period).where((p) => p.song.genre.isEmpty).length;
    int percent(Duration d) =>
        (d.inSeconds * 100 / max(1, total.inSeconds)).round();
    final shares = [
      for (final r in all.take(all.length > 4 ? 3 : 4)) (r.title, r.time),
      if (all.length > 4)
        ('Autres', all.skip(3).fold(Duration.zero, (sum, r) => sum + r.time)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        StatsHeading(
          'Styles',
          trailing:
              all.isEmpty
                  ? null
                  : _SeeAll(kind: RankKind.genre, period: period),
        ),
        if (all.isNotEmpty) ...[
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Row(
                children: [
                  for (final (i, (_, time)) in shares.indexed) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Expanded(
                      flex: time.inSeconds + 1,
                      child: Container(height: 28, color: _colors[i].$1),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              for (final (i, (title, time)) in shares.indexed)
                Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: _colors[i].$1,
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                        ),
                      ),
                      TextSpan(
                        text: '$title ',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: '${percent(time)} %'),
                    ],
                  ),
                ),
            ],
          ),
        ],
        if (without > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              all.isEmpty
                  ? 'Aucun de ces morceaux n’a de style.'
                  : 'Sans compter ${playCount(without)} de morceaux sans '
                      'style.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// Ligne de classement sans pochette.
class RankLine extends StatelessWidget {
  const RankLine({
    super.key,
    required this.place,
    required this.title,
    required this.value,
    this.subtitle = '',
    this.onTap,
  });

  final int place;
  final String title;
  final String subtitle;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Row(
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(30),
              child: Text(
                '$place',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(value, style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

/// Classements complets d'une période.
class RankingScreen extends StatefulWidget {
  const RankingScreen({super.key, required this.period, required this.initial});

  final Period period;
  final RankKind initial;

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  static const _limit = 100;

  bool _byTime = true;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: RankKind.values.length,
    initialIndex: widget.initial.index,
    child: Builder(
      builder: (context) {
        final tabs = DefaultTabController.of(context);
        return ListenableBuilder(
          listenable: tabs,
          builder:
              (context, _) => StatsPage(
                // Une page par onglet : la nouvelle part du haut.
                key: ValueKey(tabs.index),
                title: 'Classements',
                bar: TabBar(
                  controller: tabs,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  tabs: [for (final k in RankKind.values) Tab(text: k.label)],
                ),
                children:
                    (context, stats) =>
                        _list(context, stats, RankKind.values[tabs.index]),
              ),
        );
      },
    ),
  );

  List<Widget> _list(BuildContext context, Stats stats, RankKind kind) {
    final scheme = Theme.of(context).colorScheme;
    final all =
        stats.top(kind, widget.period, byTime: _byTime).take(_limit).toList();
    double value(Ranked r) =>
        _byTime ? r.time.inSeconds.toDouble() : r.count.toDouble();
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              widget.period.label(stats.now),
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          OutlinedButton.icon(
            onPressed: () => setState(() => _byTime = !_byTime),
            icon: const Icon(Icons.swap_vert, size: 18),
            label: Text(_byTime ? 'Par temps' : 'Par écoutes'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (all.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            kind == RankKind.genre
                ? 'Aucun des morceaux écoutés n’a de style.'
                : 'Rien à classer sur cette période.',
          ),
        ),
      for (final (i, r) in all.indexed)
        _RankTile(
          place: i + 1,
          ranked: r,
          round: kind == RankKind.artist,
          share: value(r) / max(1, value(all.first)),
          value: _byTime ? longTime(r.time) : playCount(r.count),
          detail: [
            if (r.shelf.subtitle.isNotEmpty) r.shelf.subtitle,
            if (kind == RankKind.genre)
              stats
                  .subStylesOf(r, widget.period, byTime: _byTime)
                  .take(3)
                  .map(
                    (s) =>
                        '${s.title} '
                        '${_byTime ? longTime(s.time) : grouped(s.count)}',
                  )
                  .join(', '),
            _moved(r, widget.period, stats),
          ].where((s) => s.isNotEmpty).join(' · '),
          onTap: _action(context, stats, kind, all, i),
        ),
    ];
  }
}

class _RankTile extends StatelessWidget {
  const _RankTile({
    required this.place,
    required this.ranked,
    required this.round,
    required this.share,
    required this.value,
    required this.detail,
    required this.onTap,
  });

  final int place;
  final Ranked ranked;
  final bool round;
  final double share;
  final String value;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // En gros texte, la valeur passe sous le nom.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final below = [if (large) value, if (detail.isNotEmpty) detail].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(34),
              child: Text(
                '$place',
                style: TextStyle(
                  fontSize: place > 3 ? 16 : 22,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
            ),
            Cover(song: ranked.song, size: 56, radius: round ? 28 : 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          ranked.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (!large) ...[
                        const SizedBox(width: 8),
                        Text(
                          value,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  LinearProgressIndicator(
                    value: share,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    backgroundColor: scheme.surfaceContainerHigh,
                    color: place == 1 ? scheme.primary : scheme.secondary,
                    semanticsLabel: 'Par rapport au premier',
                  ),
                  if (below.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      below,
                      maxLines: large ? 4 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
