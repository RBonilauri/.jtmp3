import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/song.dart';
import '../core/song_group.dart';
import '../core/stats.dart';
import '../data/stats.dart';
import 'cover.dart';
import 'services.dart';
import 'stats_parts.dart';
import 'stats_screen.dart';

/// Donne les écoutes d'un artiste ; rien tant qu'il n'y en a pas.
class _ArtistPlays extends StatefulWidget {
  const _ArtistPlays({required this.artist, required this.builder});

  final SongGroup artist;

  /// Ses écoutes, et celles où il est invité.
  final Widget Function(Stats stats, List<Play> plays, List<Play> asGuest)
  builder;

  @override
  State<_ArtistPlays> createState() => _ArtistPlaysState();
}

class _ArtistPlaysState extends State<_ArtistPlays> {
  late final _stats = Services.of(context).stats;

  @override
  void initState() {
    super.initState();
    _stats.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _stats,
    builder: (context, _) {
      final plays = [
        ..._stats.plays.where(
          (p) => _stats
              .shelvesOf(RankKind.artist, p.song)
              .any((s) => s.id == widget.artist.id),
        ),
      ];
      final ids = {for (final s in widget.artist.guestSongs) s.id};
      final asGuest = [..._stats.plays.where((p) => ids.contains(p.song.id))];
      return plays.isEmpty && asGuest.isEmpty
          ? const SizedBox.shrink()
          : widget.builder(_stats, plays, asGuest);
    },
  );
}

/// Image de l'artiste : la pochette de son album le plus écouté.
class ArtistCover extends StatefulWidget {
  const ArtistCover({super.key, required this.artist, required this.albums});

  final SongGroup artist;
  final List<SongGroup> albums;

  @override
  State<ArtistCover> createState() => _ArtistCoverState();
}

class _ArtistCoverState extends State<ArtistCover> {
  late final _stats = Services.of(context).stats;

  @override
  void initState() {
    super.initState();
    _stats.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _stats,
    builder: (context, _) {
      // Attendre les écoutes, pour ne pas montrer d'abord un autre album.
      final songs =
          _stats.ready
              ? coverSongs(widget.artist, widget.albums, _stats.plays)
              : const <Song>[];
      return Cover(
        song: songs.firstOrNull,
        others: [...songs.skip(1)],
        size: 96,
        radius: 14,
      );
    },
  );
}

/// Rang, temps et évolution de l'artiste.
class ArtistStats extends StatelessWidget {
  const ArtistStats({super.key, required this.artist});

  final SongGroup artist;

  @override
  Widget build(BuildContext context) => _ArtistPlays(
    artist: artist,
    builder: (stats, plays, asGuest) {
      final all = stats.top(
        RankKind.artist,
        Period.of(PeriodKind.all, stats.now),
      );
      final place = all.indexWhere((r) => r.id == artist.id) + 1;
      final year = lastYear(plays, stats.now);
      final first = year.indexWhere((d) => d > Duration.zero);
      return Container(
        margin: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        decoration: BoxDecoration(
          color: petrol,
          borderRadius: BorderRadius.circular(20),
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: petrolText, fontSize: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (plays.isNotEmpty)
                Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    _Number(
                      place == 1 ? '1er' : '${place}e',
                      'de tes artistes',
                    ),
                    _Number(longTime(totalOf(plays)), 'écoutées'),
                    _Number(
                      grouped(plays.length),
                      plays.length > 1 ? 'écoutes' : 'écoute',
                    ),
                  ],
                ),
              // Une courbe n'a de sens qu'à partir de deux mois.
              if (first >= 0 && first < 11) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 56,
                  child: CustomPaint(painter: _Curve(year.sublist(first))),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      capital(
                        months[DateTime(
                              stats.now.year,
                              stats.now.month - 11 + first,
                            ).month -
                            1],
                      ),
                    ),
                    Text(capital(months[stats.now.month - 1])),
                  ],
                ),
              ],
              if (asGuest.isNotEmpty) ...[
                if (plays.isNotEmpty) const SizedBox(height: 8),
                Text(
                  'En featuring : ${longTime(totalOf(asGuest))}, '
                  '${playCount(asGuest.length)}',
                ),
              ],
              if (plays.isNotEmpty) const SizedBox(height: 8),
              if (plays.isNotEmpty)
                Text(
                  'Première écoute le '
                  '${dateLabel(plays.first.start, year: true)}',
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Number extends StatelessWidget {
  const _Number(this.big, this.small);

  final String big;
  final String small;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        big,
        style: const TextStyle(
          fontSize: 26,
          height: 1.2,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
      Text(small),
    ],
  );
}

class _Curve extends CustomPainter {
  const _Curve(this.times);

  final List<Duration> times;

  @override
  void paint(Canvas canvas, Size size) {
    final most = times.map((t) => t.inSeconds).reduce(max);
    final line = Path();
    for (final (i, t) in times.indexed) {
      final x = size.width * i / (times.length - 1);
      final y =
          size.height - 2 - (size.height - 6) * t.inSeconds / max(1, most);
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    canvas.drawPath(
      Path.from(line)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = const Color(0xFF2B626B),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = apricot
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Curve old) => old.times != times;
}

/// Morceaux de l'artiste les plus écoutés.
class ArtistTop extends StatelessWidget {
  const ArtistTop({super.key, required this.artist});

  final SongGroup artist;

  @override
  Widget build(BuildContext context) => _ArtistPlays(
    artist: artist,
    builder: (stats, plays, _) {
      final top = [
        ...rank(
          plays,
          (s) => stats.shelfOf(RankKind.song, s),
          byTime: false,
        ).where((r) => stats.has(r.song)).take(4),
      ];
      if (top.isEmpty) return const SizedBox.shrink();
      final songs = [for (final r in top) r.song];
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StatsHeading('Tes plus écoutés'),
            for (final (i, r) in top.indexed)
              RankLine(
                place: i + 1,
                title: r.title,
                value: playCount(r.count),
                onTap: () => Services.of(context).playback.playFrom(songs, i),
              ),
          ],
        ),
      );
    },
  );
}
