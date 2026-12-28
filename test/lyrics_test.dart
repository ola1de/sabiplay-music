import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabiplay_music/local/lyrics.dart';
import 'package:sabiplay_music/local/models.dart';
import 'package:sabiplay_music/local/player.dart';
import 'package:sabiplay_music/local/player_screen.dart';
import 'package:sabiplay_music/local/store.dart';

// Fixtures shaped like live LRCLIB responses (verified 2026-12-28 for
// Olamide/Ayra Starr/Wizkid/Burna Boy), with placeholder lyric text.
Map<String, dynamic> cand(String title, String artist, String album,
        double duration,
        {bool synced = true, int id = 1}) =>
    {
      'id': id,
      'trackName': title,
      'artistName': artist,
      'albumName': album,
      'duration': duration,
      'instrumental': false,
      'syncedLyrics':
          synced ? '[00:01.00]First placeholder line\n[00:05.00]Second line' : null,
      'plainLyrics': 'First placeholder line\nSecond line',
    };

final catalog = [
  cand('Infinity', 'Olamide', 'Carpe Diem', 172, id: 11),
  cand('Infinity', 'Infinity Ink', 'Infinity', 308, id: 12),
  cand('Elohim', 'Olamide', 'Time and Space', 207, id: 13),
  cand('Rush', 'Ayra Starr', '19 & Dangerous', 185, id: 14),
  cand('Essence', 'Wizkid', 'Made in Lagos', 263, id: 15),
  cand('Last Last', 'Burna Boy', 'Love, Damini', 172, id: 16),
];

/// Mock LRCLIB: /api/get exact-ish (404 on album/duration mismatch like the
/// real service), /api/search by track+artist or q.
http.Client mockLrclib({bool offline = false}) => MockClient((req) async {
      if (offline) throw http.ClientException('offline');
      final q = req.url.queryParameters;
      if (req.url.path == '/api/get') {
        for (final c in catalog) {
          final albumOk = q['album_name'] == null ||
              cleanName(q['album_name']!) ==
                  cleanName(c['albumName'] as String);
          final durOk = q['duration'] == null ||
              ((c['duration'] as double) - double.parse(q['duration']!))
                      .abs() <=
                  2;
          if (cleanName(q['track_name'] ?? '') ==
                  cleanName(c['trackName'] as String) &&
              cleanName(q['artist_name'] ?? '') ==
                  cleanName(c['artistName'] as String) &&
              albumOk &&
              durOk) {
            return http.Response(jsonEncode(c), 200);
          }
        }
        return http.Response('{"message":"not found"}', 404);
      }
      if (req.url.path == '/api/search') {
        final track = cleanName(q['track_name'] ?? '');
        final artist = cleanName(q['artist_name'] ?? '');
        final free = cleanName(q['q'] ?? '');
        final hits = catalog.where((c) {
          final ct = cleanName(c['trackName'] as String);
          final ca = cleanName(c['artistName'] as String);
          if (free.isNotEmpty) {
            return free.contains(ct) || ct.contains(free);
          }
          if (track.isNotEmpty && artist.isNotEmpty) {
            return ct == track && ca == artist;
          }
          return ct == track;
        }).toList();
        return http.Response(jsonEncode(hits), 200);
      }
      return http.Response('{}', 404);
    });

Track tr(String title, String artist,
        {String album = 'Unknown album',
        int durationMs = 0,
        String? path}) =>
    Track(
        id: path ?? '/music/$title.mp3',
        path: path ?? '/music/$title.mp3',
        title: title,
        artist: artist,
        album: album,
        durationMs: durationMs);

void main() {
  group('cleaning + identity parsing', () {
    test('strips official audio / feat / prod / site junk', () {
      expect(cleanTitle('Infinity (Official Audio)'), 'Infinity');
      expect(cleanTitle('Infinity [Official Video] feat. Omah Lay'),
          'Infinity');
      expect(cleanTitle('Rush Official Audio'), 'Rush');
      expect(cleanTitle('Essence (prod. by P2J)'), 'Essence');
      expect(cleanTitle('Elohim | JustNaija.com'), 'Elohim');
      expect(cleanTitle('01. Last Last'), 'Last Last');
      expect(cleanArtist('Olamide feat. Omah Lay'), 'Olamide');
      expect(isUnknownArtist('Unknown artist'), isTrue);
      expect(isUnknownAlbum('Unknown album'), isTrue);
    });

    test('filename identity: Artist - Title (Official Audio)', () {
      final ids = lyricsIdentities(tr('Olamide - Infinity (Official Audio)',
          'Unknown artist',
          path: '/music/Olamide - Infinity (Official Audio).mp3'));
      expect(ids.first.title, 'Infinity');
      expect(ids.first.artist, 'Olamide');
    });

    test('filename identity when tags missing entirely', () {
      final ids = lyricsIdentities(tr('Ayra_Starr_-_Rush', 'Unknown artist',
          path: '/music/Ayra Starr - Rush.mp3'));
      expect(
          ids.any((i) => i.title == 'Rush' && i.artist == 'Ayra Starr'),
          isTrue);
    });
  });

  group('LRCLIB cascade (mocked live-shaped API)', () {
    test('clean metadata exact match', () async {
      final res = await fetchLrclib(
          tr('Infinity', 'Olamide', album: 'Carpe Diem', durationMs: 171000),
          client: mockLrclib());
      expect(res?.synced, isTrue);
    });

    test('dirty title + unknown album + duration off by 6s still matches',
        () async {
      final res = await fetchLrclib(
          tr('Infinity (Official Audio) feat. Omah Lay', 'Olamide',
              durationMs: 178000),
          client: mockLrclib());
      expect(res?.synced, isTrue);
    });

    test('filename-only identity matches Rush', () async {
      final res = await fetchLrclib(
          tr('Ayra Starr - Rush (Official Video)', 'Unknown artist',
              path: '/music/Ayra Starr - Rush (Official Video).mp3',
              durationMs: 186000),
          client: mockLrclib());
      expect(res?.synced, isTrue);
    });

    test('unknown artist, title-only + duration picks Olamide not Ink',
        () async {
      final res = await fetchLrclib(
          tr('Infinity', 'Unknown artist',
              path: '/music/Infinity.mp3', durationMs: 172000),
          client: mockLrclib());
      expect(res?.synced, isTrue);
      expect(res!.lines.first.text, contains('placeholder'));
    });

    test('unknown artist + no duration refuses to guess', () async {
      final out = await fetchLrclibOutcome(
          tr('Infinity', 'Unknown artist', path: '/music/Infinity.mp3'),
          client: mockLrclib());
      expect(out.result, isNull);
      expect(out.networkError, isFalse);
    });

    test('genuine not-found is not a network error', () async {
      final out = await fetchLrclibOutcome(
          tr('Zqxwv Nonexistent', 'Nobody Real', durationMs: 100000),
          client: mockLrclib());
      expect(out.result, isNull);
      expect(out.networkError, isFalse);
    });

    test('offline is flagged so not-found is never cached', () async {
      final out = await fetchLrclibOutcome(
          tr('Infinity', 'Olamide', durationMs: 172000),
          client: mockLrclib(offline: true));
      expect(out.result, isNull);
      expect(out.networkError, isTrue);
    });

    test('scoring prefers right artist + duration', () {
      final t = tr('Infinity', 'Olamide', durationMs: 172000);
      final ids = lyricsIdentities(t);
      final right = scoreLrclibCandidate(catalog[0], t, ids);
      final wrong = scoreLrclibCandidate(catalog[1], t, ids);
      expect(right, greaterThan(wrong + 40));
    });
  });

  group('not-found expiry', () {
    test('fresh missing blocks, expired / identity-changed retries', () {
      final store = AppStore();
      final t = tr('Infinity', 'Olamide', durationMs: 172000);
      final now = DateTime.now().millisecondsSinceEpoch;
      store.lyricsMissing[t.id] =
          '$now|${cleanName(t.title)}|${cleanName(t.artist)}|172';
      expect(store.lyricsMissingFresh(t), isTrue);
      store.lyricsMissing[t.id] =
          '${now - const Duration(days: 8).inMilliseconds}|${cleanName(t.title)}|${cleanName(t.artist)}|172';
      expect(store.lyricsMissingFresh(t), isFalse);
      store.lyricsMissing[t.id] = '$now|old title|olamide|172';
      expect(store.lyricsMissingFresh(t), isFalse);
    });
  });

  group('tap cover opens lyrics', () {
    testWidgets('artwork tap pushes full-screen synced lyrics',
        (tester) async {
      final store = AppStore();
      final track = tr('Infinity', 'Olamide',
          album: 'Carpe Diem', durationMs: 172000);
      store.tracks = [track];
      store.setLyrics(
          track,
          LyricsResult(parseLrc('[00:01.00]First placeholder line\n'
              '[00:05.00]Second line'), 'x', 'lrclib'));
      final player = PlayerController(store)
        ..queue = [track]
        ..index = 0;
      await tester.pumpWidget(MaterialApp(
          home: PlayerScreen(store, player)));
      await tester.pump();
      expect(find.text('Infinity'), findsOneWidget);
      // Tap the cover (centre of screen).
      await tester.tapAt(tester.getCenter(find.byType(Hero)));
      await tester.pumpAndSettle();
      expect(find.byType(LyricsScreen), findsOneWidget);
      expect(find.text('First placeholder line'), findsOneWidget);
    });

    testWidgets('desktop lyrics panel shows synced lines + collapse',
        (tester) async {
      final store = AppStore();
      final track = tr('Rush', 'Ayra Starr', durationMs: 185000);
      store.tracks = [track];
      store.setLyrics(
          track,
          LyricsResult(parseLrc('[00:02.00]Rush placeholder line'),
              'x', 'lrclib'));
      final player = PlayerController(store)
        ..queue = [track]
        ..index = 0;
      var collapsed = false;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: DesktopLyricsPanel(store, player,
                  onCollapse: () => collapsed = true))));
      await tester.pump();
      expect(find.text('Rush placeholder line'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.keyboard_double_arrow_right_rounded));
      expect(collapsed, isTrue);
    });
  });
}
