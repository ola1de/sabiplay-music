import 'models.dart';

enum StatsRange { week, month, year, allTime }

extension StatsRangeX on StatsRange {
  String get label => switch (this) {
        StatsRange.week => 'This week',
        StatsRange.month => 'This month',
        StatsRange.year => 'This year',
        StatsRange.allTime => 'All time',
      };
  int get sinceMs {
    final now = DateTime.now();
    return switch (this) {
      StatsRange.week =>
        now.subtract(const Duration(days: 7)).millisecondsSinceEpoch,
      StatsRange.month => DateTime(now.year, now.month).millisecondsSinceEpoch,
      StatsRange.year => DateTime(now.year).millisecondsSinceEpoch,
      StatsRange.allTime => 0,
    };
  }
}

class Ranked {
  final String key, title, subtitle;
  final int plays, seconds;
  const Ranked(this.key, this.title, this.subtitle, this.plays, this.seconds);
}

class StatsSummary {
  final int totalPlays, totalSeconds, skips, uniqueTracks, uniqueArtists;
  final List<Ranked> topSongs, topArtists, topAlbums, topGenres;
  final int streakDays;
  final int peakHour; // 0-23, -1 if none
  final List<int> hourBuckets; // seconds per hour
  const StatsSummary(this.totalPlays, this.totalSeconds, this.skips,
      this.uniqueTracks, this.uniqueArtists, this.topSongs, this.topArtists,
      this.topAlbums, this.topGenres, this.streakDays, this.peakHour,
      this.hourBuckets);
  bool get isEmpty => totalPlays == 0;
  int get totalMinutes => totalSeconds ~/ 60;
}

List<Ranked> _rank(List<PlayEvent> events, String Function(PlayEvent) key,
    String Function(PlayEvent) title, String Function(PlayEvent) sub) {
  final map = <String, ({int plays, int sec, PlayEvent e})>{};
  for (final e in events) {
    final k = key(e);
    if (k.isEmpty) continue;
    final cur = map[k];
    map[k] = (
      plays: (cur?.plays ?? 0) + 1,
      sec: (cur?.sec ?? 0) + e.listenedSec,
      e: cur?.e ?? e
    );
  }
  final list = map.entries
      .map((en) => Ranked(en.key, title(en.value.e), sub(en.value.e),
          en.value.plays, en.value.sec))
      .toList()
    ..sort((a, b) => b.plays != a.plays
        ? b.plays.compareTo(a.plays)
        : b.seconds.compareTo(a.seconds));
  return list;
}

StatsSummary summarize(List<PlayEvent> all, StatsRange range) {
  final since = range.sinceMs;
  final events = all.where((e) => e.ts >= since && e.listenedSec >= 5).toList();
  final hours = List<int>.filled(24, 0);
  for (final e in events) {
    hours[DateTime.fromMillisecondsSinceEpoch(e.ts).hour] += e.listenedSec;
  }
  var peak = -1, peakVal = 0;
  for (var i = 0; i < 24; i++) {
    if (hours[i] > peakVal) { peakVal = hours[i]; peak = i; }
  }
  // Streak: consecutive days with listening ending today or yesterday.
  final days = events
      .map((e) {
        final d = DateTime.fromMillisecondsSinceEpoch(e.ts);
        return DateTime(d.year, d.month, d.day);
      })
      .toSet();
  var streak = 0;
  var cursor = DateTime.now();
  cursor = DateTime(cursor.year, cursor.month, cursor.day);
  if (!days.contains(cursor)) cursor = cursor.subtract(const Duration(days: 1));
  while (days.contains(cursor)) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return StatsSummary(
    events.length,
    events.fold(0, (a, e) => a + e.listenedSec),
    events.where((e) => e.skipped).length,
    events.map((e) => e.trackId).toSet().length,
    events.map((e) => e.artist).toSet().length,
    _rank(events, (e) => e.trackId, (e) => e.title, (e) => e.artist),
    _rank(events, (e) => e.artist, (e) => e.artist, (e) => 'Artist'),
    _rank(events, (e) => '${e.album}|${e.artist}', (e) => e.album, (e) => e.artist),
    _rank(events.where((e) => e.genre.isNotEmpty).toList(), (e) => e.genre,
        (e) => e.genre, (e) => 'Genre'),
    streak,
    peak,
    hours,
  );
}
