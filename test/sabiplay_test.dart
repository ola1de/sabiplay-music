import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabiplay_music/auth_config.dart';
import 'package:sabiplay_music/lyrics.dart';
import 'package:sabiplay_music/matcher.dart';
import 'package:sabiplay_music/models.dart';
import 'package:sabiplay_music/queue_logic.dart';
import 'package:sabiplay_music/services.dart';

Track t(String id, String title, String artist) =>
    Track(id: id, title: title, artist: artist);

void main() {
  group('LRC parser', () {
    test('parses timestamps incl. fractions and sorts', () {
      final lines =
          parseLrc('[00:12.50]second\n[00:03.5]first\n[01:02.456]third');
      expect(lines.length, 3);
      expect(lines[0].text, 'first');
      expect(lines[0].time, const Duration(seconds: 3, milliseconds: 500));
      expect(lines[1].time, const Duration(seconds: 12, milliseconds: 500));
      expect(lines[2].time,
          const Duration(minutes: 1, seconds: 2, milliseconds: 456));
    });
    test('handles multiple timestamps and metadata lines', () {
      final lines =
          parseLrc('[ti:Song]\n[ar:Artist]\n[00:10.00][00:20.00]chorus');
      expect(lines.length, 2);
      expect(lines.every((l) => l.text == 'chorus'), isTrue);
    });
    test('active index', () {
      final lines = parseLrc('[00:05.00]a\n[00:10.00]b\n[00:15.00]c');
      expect(activeLyricIndex(lines, const Duration(seconds: 2)), -1);
      expect(activeLyricIndex(lines, const Duration(seconds: 10)), 1);
      expect(activeLyricIndex(lines, const Duration(minutes: 3)), 2);
    });
  });

  group('Migration matcher', () {
    test('exact match scores high', () {
      final s = matchScore(
          const ImportedItem('Essence', 'Wizkid'), t('1', 'Essence', 'Wizkid'));
      expect(s, greaterThan(0.9));
    });
    test('decorations are stripped', () {
      final s = matchScore(
          const ImportedItem('Essence (Official Video)', 'Wizkid feat. Tems'),
          t('1', 'Essence', 'Wizkid'));
      expect(s, greaterThan(0.7));
    });
    test('different song does not match', () {
      final r = bestMatch(const ImportedItem('Essence', 'Wizkid'),
          [t('1', 'Calm Down', 'Rema'), t('2', 'Peru', 'Fireboy DML')]);
      expect(r.matched, isFalse);
    });
    test('parses CSV with header and quotes', () {
      final items = parseImportText(
          'title,artist\n"Song, One","Artist A"\nTwo,Artist B\n');
      expect(items.length, 2);
      expect(items[0].title, 'Song, One');
      expect(items[1].artist, 'Artist B');
    });
    test('parses Google Takeout watch history JSON', () {
      final items = parseImportText(
          '[{"title":"Watched Wizkid - Essence","subtitles":[{"name":"Wizkid"}]}]');
      expect(items.length, 1);
      expect(items[0].title, 'Essence');
      expect(items[0].artist, 'Wizkid');
    });
  });

  group('Playlist ops', () {
    test('duplicate, merge dedupes, sort, dedupe', () {
      final a = Playlist(
          id: 'a',
          name: 'A',
          tracks: [t('1', 'Bravo', 'X'), t('2', 'Alpha', 'Y')]);
      final copy = PlaylistOps.duplicate(a, 'a2');
      expect(copy.name, 'A (copy)');
      expect(copy.tracks.length, 2);
      final b = Playlist(
          id: 'b',
          name: 'B',
          tracks: [t('2', 'Alpha', 'Y'), t('3', 'Charlie', 'Z')]);
      expect(PlaylistOps.mergeInto(a, b), 1);
      expect(a.tracks.length, 3);
      PlaylistOps.sortBy(a, 'title');
      expect(a.tracks.first.title, 'Alpha');
      a.tracks.add(t('1', 'Bravo', 'X'));
      expect(PlaylistOps.dedupe(a), 1);
    });
    test('export csv/json round trip', () {
      final p =
          Playlist(id: 'p', name: 'P', tracks: [t('1', 'Song "Q"', 'Artist')]);
      expect(p.exportCsv(), contains('"Song ""Q"""'));
      final back = Playlist.fromJson(p.toJson());
      expect(back.tracks.single.title, 'Song "Q"');
    });
  });

  group('Queue logic', () {
    test('next stops at end with repeat off', () {
      expect(
          QueueLogic.nextIndex(
              current: 2,
              length: 3,
              repeat: SabiRepeatMode.off,
              shuffle: false,
              auto: true),
          isNull);
    });
    test('repeat all wraps, repeat one replays on auto', () {
      expect(
          QueueLogic.nextIndex(
              current: 2,
              length: 3,
              repeat: SabiRepeatMode.all,
              shuffle: false),
          0);
      expect(
          QueueLogic.nextIndex(
              current: 1,
              length: 3,
              repeat: SabiRepeatMode.one,
              shuffle: false,
              auto: true),
          1);
    });
    test('shuffle never repeats current', () {
      for (var seed = 0; seed < 50; seed++) {
        final n = QueueLogic.nextIndex(
            current: 1,
            length: 5,
            repeat: SabiRepeatMode.off,
            shuffle: true,
            random: Random(seed));
        expect(n, isNot(1));
        expect(n, inInclusiveRange(0, 4));
      }
    });
    test('previous wraps only with repeat all', () {
      expect(
          QueueLogic.previousIndex(
              current: 0, length: 3, repeat: SabiRepeatMode.off),
          0);
      expect(
          QueueLogic.previousIndex(
              current: 0, length: 3, repeat: SabiRepeatMode.all),
          2);
    });
  });

  group('Guest mode + direct Google login', () {
    setUp(() {
      youtubeAccessToken = null;
      youtubeTokenRefresher = null;
      store.googleEmail = null;
      store.youtubeApiKey = '';
    });
    test('guest: no YouTube catalog, no login wall for local features', () {
      expect(youtubeCatalog, isNull);
      // Local guest features need no account:
      expect(store.liked, isA<List<Track>>());
      expect(store.playlists, isA<List<Playlist>>());
    });
    test('guest: YouTube search explains sign-in, never demands API key',
        () async {
      await expectLater(
        YouTubeCatalog().searchTracks('wizkid'),
        throwsA(predicate((e) =>
            '$e'.contains('Sign in with Google') &&
            '$e'.contains('Guest mode'))),
      );
    });
    test('login token enables YouTube catalog without API key', () {
      youtubeAccessToken = 'test-token';
      expect(youtubeCatalog, isNotNull);
      expect(store.youtubeApiKey, isEmpty);
    });
    test('signed-in email enables catalog (token refresh path)', () {
      store.googleEmail = 'user@example.com';
      expect(youtubeCatalog, isNotNull);
    });
    test('optional API key fallback still enables catalog', () {
      store.youtubeApiKey = 'fallback-key';
      expect(youtubeCatalog, isNotNull);
    });
  });
  group('Ad-free source priority', () {
    test('prefer ad-free defaults on and labels are honest', () {
      expect(LibraryStore().preferAdFreeSources, isTrue);
      expect(
          sourceLabel(const Track(
              id: 'y',
              title: 'Song',
              artist: 'A',
              source: TrackSource.youtube)),
          'YouTube • ads may show');
      expect(
          sourceLabel(const Track(
              id: 'a',
              title: 'Song',
              artist: 'A',
              source: TrackSource.audius,
              streamUrl: 'https://example.com/a.mp3')),
          'Audius • ad-free');
    });
    test('exact direct-audio match scores above threshold, wrong song does not',
        () {
      const wanted =
          Track(id: 'w', title: 'Essence', artist: 'Wizkid', durationSec: 248);
      const good = Track(
          id: 'g',
          title: 'Essence',
          artist: 'Wizkid',
          durationSec: 250,
          source: TrackSource.audius,
          streamUrl: 'https://example.com/a.mp3');
      const bad = Track(
          id: 'b',
          title: 'Other Song',
          artist: 'Someone Else',
          durationSec: 120,
          source: TrackSource.audius,
          streamUrl: 'https://example.com/b.mp3');
      expect(adFreeMatchScore(wanted, good), greaterThanOrEqualTo(70));
      expect(adFreeMatchScore(wanted, bad), lessThan(70));
    });
  });

  group('Google sign-in config + friendly errors', () {
    test('serverClientId format gate', () {
      // Empty until Web OAuth client ID is embedded; must never look valid.
      expect(googleSignInConfigured,
          googleServerClientId.endsWith('.apps.googleusercontent.com'));
    });
    test('raw exceptions never reach UI', () {
      final raw = Exception(
          'GoogleSignInException(code GoogleSignInExceptionCode.clientConfigurationError, serverClientId must be provided on Android, null)');
      final msg = friendlyGoogleSignInError(raw);
      expect(msg.contains('serverClientId'), isFalse);
      expect(msg.contains('GoogleSignInException'), isFalse);
      expect(msg, contains('Guest mode'));
    });
    test('cancel and network map to friendly copy', () {
      expect(friendlyGoogleSignInError(Exception('canceled')),
          'Sign-in cancelled');
      expect(friendlyGoogleSignInError(Exception('network error')),
          contains('connection'));
      expect(friendlyGoogleSignInError(null), contains("Couldn't sign in"));
    });
  });

  group('Player header label', () {
    test('short labels, no truncation-prone text', () {
      final catalog = Track(
          id: 'c', title: 'Infinity', artist: 'Olamide', album: 'Carpe Diem');
      expect(playerHeaderLabel(catalog, native: false, hasVideo: true),
          'YouTube');
      expect(playerHeaderLabel(catalog, native: false, hasVideo: false),
          'Carpe Diem');
      final yt = Track(
          id: 'y',
          title: 'X',
          artist: 'Y',
          source: TrackSource.youtube);
      expect(sourceLabel(yt), 'YouTube • ads may show');
      expect(sourceLabel(catalog), 'Full song');
      expect(sourceLabel(catalog).length, lessThan(20));
    });
  });

  group('Source providers v1.0.2', () {
    test('Audiomack slot inert until keys granted', () async {
      expect(audiomackCatalog, isNull);
      const slot = AudiomackCatalog(consumerKey: '', consumerSecret: '');
      expect(slot.isConfigured, isFalse);
      expect(await slot.searchTracks('olamide'), isEmpty);
      final t = Track(
          id: 'am-1',
          title: 'X',
          artist: 'Y',
          source: TrackSource.audiomack);
      expect(sourceLabel(t), 'Audiomack • ad-free');
    });
    test('verified + licence survive JSON round-trip', () {
      final t = Track(
          id: 'a1',
          title: 'Song',
          artist: 'Artist',
          source: TrackSource.audius,
          verified: true,
          license: 'CC BY');
      final back = Track.fromJson(t.toJson());
      expect(back.verified, isTrue);
      expect(back.license, 'CC BY');
      expect(back.source, TrackSource.audius);
    });
    test('Audius genre shelves include Afrobeats', () {
      expect(AudiusCatalog.genres, contains('Afrobeats'));
    });
    test('google sign-in configured with embedded Web client ID', () {
      expect(googleSignInConfigured, isTrue);
    });
  });
}
