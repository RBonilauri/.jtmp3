import 'dart:math';

import 'song.dart';
import 'song_group.dart';

const months = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', //
  'août', 'septembre', 'octobre', 'novembre', 'décembre',
];
const weekdays = [
  'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche', //
];

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
String dateLabel(DateTime d, {bool year = false}) =>
    '${d.day == 1 ? '1er' : d.day} ${months[d.month - 1]}'
    '${year ? ' ${d.year}' : ''}';
String capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// « 45 min », « 12 h 40 », « 412 h ».
String longTime(Duration d) {
  if (d.inMinutes < 1) return '${d.inSeconds} s';
  if (d.inHours < 1) return '${d.inMinutes} min';
  if (d.inHours >= 100) return '${grouped(d.inHours)} h';
  return '${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')}';
}

/// Milliers séparés par une espace insécable.
String grouped(int n) =>
    '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '\u00a0');

String playCount(int n) => '${grouped(n)} écoute${n > 1 ? 's' : ''}';

/// Temps à écouter pour qu'un morceau compte : 30 secondes, ou la moitié s'il
/// dure moins d'une minute.
Duration neededFor(Duration song) {
  const enough = Duration(seconds: 30);
  final half = song ~/ 2;
  return half > Duration.zero && half < enough ? half : enough;
}

/// Une écoute rattachée à son morceau.
class Play {
  const Play(this.song, this.start, this.listened);

  final Song song;
  final DateTime start;
  final Duration listened;

  bool get counted => listened >= neededFor(song.duration);
}

enum PeriodKind {
  week('Semaine'),
  month('Mois'),
  year('Année'),
  all('Tout');

  const PeriodKind(this.label);
  final String label;
}

/// Semaine, mois ou année du calendrier, ou tout depuis le début.
class Period {
  const Period._(this.kind, this.start, this.end);

  factory Period.of(PeriodKind kind, DateTime day) => switch (kind) {
    PeriodKind.week => Period._(
      kind,
      DateTime(day.year, day.month, day.day - day.weekday + 1),
      DateTime(day.year, day.month, day.day - day.weekday + 8),
    ),
    PeriodKind.month => Period._(
      kind,
      DateTime(day.year, day.month),
      DateTime(day.year, day.month + 1),
    ),
    PeriodKind.year => Period._(
      kind,
      DateTime(day.year),
      DateTime(day.year + 1),
    ),
    PeriodKind.all => Period._(kind, DateTime(1970), DateTime(9999)),
  };

  final PeriodKind kind;
  final DateTime start;

  /// Premier instant après la période.
  final DateTime end;

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);

  Period get previous =>
      Period.of(kind, DateTime(start.year, start.month, start.day - 1));
  Period get next => Period.of(kind, end);

  String label(DateTime now) => switch (kind) {
    PeriodKind.week when contains(now) => 'Cette semaine',
    PeriodKind.week =>
      'Semaine du ${dateLabel(start, year: start.year != now.year)}',
    PeriodKind.month => capital('${months[start.month - 1]} ${start.year}'),
    PeriodKind.year => '${start.year}',
    PeriodKind.all => 'Depuis le début',
  };
}

/// Morceaux où chercher l'image d'un artiste : son album le plus écouté
/// d'abord, puis ses autres albums, puis ses morceaux sans album.
List<Song> coverSongs(
  SongGroup artist,
  List<SongGroup> albums,
  Iterable<Play> plays,
) {
  final own = {for (final s in artist.songs) s.id};
  final times = <String, Duration>{};
  for (final p in plays) {
    if (!own.contains(p.song.id)) continue;
    times[p.song.id] = (times[p.song.id] ?? Duration.zero) + p.listened;
  }
  Duration timeOf(SongGroup album) => album.songs.fold(
    Duration.zero,
    (sum, s) => sum + (times[s.id] ?? Duration.zero),
  );
  // À égalité, l'ordre de la page est gardé.
  final sorted = [...albumsWith(artist, albums).indexed]..sort((a, b) {
    final byTime = timeOf(b.$2).compareTo(timeOf(a.$2));
    return byTime != 0 ? byTime : a.$1 - b.$1;
  });
  final seen = <String>{};
  return [
    for (final (_, album) in sorted) ...album.songs,
    ...artist.songs,
    if (artist.songs.isEmpty) ...artist.guestSongs,
  ].where((s) => seen.add(s.id)).toList();
}

Duration totalOf(Iterable<Play> plays) =>
    plays.fold(Duration.zero, (sum, p) => sum + p.listened);

/// Barres du temps d'écoute : par jour, par semaine du mois, par mois ou par
/// année.
List<({String label, String name, Duration time})> barsOf(
  List<Play> plays,
  Period period,
) {
  List<({String label, String name, Duration time})> bars(
    Iterable<(String, String)> labels,
    int Function(DateTime) place,
  ) {
    final all = [...labels];
    final times = List.filled(all.length, Duration.zero);
    for (final p in plays) {
      times[place(p.start)] += p.listened;
    }
    return [
      for (final (i, (label, name)) in all.indexed)
        (label: label, name: name, time: times[i]),
    ];
  }

  Iterable<(String, String)> twelve() =>
      months.map((m) => (m[0].toUpperCase(), m));
  switch (period.kind) {
    case PeriodKind.week:
      return bars(
        weekdays.map((d) => (d[0].toUpperCase(), d)),
        (d) => d.weekday - 1,
      );
    case PeriodKind.month:
      final last = DateTime(period.start.year, period.start.month + 1, 0).day;
      return bars([
        for (var d = 1; d <= last; d += 7)
          ('$d', 'du $d au ${min(d + 6, last)}'),
      ], (d) => (d.day - 1) ~/ 7);
    case PeriodKind.year:
      return bars(twelve(), (d) => d.month - 1);
    case PeriodKind.all:
      final years = plays.map((p) => p.start.year);
      if (years.isEmpty) return const [];
      final first = years.reduce(min);
      final last = years.reduce(max);
      if (first == last) return bars(twelve(), (d) => d.month - 1);
      return bars([
        for (var y = first; y <= last; y++) ('$y', '$y'),
      ], (d) => d.year - first);
  }
}

/// Où ranger un morceau dans un classement ; `null` s'il n'y a pas sa place
/// (artiste, album ou style inconnu).
typedef Shelf = ({String id, String title, String subtitle});

class Ranked {
  Ranked(this.shelf, this.song);

  final Shelf shelf;

  /// Son morceau le plus écouté, pour la pochette.
  Song song;
  Duration time = Duration.zero;
  int count = 0;

  /// Places gagnées depuis la période d'avant ; `null` si absent alors.
  int? move;

  String get id => shelf.id;
  String get title => shelf.title;
}

/// Classement par temps ou par nombre d'écoutes. [before] donne les places
/// gagnées ou perdues.
List<Ranked> rank(
  Iterable<Play> plays,
  Shelf? Function(Song) shelfOf, {
  required bool byTime,
  Iterable<Play> before = const [],
}) => rankAll(
  plays,
  (s) => [if (shelfOf(s) case final shelf?) shelf],
  byTime: byTime,
  before: before,
);

/// Comme [rank], pour un morceau rangé à plusieurs endroits (ses styles) :
/// l'écoute compte en entier dans chacun.
List<Ranked> rankAll(
  Iterable<Play> plays,
  Iterable<Shelf> Function(Song) shelvesOf, {
  required bool byTime,
  Iterable<Play> before = const [],
}) {
  final found = <String, Ranked>{};
  final songs = <String, Map<String, int>>{};
  for (final p in plays) {
    for (final shelf in shelvesOf(p.song)) {
      final r = found[shelf.id] ??= Ranked(shelf, p.song);
      r.time += p.listened;
      r.count++;
      final counts = songs[shelf.id] ??= {};
      final n = counts[p.song.id] = (counts[p.song.id] ?? 0) + 1;
      if (n > (counts[r.song.id] ?? 0)) r.song = p.song;
    }
  }
  final sorted = [...found.values]..sort((a, b) {
    final time = b.time.compareTo(a.time);
    final count = b.count - a.count;
    final (first, second) = byTime ? (time, count) : (count, time);
    if (first != 0) return first;
    return second != 0 ? second : a.title.compareTo(b.title);
  });
  if (before.isNotEmpty) {
    final places = {
      for (final (i, r) in rankAll(before, shelvesOf, byTime: byTime).indexed)
        r.id: i,
    };
    for (final (i, r) in sorted.indexed) {
      if (places[r.id] case final old?) r.move = old - i;
    }
  }
  return sorted;
}

/// Morceaux entendus pour la première fois pendant la période ; `null` tant
/// qu'il n'y a rien avant pour comparer.
int? discoveries(List<Play> plays, Period period) {
  if (plays.isEmpty || !plays.first.start.isBefore(period.start)) return null;
  final known = <String>{};
  var found = 0;
  for (final p in plays) {
    if (known.add(p.song.id) && period.contains(p.start)) found++;
  }
  return found;
}

/// Temps d'écoute par jour (lundi d'abord) et par tranche de deux heures.
List<List<Duration>> heatOf(Iterable<Play> plays) {
  final heat = List.generate(7, (_) => List.filled(12, Duration.zero));
  for (final p in plays) {
    heat[p.start.weekday - 1][p.start.hour ~/ 2] += p.listened;
  }
  return heat;
}

/// « le vendredi soir » : jour et moment les plus écoutés.
String? favoriteMoment(Iterable<Play> plays) {
  final times = <String, Duration>{};
  for (final p in plays) {
    // Après minuit, on est encore dans la nuit de la veille.
    final h = p.start.hour;
    final day = weekdays[(p.start.weekday - 1 + (h < 5 ? 6 : 0)) % 7];
    final part = switch (h) {
      < 5 => 'dans la nuit de $day',
      < 12 => 'le $day matin',
      < 18 => 'le $day après-midi',
      _ => 'le $day soir',
    };
    times[part] = (times[part] ?? Duration.zero) + p.listened;
  }
  if (times.isEmpty) return null;
  return times.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

/// Jours d'écoute d'affilée : en cours, et le record.
({int current, int record}) streaks(Iterable<Play> plays, DateTime now) {
  final days = {for (final p in plays) dayOf(p.start)};
  int upTo(DateTime day) {
    var n = 0;
    while (days.contains(DateTime(day.year, day.month, day.day - n))) {
      n++;
    }
    return n;
  }

  final today = dayOf(now);
  // Rien encore aujourd'hui : la série d'hier tient toujours.
  final last =
      days.contains(today)
          ? today
          : DateTime(today.year, today.month, today.day - 1);
  var record = 0;
  for (final day in days) {
    // Seulement les fins de série, pour ne pas tout recompter.
    if (!days.contains(DateTime(day.year, day.month, day.day + 1))) {
      record = max(record, upTo(day));
    }
  }
  return (current: upTo(last), record: record);
}

/// Morceau relancé le plus de fois de suite.
({Song song, int times, DateTime day})? mostLooped(List<Play> plays) {
  ({Song song, int times, DateTime day})? best;
  var n = 0;
  for (final (i, p) in plays.indexed) {
    n = i > 0 && plays[i - 1].song.id == p.song.id ? n + 1 : 1;
    if (n >= 3 && n > (best?.times ?? 0)) {
      best = (song: p.song, times: n, day: p.start);
    }
  }
  return best;
}

/// Morceau le plus souvent coupé avant de compter.
({Song song, int times})? mostSkipped(Iterable<Play> skipped) {
  final counts = <String, ({Song song, int times})>{};
  for (final p in skipped) {
    counts[p.song.id] = (
      song: p.song,
      times: (counts[p.song.id]?.times ?? 0) + 1,
    );
  }
  if (counts.isEmpty) return null;
  final best = counts.values.reduce((a, b) => b.times > a.times ? b : a);
  return best.times < 2 ? null : best;
}

/// Morceau réécouté après la plus longue absence, deux mois au moins.
({Song song, int days})? comeback(List<Play> plays) {
  final last = <String, DateTime>{};
  ({Song song, int days})? best;
  for (final p in plays) {
    if (last[p.song.id] case final before?) {
      final days = p.start.difference(before).inDays;
      if (days >= 60 && days > (best?.days ?? 0)) {
        best = (song: p.song, days: days);
      }
    }
    last[p.song.id] = p.start;
  }
  return best;
}

/// Écoutes entre minuit et 5 h.
Iterable<Play> atNight(Iterable<Play> plays) =>
    plays.where((p) => p.start.hour < 5);

/// Temps par mois sur les 12 derniers mois, le mois en cours à la fin.
List<Duration> lastYear(Iterable<Play> plays, DateTime now) {
  final times = List.filled(12, Duration.zero);
  for (final p in plays) {
    final ago = (now.year - p.start.year) * 12 + now.month - p.start.month;
    if (ago >= 0 && ago < 12) times[11 - ago] += p.listened;
  }
  return times;
}

/// Jour où tu as le plus écouté.
({DateTime day, Duration time})? biggestDay(Iterable<Play> plays) {
  final days = <DateTime, Duration>{};
  for (final p in plays) {
    final day = dayOf(p.start);
    days[day] = (days[day] ?? Duration.zero) + p.listened;
  }
  if (days.isEmpty) return null;
  final best = days.entries.reduce((a, b) => b.value > a.value ? b : a);
  return (day: best.key, time: best.value);
}

bool _follows(Play before, Play next) =>
    next.start.difference(before.start.add(before.listened)) <
    const Duration(minutes: 10);

/// Plus longue écoute sans pause de dix minutes, une heure au moins.
({DateTime start, Duration time, int songs})? longestSession(List<Play> plays) {
  ({DateTime start, Duration time, int songs})? best;
  var first = 0;
  var time = Duration.zero;
  for (final (i, p) in plays.indexed) {
    if (i > 0 && !_follows(plays[i - 1], p)) {
      first = i;
      time = Duration.zero;
    }
    time += p.listened;
    if (time >= const Duration(hours: 1) &&
        time > (best?.time ?? Duration.zero)) {
      best = (start: plays[first].start, time: time, songs: i - first + 1);
    }
  }
  return best;
}

/// Plus grand nombre de styles dans une journée, quatre au moins.
({DateTime day, int styles})? mostVariedDay(
  Iterable<Play> plays,
  Iterable<Shelf> Function(Song) stylesOf,
) {
  final days = <DateTime, Set<String>>{};
  for (final p in plays) {
    (days[dayOf(p.start)] ??= {}).addAll(stylesOf(p.song).map((s) => s.id));
  }
  if (days.isEmpty) return null;
  final best = days.entries.reduce(
    (a, b) => b.value.length > a.value.length ? b : a,
  );
  return best.value.length < 4
      ? null
      : (day: best.key, styles: best.value.length);
}

/// Morceau le plus écouté dans la semaine de sa découverte, cinq fois au
/// moins. La première semaine du journal ne dit pas ce qui est nouveau.
({Song song, int times})? crush(List<Play> plays) {
  if (plays.isEmpty) return null;
  const week = Duration(days: 7);
  final from = plays.first.start.add(week);
  final first = <String, DateTime>{};
  final counts = <String, int>{};
  ({Song song, int times})? best;
  for (final p in plays) {
    final id = p.song.id;
    final found = first[id] ??= p.start;
    if (found.isBefore(from) || p.start.difference(found) >= week) continue;
    final n = counts[id] = (counts[id] ?? 0) + 1;
    if (n >= 5 && n > (best?.times ?? 0)) best = (song: p.song, times: n);
  }
  return best;
}

/// Morceau écouté le plus de jours différents, cinq au moins.
({Song song, int days})? mostFaithful(Iterable<Play> plays) {
  final days = <String, Set<DateTime>>{};
  ({Song song, int days})? best;
  for (final p in plays) {
    final n = ((days[p.song.id] ??= {})..add(dayOf(p.start))).length;
    if (n >= 5 && n > (best?.days ?? 0)) best = (song: p.song, days: n);
  }
  return best;
}

/// Morceau aimé (cinq écoutes) que tu n'as plus lancé depuis deux mois.
({Song song, int times, int days})? forgotten(
  Iterable<Play> plays,
  DateTime now,
) {
  final counts = <String, int>{};
  final last = <String, Play>{};
  for (final p in plays) {
    counts[p.song.id] = (counts[p.song.id] ?? 0) + 1;
    last[p.song.id] = p;
  }
  ({Song song, int times, int days})? best;
  for (final p in last.values) {
    final n = counts[p.song.id]!;
    final days = now.difference(p.start).inDays;
    if (n >= 5 && days >= 60 && n > (best?.times ?? 0)) {
      best = (song: p.song, times: n, days: days);
    }
  }
  return best;
}

/// Deux morceaux qui se suivent le plus souvent, trois fois au moins.
({Song first, Song second, int times})? inseparable(List<Play> plays) {
  final counts = <(String, String), int>{};
  ({Song first, Song second, int times})? best;
  for (var i = 1; i < plays.length; i++) {
    final (a, b) = (plays[i - 1], plays[i]);
    if (a.song.id == b.song.id || !_follows(a, b)) continue;
    final key = (a.song.id, b.song.id);
    final n = counts[key] = (counts[key] ?? 0) + 1;
    if (n >= 3 && n > (best?.times ?? 0)) {
      best = (first: a.song, second: b.song, times: n);
    }
  }
  return best;
}

/// Plus long morceau écouté presque en entier, sept minutes au moins.
Song? longestHeard(Iterable<Play> plays) {
  Song? best;
  for (final p in plays) {
    final song = p.song;
    if (song.duration >= const Duration(minutes: 7) &&
        p.listened * 100 >= song.duration * 95 &&
        song.duration > (best?.duration ?? Duration.zero)) {
      best = song;
    }
  }
  return best;
}

/// Morceau le plus ancien, d'après l'année du fichier.
Song? oldestHeard(Iterable<Play> plays) {
  Song? best;
  for (final p in plays) {
    final year = p.song.year;
    if (year > 0 && (best == null || year < best.year)) best = p.song;
  }
  return best;
}

/// Décennie la plus écoutée, et sa part parmi les morceaux datés.
({int decade, int percent})? favoriteDecade(Iterable<Play> plays) {
  final times = <int, int>{};
  for (final p in plays) {
    if (p.song.year <= 0) continue;
    final decade = p.song.year ~/ 10 * 10;
    times[decade] = (times[decade] ?? 0) + p.listened.inSeconds;
  }
  final total = times.values.fold(0, (a, b) => a + b);
  // Tout dans la même décennie n'apprend rien.
  if (times.length < 2 || total == 0) return null;
  final best = times.entries.reduce((a, b) => b.value > a.value ? b : a);
  return (decade: best.key, percent: (best.value * 100 / total).round());
}

/// Écoutes du matin, de 5 h à 9 h.
Iterable<Play> atDawn(Iterable<Play> plays) =>
    plays.where((p) => p.start.hour >= 5 && p.start.hour < 9);

/// Artiste réservé au week-end : cinq écoutes, dont les trois quarts le samedi
/// ou le dimanche.
Ranked? weekendArtist(
  Iterable<Play> plays,
  Iterable<Shelf> Function(Song) artistsOf,
) {
  final all = {
    for (final r in rankAll(plays, artistsOf, byTime: false)) r.id: r.count,
  };
  return rankAll(
    plays.where((p) => p.start.weekday > 5),
    artistsOf,
    byTime: false,
  ).where((r) => r.count >= 5 && r.count * 4 >= all[r.id]! * 3).firstOrNull;
}

/// Artiste dont tu n'écoutes qu'un morceau alors que tu en as au moins trois
/// ([owned] : nombre de morceaux par artiste).
({Ranked artist, int owned})? oneSongArtist(
  Iterable<Play> plays,
  Iterable<Shelf> Function(Song) artistsOf,
  Map<String, int> owned,
) {
  final songs = <String, Set<String>>{};
  for (final p in plays) {
    for (final a in artistsOf(p.song)) {
      (songs[a.id] ??= {}).add(p.song.id);
    }
  }
  final found =
      rankAll(plays, artistsOf, byTime: false)
          .where(
            (r) =>
                r.count >= 5 &&
                songs[r.id]!.length == 1 &&
                (owned[r.id] ?? 0) >= 3,
          )
          .firstOrNull;
  return found == null ? null : (artist: found, owned: owned[found.id]!);
}
