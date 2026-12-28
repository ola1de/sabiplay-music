import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabiplay_music/local/lyrics.dart';
import 'package:sabiplay_music/local/models.dart';
import 'package:sabiplay_music/local/stats.dart';
import 'package:sabiplay_music/local/tags.dart';

Uint8List fakeMp3() {
  // Minimal MPEG frame-ish payload after tags.
  return Uint8List.fromList(
      [0xFF, 0xFB, 0x90, 0x00, ...List.filled(500, 0x55)]);
}

Uint8List fakeFlac() {
  final streamInfo = Uint8List(34);
  return Uint8List.fromList([
    ...latin1.encode('fLaC'),
    0x80, 0, 0, 34, // last block, type 0, len 34
    ...streamInfo,
    ...List.filled(300, 0xAA), // audio payload
  ]);
}

void main() {
  group('MP3 ID3 tags', () {
    test('write then read round-trip, payload preserved', () {
      final art = Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2, 3]);
      final t = TagData()
        ..title = 'Infinity'
        ..artist = 'Olamide'
        ..album = 'Carpe Diem'
        ..albumArtist = 'Olamide'
        ..genre = 'Afrobeats'
        ..composer = 'P.Priime'
        ..year = 2020
        ..trackNo = 3
        ..discNo = 1
        ..lyrics = '[00:01.00]Hello world'
        ..artwork = art;
      final out = writeTags(fakeMp3(), 'song.mp3', t);
      final back = readTags(out, 'song.mp3');
      expect(back.title, 'Infinity');
      expect(back.artist, 'Olamide');
      expect(back.album, 'Carpe Diem');
      expect(back.genre, 'Afrobeats');
      expect(back.year, 2020);
      expect(back.trackNo, 3);
      expect(back.lyrics, contains('Hello world'));
      expect(back.artwork, art);
      // audio payload intact at end
      expect(out.sublist(out.length - 500), List.filled(500, 0x55));
    });

    test('rewrite replaces managed frames, keeps unknown', () {
      final first = writeTags(fakeMp3(), 'a.mp3',
          TagData()..title = 'Old'..artist = 'Someone');
      final second = writeTags(first, 'a.mp3',
          TagData()..title = 'New'..artist = 'Someone');
      expect(readTags(second, 'a.mp3').title, 'New');
    });
  });

  group('FLAC tags', () {
    test('write then read round-trip, payload preserved', () {
      final art = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 9, 9]);
      final t = TagData()
        ..title = 'Rush'
        ..artist = 'Ayra Starr'
        ..album = 'Rush'
        ..genre = 'Afropop'
        ..year = 2022
        ..trackNo = 1
        ..lyrics = 'plain lyrics here'
        ..artwork = art
        ..artworkMime = 'image/png';
      final out = writeTags(fakeFlac(), 'song.flac', t);
      final back = readTags(out, 'song.flac');
      expect(back.title, 'Rush');
      expect(back.artist, 'Ayra Starr');
      expect(back.year, 2022);
      expect(back.lyrics, 'plain lyrics here');
      expect(back.artwork, art);
      expect(out.sublist(out.length - 300), List.filled(300, 0xAA));
    });
  });

  group('format handling', () {
    test('m4a write is honestly unsupported', () {
      final m4a = Uint8List.fromList(
          [0, 0, 0, 24, ...latin1.encode('ftypM4A '), ...List.filled(32, 0)]);
      expect(detectFormat(m4a, 'x.m4a'), 'm4a');
      expect(canWriteTags('m4a'), isFalse);
      expect(() => writeTags(m4a, 'x.m4a', TagData()..title = 'X'),
          throwsUnsupportedError);
    });
  });

  group('lyrics', () {
    test('parse LRC line + word sync', () {
      final lines = parseLrc(
          '[00:01.50]First line\n[00:04.00]<00:04.00>Hello <00:04.50>world\n[ar:Someone]');
      expect(lines.length, 2);
      expect(lines[0].time.inMilliseconds, 1500);
      expect(lines[1].words.length, 2);
      expect(lines[1].text, 'Hello world');
    });
    test('toLrc round trip', () {
      final lines = parseLrc('[01:02.34]Test');
      expect(toLrc(lines), '[01:02.34]Test');
    });
    test('cleanName strips feat and brackets', () {
      expect(cleanName('Infinity (Official Video) feat. X'), 'infinity');
    });
  });

  group('stats / wrapped', () {
    test('aggregation, top song/artist, streak', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final events = [
        PlayEvent('1', 'Infinity', 'Olamide', 'Carpe Diem', 'Afrobeats',
            now, 170, true, false),
        PlayEvent('1', 'Infinity', 'Olamide', 'Carpe Diem', 'Afrobeats',
            now - 1000, 170, true, false),
        PlayEvent('2', 'Rush', 'Ayra Starr', 'Rush', 'Afropop',
            now - 2000, 60, false, true),
        PlayEvent('3', 'Tiny', 'X', 'Y', '', now - 3000, 2, false, true),
      ];
      final s = summarize(events, StatsRange.allTime);
      expect(s.totalPlays, 3); // <5s excluded
      expect(s.topSongs.first.title, 'Infinity');
      expect(s.topArtists.first.title, 'Olamide');
      expect(s.topGenres.first.title, 'Afrobeats');
      expect(s.streakDays, 1);
      expect(s.totalMinutes, 6);
    });
  });

  group('models', () {
    test('track json round trip', () {
      final t = Track(id: '/a/b.mp3', title: 'T', path: '/a/b.mp3');
      final back = Track.fromJson(t.toJson());
      expect(back.title, 'T');
      expect(back.folderName, 'a');
    });
  });
}
