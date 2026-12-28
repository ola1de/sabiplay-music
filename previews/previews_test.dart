// Honest UI renders (golden captures) of the real SabiPlay v2 local-player
// screens, seeded with a sample local library. These are Flutter widget
// renders, NOT device screenshots.
// Run: flutter test previews/previews_test.dart --update-goldens
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabiplay_music/local/lyrics.dart';
import 'package:sabiplay_music/local/models.dart';
import 'package:sabiplay_music/local/player_screen.dart';
import 'package:sabiplay_music/local/player.dart';
import 'package:sabiplay_music/local/screens.dart';
import 'package:sabiplay_music/local/store.dart';
import 'package:sabiplay_music/local/ui.dart';
import 'package:sabiplay_music/local/wrapped.dart';
import 'package:sabiplay_music/online/online.dart';
import 'package:sabiplay_music/online/online_screens.dart';

late AppStore store;
late PlayerController player;

Track t(String title, String artist, String album, String genre, int year) =>
    Track(
      id: '/music/$artist - $title.mp3',
      path: '/music/$artist - $title.mp3',
      title: title,
      artist: artist,
      album: album,
      genre: genre,
      year: year,
      durationMs: 210000,
      dateAdded: DateTime.now().millisecondsSinceEpoch,
      format: 'mp3',
    );

void seed() {
  store = AppStore();
  store.tracks = [
    t('Infinity', 'Olamide', 'Carpe Diem', 'Afrobeats', 2020),
    t('Elohim', 'Olamide', 'Ikigai', 'Afrobeats', 2024),
    t('Rush', 'Ayra Starr', 'Rush', 'Afropop', 2022),
    t('Calm Down', 'Rema', 'Rave & Roses', 'Afrobeats', 2022),
    t('Essence', 'Wizkid', 'Made In Lagos', 'Afrobeats', 2020),
    t('On the Low', 'Burna Boy', 'African Giant', 'Afrobeats', 2019),
    t('Bloody Samaritan', 'Ayra Starr', '19 & Dangerous', 'Afropop', 2021),
    t('FIA', 'Davido', 'FIA', 'Afrobeats', 2017),
  ];
  store.liked = {store.tracks[0].id, store.tracks[2].id};
  store.history = [store.tracks[0].id, store.tracks[2].id, store.tracks[4].id];
  final now = DateTime.now().millisecondsSinceEpoch;
  store.events = [
    for (var i = 0; i < 14; i++)
      PlayEvent(store.tracks[0].id, 'Infinity', 'Olamide', 'Carpe Diem',
          'Afrobeats', now - i * 3600000, 170, true, false),
    for (var i = 0; i < 9; i++)
      PlayEvent(store.tracks[2].id, 'Rush', 'Ayra Starr', 'Rush', 'Afropop',
          now - i * 7200000, 185, true, false),
    for (var i = 0; i < 6; i++)
      PlayEvent(store.tracks[4].id, 'Essence', 'Wizkid', 'Made In Lagos',
          'Afrobeats', now - i * 86400000, 240, true, false),
  ];
  player = PlayerController(store);
}

Widget app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: sabiTheme(Brightness.dark, const Color(0xFFFF5A3C), 1.0),
      home: home,
    );

Future<void> shoot(WidgetTester tester, Widget home, String name,
    {Size size = const Size(412, 915)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app(home));
  await tester.pump(const Duration(milliseconds: 600));
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('../release/previews/$name.png'));
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Roboto');
    for (final f in ['Roboto-Regular.ttf', 'Roboto-Bold.ttf', 'Roboto-Medium.ttf', 'Roboto-Black.ttf', 'Roboto-Light.ttf']) {
      final file = File('.flutter-sdk/bin/cache/artifacts/material_fonts/$f');
      if (await file.exists()) {
        loader.addFont(Future.value(ByteData.view((await file.readAsBytes()).buffer)));
      }
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons');
    final iconFile = File('.flutter-sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (await iconFile.exists()) {
      icons.addFont(Future.value(ByteData.view((await iconFile.readAsBytes()).buffer)));
      await icons.load();
    }
  });
  setUp(seed);
  testWidgets('phone home', (tester) async {
    await shoot(tester, HomeScreen(store, player, () {}), '01-home');
  });
  testWidgets('phone library', (tester) async {
    await shoot(tester, LibraryScreen(store, player), '02-library');
  });
  testWidgets('phone artist albums first', (tester) async {
    final tracks = store.tracks.where((x) => x.artist == 'Olamide').toList();
    await shoot(
        tester, ArtistScreen('Olamide', tracks, store, player), '03-artist');
  });
  testWidgets('phone most played', (tester) async {
    await shoot(tester, StatsScreen(store, player), '04-most-played');
  });
  testWidgets('windows home', (tester) async {
    await shoot(tester, HomeScreen(store, player, () {}), 'windows-01-home',
        size: const Size(1280, 800));
  });
  testWidgets('windows library', (tester) async {
    await shoot(tester, LibraryScreen(store, player), 'windows-02-library',
        size: const Size(1280, 800));
  });
  testWidgets('phone tap-cover lyrics', (tester) async {
    final track = store.tracks.first;
    store.setLyrics(
        track,
        LyricsResult(
            parseLrc('[00:01.00]Synced lyric line one\n'
                '[00:05.00]The current line shines bright\n'
                '[00:09.00]Tap any line to seek there\n'
                '[00:13.00]Lyrics found automatically\n'
                '[00:17.00]From your song tags and filename'),
            'x',
            'lrclib'));
    player.queue = [track];
    player.index = 0;
    await shoot(tester, LyricsScreen(track, store, player), '05-lyrics');
  });
  testWidgets('phone nigeria top 50 online', (tester) async {
    final online = OnlinePlayer(store, GoogleAuth());
    final tracks = [
      for (final t in store.tracks)
        OnlineTrack(
            id: 'deezer:${t.title.hashCode}',
            title: t.title,
            artist: t.artist,
            album: t.album,
            durationSec: 210),
    ];
    await shoot(
        tester,
        OnlineCollectionScreen(
            'Nigeria Top 50', tracks, online, store, player,
            subtitle: 'See what Nigeria is playing'),
        '06-nigeria-top50');
  });
  testWidgets('phone online player song view', (tester) async {
    final online = OnlinePlayer(store, GoogleAuth());
    online.queue = [
      OnlineTrack(
          id: 'deezer:1',
          title: 'Infinity',
          artist: 'Olamide',
          album: 'Carpe Diem',
          durationSec: 172),
    ];
    online.index = 0;
    await shoot(
        tester, OnlinePlayerScreen(online, store, player), '07-online-player');
  });
  testWidgets('windows lyrics side panel', (tester) async {
    final track = store.tracks.first;
    store.setLyrics(
        track,
        LyricsResult(
            parseLrc('[00:01.00]Synced lyric line one\n'
                '[00:05.00]The current line shines bright\n'
                '[00:09.00]Tap any line to seek there\n'
                '[00:13.00]Lyrics show by the side\n'
                '[00:17.00]Automatically on desktop'),
            'x',
            'lrclib'));
    player.queue = [track];
    player.index = 0;
    await shoot(
        tester,
        Scaffold(
            body: Row(children: [
          Expanded(child: LibraryScreen(store, player)),
          DesktopLyricsPanel(store, player, onCollapse: () {}),
        ])),
        'windows-03-lyrics-panel',
        size: const Size(1280, 800));
  });
}
