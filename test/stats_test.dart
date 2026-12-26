import 'package:flutter_test/flutter_test.dart';
import 'package:jtmp3/core/song.dart';
import 'package:jtmp3/core/stats.dart';

Song song(String id, {String artist = '', int seconds = 180}) => Song(
  id: id,
  title: id,
  artist: artist,
  uri: id,
  addedAt: DateTime(2026),
  duration: Duration(seconds: seconds),
);

Play play(Song s, DateTime at, [int seconds = 180]) =>
    Play(s, at, Duration(seconds: seconds));

void main() {
  final a = song('a', artist: 'Nora');
  final b = song('b', artist: 'Quais');
  final c = song('c', artist: 'Quais');

  test('une écoute compte à 30 secondes, ou à la moitié si court', () {
    expect(play(a, DateTime(2026), 29).counted, isFalse);
    expect(play(a, DateTime(2026), 30).counted, isTrue);
    final short = song('court', seconds: 40);
    expect(play(short, DateTime(2026), 19).counted, isFalse);
    expect(play(short, DateTime(2026), 20).counted, isTrue);
  });

  test('périodes du calendrier', () {
    final day = DateTime(2026, 12, 25);
    final week = Period.of(PeriodKind.week, day);
    expect(week.start, DateTime(2026, 12, 21));
    expect(week.contains(DateTime(2026, 12, 27, 23, 59)), isTrue);
    expect(week.contains(DateTime(2026, 12, 28)), isFalse);
    expect(week.next.start, DateTime(2026, 12, 28));
    final january = Period.of(PeriodKind.month, DateTime(2026, 1, 31));
    expect(january.previous.label(day), 'Décembre 2025');
    expect(january.next.label(day), 'Février 2026');
    expect(Period.of(PeriodKind.year, day).previous.label(day), '2025');
  });

  test('barres : semaine, bouts de mois, années', () {
    final day = DateTime(2026, 12, 25);
    final plays = [
      play(a, DateTime(2026, 12, 21, 9)),
      play(a, DateTime(2026, 12, 25, 9)),
    ];
    final week = barsOf(plays, Period.of(PeriodKind.week, day));
    expect([for (final x in week) x.time.inMinutes], [3, 0, 0, 0, 3, 0, 0]);
    final month = barsOf(plays, Period.of(PeriodKind.month, day));
    expect([for (final x in month) x.name].last, 'du 29 au 31');
    expect([for (final x in month) x.time.inMinutes], [0, 0, 3, 3, 0]);
    final february = barsOf([], Period.of(PeriodKind.month, DateTime(2026, 2)));
    expect(february.length, 4);
    final all = Period.of(PeriodKind.all, day);
    expect(barsOf(plays, all).length, 12);
    final years = barsOf([play(a, DateTime(2024)), ...plays], all);
    expect([for (final x in years) x.label], ['2024', '2025', '2026']);
  });

  test('classement par temps ou par écoutes, avec les places gagnées', () {
    Shelf shelf(Song s) => (id: s.artist, title: s.artist, subtitle: '');
    final day = DateTime(2026, 12, 25);
    final plays = [
      play(a, day, 170),
      play(b, day, 60),
      play(c, day, 40),
      play(c, day, 40),
    ];
    final time = rank(plays, shelf, byTime: true, before: [play(b, day)]);
    expect([for (final r in time) r.title], ['Nora', 'Quais']);
    expect([for (final r in time) r.move], [null, -1]);
    final count = rank(plays, shelf, byTime: false);
    expect(count.first.title, 'Quais');
    expect(count.first.count, 3);
    expect(count.first.song.id, 'c');
  });

  test('découvertes : seulement avec un passé pour comparer', () {
    final december = Period.of(PeriodKind.month, DateTime(2026, 12));
    final plays = [
      play(a, DateTime(2026, 12, 2)),
      play(b, DateTime(2026, 12, 3)),
    ];
    expect(discoveries(plays, december), isNull);
    expect(discoveries([play(a, DateTime(2026, 11)), ...plays], december), 1);
  });

  test("jours d'affilée, même si rien encore aujourd'hui", () {
    final plays = [
      for (final d in [1, 2, 3, 4, 10, 11]) play(a, DateTime(2026, 12, d, 20)),
    ];
    final eve = streaks(plays, DateTime(2026, 12, 12, 8));
    expect((eve.current, eve.record), (2, 4));
    expect(streaks(plays, DateTime(2026, 12, 13)).current, 0);
  });

  test('moment préféré : après minuit, la nuit de la veille', () {
    expect(
      favoriteMoment([play(a, DateTime(2026, 12, 26, 1))]),
      'dans la nuit de vendredi',
    );
    expect(
      favoriteMoment([play(a, DateTime(2026, 12, 25, 21))]),
      'le vendredi soir',
    );
  });

  test('curiosités', () {
    final day = DateTime(2026, 12, 25);
    final plays = [
      play(a, DateTime(2026, 8)),
      for (var i = 0; i < 4; i++) play(b, day.add(Duration(hours: i))),
      play(a, day.add(const Duration(hours: 5))),
    ];
    expect(mostLooped(plays)?.times, 4);
    expect(mostLooped(plays.take(3).toList()), isNull);
    expect(comeback(plays)?.song.id, 'a');
    expect(mostSkipped([play(c, day, 5)]), isNull);
    expect(mostSkipped([play(c, day, 5), play(c, day, 5)])?.times, 2);
  });

  test('curiosités : journées et séances', () {
    final day = DateTime(2026, 12, 20, 14);
    final plays = [
      play(a, day),
      // Une séance de 25 morceaux de trois minutes.
      for (var i = 0; i < 25; i++)
        play(b, DateTime(2026, 12, 21, 20, i * 3 + (i > 10 ? 5 : 0))),
      // Après une vraie pause.
      play(c, DateTime(2026, 12, 21, 23)),
    ];
    expect(biggestDay(plays)?.day, DateTime(2026, 12, 21));
    expect(biggestDay(plays)?.time.inMinutes, 78);
    final session = longestSession(plays)!;
    expect((session.songs, session.time.inMinutes), (25, 75));
    expect(longestSession(plays.take(5).toList()), isNull);
    Iterable<Shelf> letters(Song s) => [
      for (final l in s.id.split('')) (id: l, title: l, subtitle: ''),
    ];
    expect(mostVariedDay([play(song('rock'), day)], letters)?.styles, 4);
    expect(mostVariedDay(plays, letters), isNull);
  });

  test('curiosités : coup de foudre, fidèle, oublié, inséparables', () {
    final start = DateTime(2026, 9);
    DateTime at(int day, [int minute = 0]) =>
        DateTime(2026, 9, 1 + day, 12, minute);
    final plays = [
      // Écouté dès le début : peut-être connu depuis longtemps.
      for (var i = 0; i < 6; i++) play(a, start.add(Duration(hours: i))),
      for (var i = 0; i < 5; i++) ...[
        play(b, at(20 + i)),
        play(c, at(20 + i, 3)),
      ],
    ];
    expect(crush(plays)?.song.id, 'b');
    expect(crush(plays.take(10).toList()), isNull);
    expect(mostFaithful(plays)?.days, 5);
    final pair = inseparable(plays)!;
    expect((pair.first.id, pair.second.id, pair.times), ('b', 'c', 5));
    expect(forgotten(plays, DateTime(2026, 9, 28)), isNull);
    final lost = forgotten(plays, DateTime(2026, 12, 25))!;
    expect((lost.song.id, lost.times), ('a', 6));
  });

  test('curiosités : années, durée, artistes', () {
    Song dated(String id, int year, {int seconds = 180}) => Song(
      id: id,
      title: id,
      artist: 'Nora',
      year: year,
      uri: id,
      addedAt: DateTime(2026),
      duration: Duration(seconds: seconds),
    );
    final day = DateTime(2026, 12, 25, 7);
    final old = dated('vieux', 1979);
    final long = dated('long', 1994, seconds: 600);
    final plays = [
      play(old, day),
      play(long, day, 590),
      play(dated('sans date', 0), day),
    ];
    expect(oldestHeard(plays)?.id, 'vieux');
    expect(longestHeard(plays)?.id, 'long');
    expect(longestHeard([play(long, day, 300)]), isNull);
    expect(favoriteDecade(plays), (decade: 1990, percent: 77));
    expect(favoriteDecade([play(old, day)]), isNull);
    expect(atDawn(plays).length, 3);

    Iterable<Shelf> artists(Song s) => [
      (id: s.artist, title: s.artist, subtitle: ''),
    ];
    final weekend = [
      for (var i = 0; i < 5; i++) play(a, DateTime(2026, 12, 26, 10 + i)),
      play(a, day),
      for (var i = 0; i < 9; i++) play(b, DateTime(2026, 12, 23, i)),
    ];
    expect(weekendArtist(weekend, artists)?.title, 'Nora');
    final single = oneSongArtist(weekend, artists, {'Nora': 4, 'Quais': 2})!;
    expect((single.artist.title, single.owned), ('Nora', 4));
  });

  test('courbe des 12 derniers mois', () {
    final year = lastYear([
      play(a, DateTime(2026, 12, 3)),
      play(a, DateTime(2026, 1, 3)),
      play(a, DateTime(2025, 12, 3)),
    ], DateTime(2026, 12, 25));
    expect(year.first, const Duration(minutes: 3));
    expect(year.last, const Duration(minutes: 3));
    expect(year.where((d) => d > Duration.zero).length, 2);
  });

  test('durées et nombres lisibles', () {
    expect(longTime(const Duration(minutes: 45)), '45 min');
    expect(longTime(const Duration(minutes: 725)), '12 h 05');
    expect(longTime(const Duration(hours: 1104)), '1\u00a0104 h');
    expect(playCount(1), '1 écoute');
    expect(dateLabel(DateTime(2026, 3), year: true), '1er mars 2026');
  });
}
