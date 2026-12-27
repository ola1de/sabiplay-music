// Honest UI renders (golden captures) of the real SabiPlay screens, seeded
// with real Deezer catalog data + real LRCLIB synced lyrics fetched at
// preview time. These are Flutter widget renders, NOT device screenshots.
// Run: flutter test previews/previews_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabiplay_music/lyrics.dart';
import 'package:sabiplay_music/main.dart';
import 'package:sabiplay_music/models.dart';
import 'package:sabiplay_music/player.dart';
import 'package:sabiplay_music/player_screen.dart';
import 'package:sabiplay_music/services.dart';

class _RealHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..findProxy = HttpClient.findProxyFromEnvironment;
}

late Map<String, dynamic> data;
late Map<String, dynamic> lyricsData;
late Map<String, dynamic> artMap;
String? localArt(String? url) => url == null ? null : (artMap[url] as String? ?? url);
Track lt(Track t) => t.copyWith(artworkUrl: localArt(t.artworkUrl));
Album la(Album a) => Album(id: a.id, title: a.title, artist: a.artist, artworkUrl: localArt(a.artworkUrl), trackCount: a.trackCount, releaseDate: a.releaseDate);
Artist lr(Artist a) => Artist(id: a.id, name: a.name, pictureUrl: localArt(a.pictureUrl), fans: a.fans);
RemotePlaylist lp(RemotePlaylist p) => RemotePlaylist(id: p.id, title: p.title, artworkUrl: localArt(p.artworkUrl), trackCount: p.trackCount, creator: p.creator);

List<Map<String, dynamic>> rows(String key) =>
    (data[key] as List).map((e) => (e as Map).cast<String, dynamic>()).toList();

class FakeDeezer extends DeezerCatalog {
  @override
  Future<List<Track>> chartTracks({int genreId = 0}) async =>
      rows('chart_tracks').map(Track.fromDeezer).map(lt).toList();
  @override
  Future<List<Album>> newReleases() async => rows('releases').map(Album.fromDeezer).map(la).toList();
  @override
  Future<List<Artist>> chartArtists({int genreId = 0}) async =>
      rows('artists').map(Artist.fromDeezer).map(lr).toList();
  @override
  Future<List<Map<String, dynamic>>> genres() async => rows('genres');
  @override
  Future<List<RemotePlaylist>> searchPlaylists(String q) async =>
      rows('playlists').map(RemotePlaylist.fromDeezer).map(lp).toList();
  @override
  Future<List<Album>> chartAlbums() async => rows('albums').map(Album.fromDeezer).map(la).toList();
  @override
  Future<List<Track>> searchTracks(String q) async =>
      rows('chart_tracks').map(Track.fromDeezer).map(lt).toList();
}

class FakeAudius extends AudiusCatalog {
  @override
  Future<List<Track>> trending({String? genre, bool verifiedOnly = false}) async => rows('chart_tracks')
      .skip(3)
      .map(Track.fromDeezer)
      .map(lt)
      .map((t) => Track(
            id: 'audius-${t.id}',
            title: t.title,
            artist: t.artist,
            album: t.album,
            artworkUrl: t.artworkUrl,
            durationSec: t.durationSec,
            streamUrl: 'https://api.audius.co/v1/tracks/x/stream',
            source: TrackSource.audius,
          ))
      .toList();
}

class FakeLyrics extends LyricsService {
  @override
  Future<LyricsResult> fetch(Track t) async => LyricsResult(
        synced: parseLrc(lyricsData['synced'] as String),
        plain: lyricsData['plain'] as String?,
      );
}

Future<void> loadFonts() async {
  const base = '.flutter-sdk/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto')
    ..addFont(File('$base/Roboto-Regular.ttf').readAsBytes().then(ByteData.sublistView))
    ..addFont(File('$base/Roboto-Medium.ttf').readAsBytes().then(ByteData.sublistView))
    ..addFont(File('$base/Roboto-Bold.ttf').readAsBytes().then(ByteData.sublistView))
    ..addFont(File('$base/Roboto-Black.ttf').readAsBytes().then(ByteData.sublistView))
    ..addFont(File('$base/Roboto-Light.ttf').readAsBytes().then(ByteData.sublistView));
  await roboto.load();
  // Flutter's test fallback family is Ahem (glyph boxes); map it to Roboto
  // so every text style renders with real glyphs in these previews.
  final ahem = FontLoader('Ahem')
    ..addFont(File('$base/Roboto-Regular.ttf').readAsBytes().then(ByteData.sublistView))
    ..addFont(File('$base/Roboto-Medium.ttf').readAsBytes().then(ByteData.sublistView))
    ..addFont(File('$base/Roboto-Bold.ttf').readAsBytes().then(ByteData.sublistView))
    ..addFont(File('$base/Roboto-Black.ttf').readAsBytes().then(ByteData.sublistView));
  await ahem.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(File('$base/MaterialIcons-Regular.otf').readAsBytes().then(ByteData.sublistView));
  await icons.load();
}

void seed() {
  final tracks = rows('chart_tracks').map(Track.fromDeezer).map(lt).toList();
  store.onboarded = true;
  store.darkTheme = true;
  store.liked = tracks.take(8).toList();
  store.history = tracks.skip(2).take(10).toList();
  store.playlists = [
    Playlist(id: 'p1', name: 'Naija Heat', tracks: tracks.take(12).toList()),
    Playlist(id: 'p2', name: 'Chill Evenings', tracks: tracks.skip(4).take(9).toList()),
    Playlist(id: 'p3', name: 'Gym Energy', tracks: tracks.skip(1).take(7).toList()),
  ];
  store.savedAlbums = rows('albums').take(4).map(Album.fromDeezer).map(la).toList();
  player = SabiPlayer();
  player.queueTracks = tracks;
  player.index = 0;
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  // Precache local artwork fixtures so covers actually paint in goldens.
  final ctx = tester.element(find.byType(MaterialApp));
  final paths = <String>{};
  for (final key in ['chart_tracks', 'releases', 'albums', 'artists', 'playlists']) {
    for (final row in rows(key)) {
      for (final field in ['cover_big', 'picture_big']) {
        final v = row[field] ?? (row['album'] as Map?)?[field];
        if (v is String && artMap[v] is String) paths.add(artMap[v] as String);
      }
    }
  }
  await tester.runAsync(() async {
    await Future.wait(paths.take(80).map((path) async {
      try {
        await precacheImage(FileImage(File(path)), ctx)
            .timeout(const Duration(seconds: 15));
      } catch (_) {}
    }));
  });
  await tester.pump(const Duration(milliseconds: 300));
  await tester.runAsync(() => Future.delayed(const Duration(seconds: 3)));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(() async {
    HttpOverrides.global = _RealHttp();
    // just_audio has no platform implementation in widget tests; mock its
    // method channel so the player preview renders without plugin errors.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.just_audio.methods'),
      (call) async => null,
    );
    data = jsonDecode(await File('previews/preview_data.json').readAsString());
    lyricsData = jsonDecode(await File('previews/lyrics_data.json').readAsString());
    artMap = jsonDecode(await File('previews/artwork_map.json').readAsString());
    deezer = FakeDeezer();
    audius = FakeAudius();
    lyricsService = FakeLyrics();
    await loadFonts();
    seed();
  });

  Future<void> shot(WidgetTester tester, Widget app, String name) async {
    tester.view.physicalSize = const Size(412 * 2, 915 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app);
    await settle(tester);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('../release/previews/$name.png'));
  }

  testWidgets('preview home', (tester) async {
    await shot(tester, const SabiPlayApp(), '01-home');
  });

  testWidgets('preview explore', (tester) async {
    tester.view.physicalSize = const Size(412 * 2, 915 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SabiPlayApp());
    await settle(tester);
    await tester.tap(find.text('Explore'));
    await settle(tester);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('../release/previews/02-explore.png'));
  });

  testWidgets('preview player', (tester) async {
    final tracks = rows('chart_tracks').map(Track.fromDeezer).map(lt).toList();
    final queue = [
      for (final t in tracks)
        Track(
          id: 'audius-${t.id}',
          title: t.title,
          artist: t.artist,
          album: t.album,
          artworkUrl: t.artworkUrl,
          durationSec: t.durationSec,
          streamUrl: 'https://api.audius.co/v1/tracks/x/stream',
          source: TrackSource.audius,
          genre: 'Afrobeats',
          year: '2024',
        )
    ];
    await shot(
        tester,
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: sabiTheme(true),
          home: FullPlayerScreen(queue: queue, index: 0),
        ),
        '03-player');
  });

  testWidgets('preview lyrics', (tester) async {
    final tracks = rows('chart_tracks').map(Track.fromDeezer).map(lt).toList();
    await shot(
        tester,
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: sabiTheme(true),
          home: LyricsScreen(track: tracks.first),
        ),
        '04-lyrics');
  });

  Future<void> shotDesktop(WidgetTester tester, Widget app, String name) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app);
    await settle(tester);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('../release/previews/$name.png'));
  }

  testWidgets('preview windows home', (tester) async {
    await shotDesktop(tester, const SabiPlayApp(), 'windows-01-home');
  });

  testWidgets('preview windows player', (tester) async {
    final tracks = rows('chart_tracks').map(Track.fromDeezer).map(lt).toList();
    final queue = [
      for (final t in tracks)
        Track(
          id: 'audius-${t.id}',
          title: t.title,
          artist: t.artist,
          album: t.album,
          artworkUrl: t.artworkUrl,
          durationSec: t.durationSec,
          streamUrl: 'https://api.audius.co/v1/tracks/x/stream',
          source: TrackSource.audius,
          genre: 'Afrobeats',
          year: '2024',
        )
    ];
    await shotDesktop(
        tester,
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: sabiTheme(true),
          home: FullPlayerScreen(queue: queue, index: 0),
        ),
        'windows-02-player');
  });

  testWidgets('preview windows lyrics', (tester) async {
    final tracks = rows('chart_tracks').map(Track.fromDeezer).map(lt).toList();
    await shotDesktop(
        tester,
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: sabiTheme(true),
          home: LyricsScreen(track: tracks.first),
        ),
        'windows-03-lyrics');
  });

  testWidgets('preview windows library', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SabiPlayApp());
    await settle(tester);
    await tester.tap(find.text('Library'));
    await settle(tester);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('../release/previews/windows-04-library.png'));
  });

  testWidgets('preview library', (tester) async {
    tester.view.physicalSize = const Size(412 * 2, 915 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SabiPlayApp());
    await settle(tester);
    await tester.tap(find.text('Library'));
    await settle(tester);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('../release/previews/05-library.png'));
  });
}
