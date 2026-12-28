import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import '../local/lyrics.dart';
import '../local/models.dart';

/// Online catalog (Deezer public API + iTunes/Apple RSS metadata) and
/// full-song matching via the official YouTube Data API + embedded player.
/// No extraction, no ad-blocking, no unofficial APIs. SabiPlay inserts
/// zero ads; YouTube's own embed may show ads on free accounts.

const _ua = 'SabiPlay Music v3.0.0 (https://github.com/ola1de/sabiplay-music)';

class OnlineTrack {
  final String id; // deezer:<id> | itunes:<id> | apple:<id>
  final String title, artist, album, artworkUrl;
  final int durationSec;
  final int artistId, albumId;
  String? youtubeId;
  OnlineTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.album = '',
    this.artworkUrl = '',
    this.durationSec = 0,
    this.artistId = 0,
    this.albumId = 0,
    this.youtubeId,
  });

  /// Adapter so lyrics/stats/tag machinery works for online tracks.
  Track toLocalTrack() => Track(
        id: 'online:$id',
        title: title,
        artist: artist,
        album: album.isEmpty ? 'Unknown album' : album,
        durationMs: durationSec * 1000,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'artist': artist, 'album': album,
        'artworkUrl': artworkUrl, 'durationSec': durationSec,
        'artistId': artistId, 'albumId': albumId, 'youtubeId': youtubeId,
      };
  factory OnlineTrack.fromJson(Map<String, dynamic> j) => OnlineTrack(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        artist: (j['artist'] ?? '') as String,
        album: (j['album'] ?? '') as String,
        artworkUrl: (j['artworkUrl'] ?? '') as String,
        durationSec: (j['durationSec'] ?? 0) as int,
        artistId: (j['artistId'] ?? 0) as int,
        albumId: (j['albumId'] ?? 0) as int,
        youtubeId: j['youtubeId'] as String?,
      );

  factory OnlineTrack.fromDeezer(Map<String, dynamic> m) => OnlineTrack(
        id: 'deezer:${m['id']}',
        title: (m['title'] ?? '') as String,
        artist: ((m['artist'] as Map?)?['name'] ?? '') as String,
        album: ((m['album'] as Map?)?['title'] ?? '') as String,
        artworkUrl: ((m['album'] as Map?)?['cover_xl'] ??
            (m['album'] as Map?)?['cover_big'] ??
            '') as String,
        durationSec: (m['duration'] ?? 0) as int,
        artistId: ((m['artist'] as Map?)?['id'] ?? 0) as int,
        albumId: ((m['album'] as Map?)?['id'] ?? 0) as int,
      );

  factory OnlineTrack.fromItunes(Map<String, dynamic> m) => OnlineTrack(
        id: 'itunes:${m['trackId']}',
        title: (m['trackName'] ?? '') as String,
        artist: (m['artistName'] ?? '') as String,
        album: (m['collectionName'] ?? '') as String,
        artworkUrl:
            ((m['artworkUrl100'] ?? '') as String).replaceAll('100x100', '600x600'),
        durationSec: (((m['trackTimeMillis'] ?? 0) as num) / 1000).round(),
        artistId: (m['artistId'] ?? 0) as int,
        albumId: (m['collectionId'] ?? 0) as int,
      );

  factory OnlineTrack.fromAppleChart(Map<String, dynamic> m) => OnlineTrack(
        id: 'apple:${m['id']}',
        title: (m['name'] ?? '') as String,
        artist: (m['artistName'] ?? '') as String,
        artworkUrl:
            ((m['artworkUrl100'] ?? '') as String).replaceAll('100x100', '600x600'),
        artistId: int.tryParse('${m['artistId'] ?? 0}') ?? 0,
      );
}

class OnlineArtist {
  final int id;
  final String name, pictureUrl;
  final int fans;
  const OnlineArtist(this.id, this.name, this.pictureUrl, this.fans);
  factory OnlineArtist.fromDeezer(Map<String, dynamic> m) => OnlineArtist(
      (m['id'] ?? 0) as int,
      (m['name'] ?? '') as String,
      (m['picture_xl'] ?? m['picture_big'] ?? '') as String,
      (m['nb_fan'] ?? 0) as int);
}

class OnlineAlbum {
  final int id;
  final String title, artist, coverUrl;
  final int tracks, year;
  const OnlineAlbum(
      this.id, this.title, this.artist, this.coverUrl, this.tracks, this.year);
  factory OnlineAlbum.fromDeezer(Map<String, dynamic> m) => OnlineAlbum(
        (m['id'] ?? 0) as int,
        (m['title'] ?? '') as String,
        ((m['artist'] as Map?)?['name'] ?? '') as String,
        (m['cover_xl'] ?? m['cover_big'] ?? '') as String,
        (m['nb_tracks'] ?? 0) as int,
        int.tryParse(((m['release_date'] ?? '') as String).split('-').first) ??
            0,
      );
}

class Catalog {
  final http.Client _client;
  Catalog([http.Client? client]) : _client = client ?? http.Client();
  final _cache = <String, dynamic>{};

  Future<dynamic> _get(Uri uri) async {
    final key = uri.toString();
    if (_cache.containsKey(key)) return _cache[key];
    final r = await _client
        .get(uri, headers: {'User-Agent': _ua})
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      throw Exception('Catalog request failed (${r.statusCode})');
    }
    final data = jsonDecode(r.body);
    if (data is Map && data['error'] != null) {
      throw Exception('Catalog error');
    }
    _cache[key] = data;
    return data;
  }

  Future<List<Map<String, dynamic>>> _data(Uri uri) async {
    final d = await _get(uri);
    return ((d['data'] ?? []) as List).cast<Map<String, dynamic>>();
  }

  Uri _deezer(String path, [Map<String, String>? q]) =>
      Uri.https('api.deezer.com', path, q);

  Future<List<OnlineTrack>> searchTracks(String q) async {
    try {
      final rows = await _data(_deezer('/search', {'q': q, 'limit': '30'}));
      if (rows.isNotEmpty) return rows.map(OnlineTrack.fromDeezer).toList();
    } catch (_) {}
    // iTunes fallback (keyless, NG storefront).
    final d = await _get(Uri.https('itunes.apple.com', '/search', {
      'term': q,
      'media': 'music',
      'entity': 'song',
      'limit': '30',
      'country': 'NG',
    }));
    return ((d['results'] ?? []) as List)
        .cast<Map<String, dynamic>>()
        .where((m) => m['kind'] == 'song')
        .map(OnlineTrack.fromItunes)
        .toList();
  }

  Future<List<OnlineArtist>> searchArtists(String q) async {
    final rows =
        await _data(_deezer('/search/artist', {'q': q, 'limit': '15'}));
    return rows.map(OnlineArtist.fromDeezer).toList();
  }

  Future<List<OnlineAlbum>> searchAlbums(String q) async {
    final rows =
        await _data(_deezer('/search/album', {'q': q, 'limit': '20'}));
    return rows.map(OnlineAlbum.fromDeezer).toList();
  }

  Future<List<OnlineTrack>> artistTop(int artistId) async {
    final rows =
        await _data(_deezer('/artist/$artistId/top', {'limit': '20'}));
    return rows.map(OnlineTrack.fromDeezer).toList();
  }

  Future<List<OnlineAlbum>> artistAlbums(int artistId) async {
    final rows =
        await _data(_deezer('/artist/$artistId/albums', {'limit': '50'}));
    return rows.map(OnlineAlbum.fromDeezer).toList();
  }

  Future<List<OnlineTrack>> albumTracks(int albumId) async {
    final rows = await _data(_deezer('/album/$albumId/tracks'));
    return rows.map(OnlineTrack.fromDeezer).toList();
  }

  /// Apple Music most-played chart (metadata/artwork only), e.g. 'ng', 'us'.
  Future<List<OnlineTrack>> chart(String country, {int limit = 50}) async {
    final d = await _get(Uri.parse(
        'https://rss.marketingtools.apple.com/api/v2/$country/music/most-played/$limit/songs.json'));
    final results =
        ((d['feed']?['results'] ?? []) as List).cast<Map<String, dynamic>>();
    return results.map(OnlineTrack.fromAppleChart).toList();
  }
}

// ---------------- Google sign-in + YouTube matching ----------------

const googleServerClientId =
    '270978929841-6fgnsvstlqn9l24dp6i7md8qnpa7b4j7.apps.googleusercontent.com';

String friendlyGoogleSignInError(Object? error) {
  final msg = '${error ?? ''}'.toLowerCase();
  if (msg.contains('cancel')) return 'Sign-in cancelled';
  if (msg.contains('network') || msg.contains('socket')) {
    return "Couldn't reach Google. Check your connection and try again.";
  }
  return "Couldn't sign in with Google. Guest mode still works — "
      'browse, search and your local library are fully available.';
}

class GoogleAuth extends ChangeNotifier {
  String? name, email, photoUrl;
  String? _accessToken;
  Future<String?> Function()? _refresher;
  bool _initialized = false;
  bool get signedIn => email != null;
  bool get hasYouTubeToken => _accessToken != null;

  Future<void> _ensure() async {
    if (_initialized) return;
    await GoogleSignIn.instance
        .initialize(serverClientId: googleServerClientId);
    _initialized = true;
  }

  Future<String?> signIn() async {
    if (!(Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
      return 'Google sign-in is available on Android. On Windows, add a '
          'YouTube API key in Settings instead — guest browsing works fully.';
    }
    try {
      await _ensure();
      final account = await GoogleSignIn.instance
          .authenticate(scopeHint: const ['email', 'profile']);
      name = account.displayName ?? account.email;
      email = account.email;
      photoUrl = account.photoUrl;
      const scopes = ['https://www.googleapis.com/auth/youtube.readonly'];
      try {
        final authz =
            await account.authorizationClient.authorizeScopes(scopes);
        _accessToken = authz.accessToken;
        _refresher = () async {
          try {
            final a = await account.authorizationClient
                .authorizationForScopes(scopes);
            _accessToken = a?.accessToken;
            return _accessToken;
          } catch (_) {
            return null;
          }
        };
      } catch (_) {}
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyGoogleSignInError(e);
    }
  }

  Future<void> signOut() async {
    _accessToken = null;
    _refresher = null;
    name = email = photoUrl = null;
    try {
      await _ensure();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    notifyListeners();
  }

  Future<String?> token() async {
    if (_accessToken != null) return _accessToken;
    return _refresher?.call();
  }
}

class YouTubeMatcher {
  final GoogleAuth auth;
  final String Function() apiKey;
  final http.Client _client;
  final _cache = <String, String>{};
  YouTubeMatcher(this.auth, this.apiKey, [http.Client? client])
      : _client = client ?? http.Client();

  bool get canMatch => auth.hasYouTubeToken || apiKey().trim().isNotEmpty;

  /// Score a YouTube search result against the catalog track.
  static double scoreResult(String videoTitle, String channel,
      OnlineTrack t) {
    final vt = cleanName(cleanTitle(videoTitle));
    final title = cleanName(cleanTitle(t.title));
    final artist = cleanName(cleanArtist(t.artist));
    var score = 0.0;
    if (vt == title) score += 50;
    if (vt.contains(title)) score += 35;
    if (artist.isNotEmpty && vt.contains(artist)) score += 25;
    final ch = cleanName(channel);
    if (ch.contains(artist) && artist.isNotEmpty) score += 20;
    if (ch.endsWith('vevo') || ch.contains('official')) score += 12;
    if (vt.contains('official audio')) score += 10;
    if (vt.contains('official video') || vt.contains('music video')) {
      score += 6;
    }
    for (final bad in [
      'cover', 'karaoke', 'instrumental', 'sped up', 'slowed', 'remix',
      'live', 'reaction', 'lyrics video', 'bass boosted'
    ]) {
      if (vt.contains(bad) && !title.contains(bad)) score -= 30;
    }
    return score;
  }

  /// Find the official video id, or null (no credentials / no match).
  Future<String?> match(OnlineTrack t) async {
    if (t.youtubeId != null) return t.youtubeId;
    final cached = _cache[t.id];
    if (cached != null) return cached;
    final token = await auth.token();
    final key = apiKey().trim();
    if (token == null && key.isEmpty) return null;
    final query = '${cleanArtist(t.artist)} ${cleanTitle(t.title)} official audio';
    final uri = Uri.https('www.googleapis.com', '/youtube/v3/search', {
      'part': 'snippet',
      'type': 'video',
      'videoEmbeddable': 'true',
      'maxResults': '8',
      'q': query,
      if (token == null) 'key': key,
    });
    final r = await _client.get(uri, headers: {
      'User-Agent': _ua,
      if (token != null) 'Authorization': 'Bearer $token',
    }).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      throw Exception(r.statusCode == 403
          ? 'YouTube quota reached for today. Try again later or add your own API key in Settings.'
          : 'YouTube matching failed (${r.statusCode}).');
    }
    final items =
        ((jsonDecode(r.body)['items'] ?? []) as List).cast<Map<String, dynamic>>();
    String? bestId;
    var bestScore = -1e9;
    for (final item in items) {
      final id = (item['id'] as Map?)?['videoId'] as String?;
      final snip = item['snippet'] as Map<String, dynamic>? ?? {};
      if (id == null) continue;
      final s = scoreResult(
          '${snip['title'] ?? ''}', '${snip['channelTitle'] ?? ''}', t);
      if (s > bestScore) {
        bestScore = s;
        bestId = id;
      }
    }
    if (bestId != null && bestScore >= 35) {
      _cache[t.id] = bestId;
      t.youtubeId = bestId;
      return bestId;
    }
    return null;
  }
}
