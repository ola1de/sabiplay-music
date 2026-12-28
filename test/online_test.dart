import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabiplay_music/online/online.dart';

void main() {
  group('online catalog parsing', () {
    test('Deezer track -> OnlineTrack + local adapter for lyrics', () {
      final t = OnlineTrack.fromDeezer({
        'id': 1068382592,
        'title': 'Infinity',
        'duration': 172,
        'artist': {'id': 564838, 'name': 'Olamide'},
        'album': {
          'id': 123,
          'title': 'Carpe Diem',
          'cover_xl': 'https://example.com/xl.jpg'
        },
      });
      expect(t.artist, 'Olamide');
      expect(t.durationSec, 172);
      final local = t.toLocalTrack();
      expect(local.id, 'online:deezer:1068382592');
      expect(local.durationMs, 172000);
    });

    test('Apple chart + iTunes search via mock client', () async {
      final client = MockClient((req) async {
        if (req.url.host.contains('marketingtools')) {
          return http.Response(
              jsonEncode({
                'feed': {
                  'results': [
                    {
                      'id': '6841713901',
                      'name': 'Korin (feat. Burna Boy)',
                      'artistName': 'Seyi Vibez',
                      'artistId': '1466080951',
                      'artworkUrl100': 'https://example.com/100x100.jpg'
                    }
                  ]
                }
              }),
              200);
        }
        if (req.url.host.contains('deezer')) {
          return http.Response('blocked', 403);
        }
        return http.Response(
            jsonEncode({
              'results': [
                {
                  'kind': 'song',
                  'trackId': 1,
                  'trackName': 'Rush',
                  'artistName': 'Ayra Starr',
                  'collectionName': 'Rush',
                  'trackTimeMillis': 185000,
                  'artworkUrl100': 'https://example.com/100x100.jpg'
                }
              ]
            }),
            200);
      });
      final catalog = Catalog(client);
      final chart = await catalog.chart('ng');
      expect(chart.first.title, contains('Korin'));
      expect(chart.first.artworkUrl, contains('600x600'));
      // Deezer blocked -> iTunes fallback still returns results.
      final search = await catalog.searchTracks('Ayra Starr Rush');
      expect(search.first.title, 'Rush');
      expect(search.first.durationSec, 185);
    });
  });

  group('YouTube matching score', () {
    final t = OnlineTrack(
        id: 'deezer:1', title: 'Infinity', artist: 'Olamide');
    test('official audio beats cover/karaoke', () {
      final official = YouTubeMatcher.scoreResult(
          'Olamide - Infinity (Official Audio)', 'Olamide', t);
      final cover = YouTubeMatcher.scoreResult(
          'Infinity - Olamide (Cover)', 'Some Singer', t);
      final karaoke = YouTubeMatcher.scoreResult(
          'Infinity Karaoke Version', 'Karaoke Channel', t);
      expect(official, greaterThan(cover));
      expect(official, greaterThan(karaoke));
      expect(official, greaterThanOrEqualTo(35));
    });
  });
}
