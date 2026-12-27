import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lyrics.dart';
import 'matcher.dart';
import 'models.dart';

const kUserAgent = 'SabiPlayMusic/1.0.2 (https://github.com/ola1de)';

/// ---------------------------------------------------------------------------
/// Catalog adapters. Deezer works with no keys; YouTube needs the user's own
/// Data API v3 key; Local serves the user's files. Playback of YouTube items
/// happens ONLY in the official embedded player (see YouTubeScreen).
/// ---------------------------------------------------------------------------
abstract class MusicCatalog {
  Future<List<Track>> searchTracks(String q);
  Future<List<Album>> searchAlbums(String q);
  Future<List<Artist>> searchArtists(String q);
  Future<List<RemotePlaylist>> searchPlaylists(String q);
}

class DeezerCatalog implements MusicCatalog {
  static const _base = 'https://api.deezer.com';
  final http.Client _client;
  DeezerCatalog([http.Client? client]) : _client = client ?? http.Client();

  // Short-lived in-memory cache: screens reopen instantly (native feel)
  // instead of reloading like a web page on every visit.
  final _cache = <String, (DateTime, dynamic)>{};
  static const _ttl = Duration(minutes: 5);

  Future<dynamic> _get(String path) async {
    final hit = _cache[path];
    if (hit != null && DateTime.now().difference(hit.$1) < _ttl) {
      return hit.$2;
    }
    final res = await _client.get(Uri.parse('$_base$path'), headers: {
      'User-Agent': kUserAgent
    }).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('Deezer request failed (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    if (data is Map && data['error'] != null) {
      throw Exception(
          'Deezer: ${(data['error'] as Map)['message'] ?? 'error'}');
    }
    _cache[path] = (DateTime.now(), data);
    return data;
  }

  List<Map<String, dynamic>> _data(dynamic d) => ((d['data'] as List?) ?? [])
      .map((e) => (e as Map).cast<String, dynamic>())
      .toList();

  @override
  Future<List<Track>> searchTracks(String q) async =>
      _data(await _get('/search?q=${Uri.encodeQueryComponent(q)}&limit=30'))
          .map(Track.fromDeezer)
          .toList();

  @override
  Future<List<Album>> searchAlbums(String q) async => _data(
          await _get('/search/album?q=${Uri.encodeQueryComponent(q)}&limit=30'))
      .map(Album.fromDeezer)
      .toList();

  @override
  Future<List<Artist>> searchArtists(String q) async => _data(await _get(
          '/search/artist?q=${Uri.encodeQueryComponent(q)}&limit=30'))
      .map(Artist.fromDeezer)
      .toList();

  @override
  Future<List<RemotePlaylist>> searchPlaylists(String q) async =>
      _data(await _get(
              '/search/playlist?q=${Uri.encodeQueryComponent(q)}&limit=30'))
          .map(RemotePlaylist.fromDeezer)
          .toList();

  Future<List<Track>> chartTracks({int genreId = 0}) async =>
      _data(await _get('/chart/$genreId/tracks?limit=30'))
          .map(Track.fromDeezer)
          .toList();

  Future<List<Album>> chartAlbums() async =>
      _data(await _get('/chart/0/albums?limit=20'))
          .map(Album.fromDeezer)
          .toList();

  Future<List<Artist>> chartArtists({int genreId = 0}) async =>
      _data(await _get('/chart/$genreId/artists?limit=20'))
          .map(Artist.fromDeezer)
          .toList();

  Future<List<Album>> newReleases() async =>
      _data(await _get('/editorial/0/releases?limit=20'))
          .map(Album.fromDeezer)
          .toList();

  Future<List<Map<String, dynamic>>> genres() async =>
      _data(await _get('/genre'));

  Future<List<Track>> artistTop(int artistId) async =>
      _data(await _get('/artist/$artistId/top?limit=20'))
          .map(Track.fromDeezer)
          .toList();

  Future<List<Album>> artistAlbums(int artistId) async =>
      _data(await _get('/artist/$artistId/albums?limit=30'))
          .map(Album.fromDeezer)
          .toList();

  Future<List<Track>> albumTracks(int albumId) async =>
      _data(await _get('/album/$albumId/tracks?limit=100'))
          .map(Track.fromDeezer)
          .toList();

  Future<Album> album(int albumId) async => Album.fromDeezer(
      (await _get('/album/$albumId') as Map).cast<String, dynamic>());

  Future<List<Track>> playlistTracks(int playlistId) async =>
      _data(await _get('/playlist/$playlistId/tracks?limit=100'))
          .map(Track.fromDeezer)
          .toList();

  Future<RemotePlaylist> playlist(int playlistId) async =>
      RemotePlaylist.fromDeezer(
          (await _get('/playlist/$playlistId') as Map).cast<String, dynamic>());
}

/// OAuth access token from direct Google sign-in (headline flow: login,
/// no API-key paste). Set by googleSignIn(); refresher re-authorizes
/// silently when the token expires. API key is optional fallback only.
String? youtubeAccessToken;
Future<String?> Function()? youtubeTokenRefresher;

class YouTubeCatalog implements MusicCatalog {
  final String apiKey;
  YouTubeCatalog([this.apiKey = '']);
  static const _base = 'https://www.googleapis.com/youtube/v3';

  Future<dynamic> _get(String path, {bool retried = false}) async {
    var token = youtubeAccessToken;
    if (token == null && youtubeTokenRefresher != null) {
      token = await youtubeTokenRefresher!();
    }
    final sep = path.contains('?') ? '&' : '?';
    final uri = token != null
        ? Uri.parse('$_base$path')
        : apiKey.isNotEmpty
            ? Uri.parse('$_base$path${sep}key=$apiKey')
            : null;
    if (uri == null) {
      throw Exception(
          'Sign in with Google to play full songs from YouTube — no API key needed. Guest mode still plays Audius, Jamendo and your downloads.');
    }
    final res = await http.get(uri, headers: {
      if (token != null) 'Authorization': 'Bearer $token',
    }).timeout(const Duration(seconds: 20));
    if (res.statusCode == 401 && token != null && !retried) {
      youtubeAccessToken = null;
      if (youtubeTokenRefresher != null) {
        youtubeAccessToken = await youtubeTokenRefresher!();
        if (youtubeAccessToken != null) return _get(path, retried: true);
      }
      throw Exception('Google session expired — sign in again to continue.');
    }
    if (res.statusCode != 200) {
      throw Exception(
          'YouTube API error (${res.statusCode}). ${token != null ? 'Check your Google account/quota.' : 'Check your API key/quota.'}');
    }
    return jsonDecode(res.body);
  }

  /// Signed-in user's own playlists (OAuth youtube.readonly).
  Future<List<RemotePlaylist>> myPlaylists() async {
    final d = await _get(
        '/playlists?part=snippet,contentDetails&mine=true&maxResults=50');
    return ((d['items'] as List?) ?? []).map((e) {
      final m = (e as Map).cast<String, dynamic>();
      final sn = (m['snippet'] as Map).cast<String, dynamic>();
      final thumbs = (sn['thumbnails'] as Map?)?.cast<String, dynamic>() ?? {};
      return RemotePlaylist(
        id: 0,
        title: '${sn['title']}',
        artworkUrl:
            ((thumbs['high'] ?? thumbs['medium']) as Map?)?['url'] as String?,
        trackCount:
            ((m['contentDetails'] as Map?)?['itemCount'] as num?)?.toInt() ?? 0,
        youtubePlaylistId: '${m['id']}',
      );
    }).toList();
  }

  /// Liked Music (LM), falling back to Liked videos (LL). Signed-in only.
  Future<List<ImportedItem>> likedMusic() async {
    try {
      return await playlistItems('LM');
    } catch (_) {
      return playlistItems('LL');
    }
  }

  @override
  Future<List<Track>> searchTracks(String q) async {
    final d = await _get(
        '/search?part=snippet&type=video&videoCategoryId=10&maxResults=25&q=${Uri.encodeQueryComponent(q)}');
    return ((d['items'] as List?) ?? []).map((e) {
      final m = (e as Map).cast<String, dynamic>();
      final sn = (m['snippet'] as Map).cast<String, dynamic>();
      final thumbs = (sn['thumbnails'] as Map?)?.cast<String, dynamic>() ?? {};
      final vid = '${(m['id'] as Map)['videoId']}';
      return Track(
        id: 'yt-$vid',
        title: '${sn['title']}',
        artist: '${sn['channelTitle']}',
        artworkUrl:
            ((thumbs['high'] ?? thumbs['medium']) as Map?)?['url'] as String?,
        source: TrackSource.youtube,
        youtubeId: vid,
      );
    }).toList();
  }

  /// Import a YouTube playlist (OAuth token after Google login, or optional API key).
  Future<List<ImportedItem>> playlistItems(String playlistId) async {
    final items = <ImportedItem>[];
    String? pageToken;
    for (var page = 0; page < 4; page++) {
      final d = await _get(
          '/playlistItems?part=snippet&maxResults=50&playlistId=$playlistId${pageToken != null ? '&pageToken=$pageToken' : ''}');
      for (final e in (d['items'] as List?) ?? []) {
        final sn = ((e as Map)['snippet'] as Map).cast<String, dynamic>();
        var title = '${sn['title']}';
        var artist = '${sn['videoOwnerChannelTitle'] ?? ''}';
        if (title == 'Private video' || title == 'Deleted video') continue;
        if (title.contains(' - ')) {
          final parts = title.split(' - ');
          artist = parts.first.trim();
          title = parts.sublist(1).join(' - ').trim();
        }
        items.add(ImportedItem(title, artist));
      }
      pageToken = d['nextPageToken'] as String?;
      if (pageToken == null) break;
    }
    return items;
  }

  @override
  Future<List<Album>> searchAlbums(String q) async => [];
  @override
  Future<List<Artist>> searchArtists(String q) async => [];
  @override
  Future<List<RemotePlaylist>> searchPlaylists(String q) async => [];
}

/// LRCLIB synced/plain lyrics. Real timestamped data only — never faked.
class LyricsService {
  Future<File> _cacheFile(Track t) async {
    final dir = await getApplicationDocumentsDirectory();
    final d = Directory('${dir.path}/lyrics');
    if (!await d.exists()) await d.create(recursive: true);
    return File(
        '${d.path}/${t.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.json');
  }

  Future<LyricsResult> fetch(Track t) async {
    try {
      final cache = await _cacheFile(t);
      if (await cache.exists()) {
        final j =
            jsonDecode(await cache.readAsString()) as Map<String, dynamic>;
        return LyricsResult(
          synced: parseLrc('${j['synced'] ?? ''}'),
          plain: j['plain'] as String?,
          source: 'LRCLIB (cached offline)',
        );
      }
    } catch (_) {}
    final result = await _fetchOnline(t);
    if (!result.isEmpty) {
      try {
        final cache = await _cacheFile(t);
        await cache.writeAsString(jsonEncode({
          'synced': result.synced
              .map((l) =>
                  '[${l.time.inMinutes.toString().padLeft(2, '0')}:${(l.time.inSeconds % 60).toString().padLeft(2, '0')}.${(l.time.inMilliseconds % 1000).toString().padLeft(3, '0')}]${l.text}')
              .join('\n'),
          'plain': result.plain,
        }));
      } catch (_) {}
    }
    return result;
  }

  Future<LyricsResult> _fetchOnline(Track t) async {
    final headers = {'User-Agent': kUserAgent};
    try {
      final cleanTitle = t.title
          .replaceAll(
              RegExp(r'\((feat|ft|featuring)[^)]*\)', caseSensitive: false), '')
          .replaceAll(
              RegExp(r'\[(feat|ft|featuring)[^\]]*\]', caseSensitive: false),
              '')
          .trim();
      final params = {
        'artist_name': t.artist,
        'track_name': cleanTitle,
        if (t.album.isNotEmpty) 'album_name': t.album,
        if (t.durationSec > 0) 'duration': '${t.durationSec}',
      };
      final uri = Uri.https('lrclib.net', '/api/get', params);
      var res = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        return _fromJson(jsonDecode(res.body) as Map<String, dynamic>);
      }
      // Fallback: search, pick closest duration.
      final sUri = Uri.https('lrclib.net', '/api/search',
          {'track_name': cleanTitle, 'artist_name': t.artist});
      res = await http
          .get(sUri, headers: headers)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final list =
            (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
        if (list.isNotEmpty) {
          double rank(Map<String, dynamic> j) {
            final durDiff =
                (((j['duration'] as num?)?.toDouble() ?? 0) - t.durationSec)
                    .abs();
            final titleSim = matchScore(
                ImportedItem(cleanTitle, t.artist),
                Track(
                    id: 'x',
                    title: '${j['trackName'] ?? ''}',
                    artist: '${j['artistName'] ?? ''}'));
            final syncedBonus =
                (j['syncedLyrics'] as String?)?.isNotEmpty == true ? 0 : 30;
            return durDiff + syncedBonus - (titleSim * 20);
          }

          list.sort((a, b) => rank(a).compareTo(rank(b)));
          return _fromJson(list.first);
        }
      }
    } catch (_) {
      // fall through to empty result
    }
    return const LyricsResult();
  }

  LyricsResult _fromJson(Map<String, dynamic> j) {
    final syncedRaw = j['syncedLyrics'] as String?;
    return LyricsResult(
      synced: syncedRaw != null ? parseLrc(syncedRaw) : const [],
      plain: j['plainLyrics'] as String?,
    );
  }
}

/// ---------------------------------------------------------------------------
/// Local-first library store: playlists, liked, history, local files,
/// settings. Persisted as JSON in the app documents folder + SharedPreferences.
/// ---------------------------------------------------------------------------
class LibraryStore extends ChangeNotifier {
  List<Playlist> playlists = [];
  List<Track> liked = [];
  List<Track> history = [];
  List<Track> localTracks = [];
  List<Album> savedAlbums = [];
  List<String> searchHistory = [];
  Map<String, int> playCounts = {};
  Map<String, double> lyricsOffsets = {};

  // Settings
  bool darkTheme = true;
  String themeMode = 'dark'; // dark | light | system
  int accentColor = 0xFFFF5C39;
  bool dynamicAccent = false;
  int? dynamicAccentValue; // runtime only, from current artwork
  String appIcon = 'coral'; // coral | teal | gold | violet | light
  String navIconStyle = 'filled'; // filled | outline
  double fontScale = 1.0;
  bool compactDensity = false;
  String playerStyle = 'rounded'; // rounded | circle | square
  String miniPlayerStyle = 'glass'; // glass | solid
  double lyricsFontSize = 20;
  bool lyricsHighlightAccent = true;
  int startTab = 0;
  bool wifiOnlyDownloads = false;
  bool preferAdFreeSources = true;
  List<String> homeSections = [
    'continue',
    'mixes',
    'playlists',
    'trending',
    'releases',
    'artists',
    'genres'
  ];
  Set<String> hiddenHomeSections = {};
  bool onboarded = false;
  String youtubeApiKey = '';
  String jamendoClientId = '';
  String supabaseUrl = '';
  String supabaseAnonKey = '';
  String syncId = '';
  String? googleName;
  String? googlePhotoUrl;
  String? googleEmail;
  double defaultSpeed = 1.0;
  double volume = 1.0;

  bool loaded = false;
  void refresh() => notifyListeners();
  File? _file;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    darkTheme = prefs.getBool('darkTheme') ?? true;
    themeMode = prefs.getString('themeMode') ?? (darkTheme ? 'dark' : 'light');
    accentColor = prefs.getInt('accentColor') ?? 0xFFFF5C39;
    dynamicAccent = prefs.getBool('dynamicAccent') ?? false;
    appIcon = prefs.getString('appIcon') ?? 'coral';
    navIconStyle = prefs.getString('navIconStyle') ?? 'filled';
    fontScale = prefs.getDouble('fontScale') ?? 1.0;
    compactDensity = prefs.getBool('compactDensity') ?? false;
    playerStyle = prefs.getString('playerStyle') ?? 'rounded';
    miniPlayerStyle = prefs.getString('miniPlayerStyle') ?? 'glass';
    lyricsFontSize = prefs.getDouble('lyricsFontSize') ?? 20;
    lyricsHighlightAccent = prefs.getBool('lyricsHighlightAccent') ?? true;
    startTab = prefs.getInt('startTab') ?? 0;
    wifiOnlyDownloads = prefs.getBool('wifiOnlyDownloads') ?? false;
    preferAdFreeSources = prefs.getBool('preferAdFreeSources') ?? true;
    homeSections = prefs.getStringList('homeSections') ?? homeSections;
    hiddenHomeSections =
        (prefs.getStringList('hiddenHomeSections') ?? []).toSet();
    onboarded = prefs.getBool('onboarded') ?? false;
    youtubeApiKey = prefs.getString('youtubeApiKey') ?? '';
    jamendoClientId = prefs.getString('jamendoClientId') ?? '';
    supabaseUrl = prefs.getString('supabaseUrl') ?? '';
    supabaseAnonKey = prefs.getString('supabaseAnonKey') ?? '';
    syncId = prefs.getString('syncId') ?? '';
    googleName = prefs.getString('googleName');
    googlePhotoUrl = prefs.getString('googlePhotoUrl');
    googleEmail = prefs.getString('googleEmail');
    defaultSpeed = prefs.getDouble('defaultSpeed') ?? 1.0;
    volume = prefs.getDouble('volume') ?? 1.0;
    searchHistory = prefs.getStringList('searchHistory') ?? [];
    try {
      lyricsOffsets =
          ((jsonDecode(prefs.getString('lyricsOffsets') ?? '{}') as Map))
              .map((k, v) => MapEntry('$k', (v as num).toDouble()));
    } catch (_) {}

    final dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/sabiplay_library.json');
    if (await _file!.exists()) {
      try {
        final j =
            jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        applyLibraryJson(j);
      } catch (_) {}
    }
    loaded = true;
    notifyListeners();
  }

  void applyLibraryJson(Map<String, dynamic> j) {
    playlists = ((j['playlists'] as List?) ?? [])
        .map((e) => Playlist.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    liked = ((j['liked'] as List?) ?? [])
        .map((e) => Track.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    history = ((j['history'] as List?) ?? [])
        .map((e) => Track.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    localTracks = ((j['localTracks'] as List?) ?? [])
        .map((e) => Track.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    savedAlbums = ((j['savedAlbums'] as List?) ?? [])
        .map((e) => Album.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    playCounts = ((j['playCounts'] as Map?) ?? {})
        .map((k, v) => MapEntry('$k', (v as num).toInt()));
  }

  Map<String, dynamic> libraryJson() => {
        'app': 'SabiPlay Music',
        'version': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        'playlists': playlists.map((p) => p.toJson()).toList(),
        'liked': liked.map((t) => t.toJson()).toList(),
        'history': history.map((t) => t.toJson()).toList(),
        'localTracks': localTracks.map((t) => t.toJson()).toList(),
        'savedAlbums': savedAlbums.map((a) => a.toJson()).toList(),
        'playCounts': playCounts,
      };

  Future<void> save() async {
    if (_file != null) {
      await _file!.writeAsString(jsonEncode(libraryJson()));
    }
    notifyListeners();
  }

  Future<void> saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('darkTheme', darkTheme);
    await prefs.setString('themeMode', themeMode);
    await prefs.setInt('accentColor', accentColor);
    await prefs.setBool('dynamicAccent', dynamicAccent);
    await prefs.setString('appIcon', appIcon);
    await prefs.setString('navIconStyle', navIconStyle);
    await prefs.setDouble('fontScale', fontScale);
    await prefs.setBool('compactDensity', compactDensity);
    await prefs.setString('playerStyle', playerStyle);
    await prefs.setString('miniPlayerStyle', miniPlayerStyle);
    await prefs.setDouble('lyricsFontSize', lyricsFontSize);
    await prefs.setBool('lyricsHighlightAccent', lyricsHighlightAccent);
    await prefs.setInt('startTab', startTab);
    await prefs.setBool('wifiOnlyDownloads', wifiOnlyDownloads);
    await prefs.setBool('preferAdFreeSources', preferAdFreeSources);
    await prefs.setStringList('homeSections', homeSections);
    await prefs.setStringList(
        'hiddenHomeSections', hiddenHomeSections.toList());
    await prefs.setBool('onboarded', onboarded);
    await prefs.setString('youtubeApiKey', youtubeApiKey);
    await prefs.setString('jamendoClientId', jamendoClientId);
    await prefs.setString('supabaseUrl', supabaseUrl);
    await prefs.setString('supabaseAnonKey', supabaseAnonKey);
    await prefs.setString('syncId', syncId);
    if (googleName != null) await prefs.setString('googleName', googleName!);
    if (googlePhotoUrl != null) {
      await prefs.setString('googlePhotoUrl', googlePhotoUrl!);
    } else {
      await prefs.remove('googlePhotoUrl');
    }
    if (googleName == null) await prefs.remove('googleName');
    if (googleEmail == null) await prefs.remove('googleEmail');
    if (googleEmail != null) await prefs.setString('googleEmail', googleEmail!);
    await prefs.setDouble('defaultSpeed', defaultSpeed);
    await prefs.setDouble('volume', volume);
    await prefs.setStringList('searchHistory', searchHistory);
    await prefs.setString('lyricsOffsets', jsonEncode(lyricsOffsets));
    notifyListeners();
  }

  // --- Liked / history / stats ---
  bool isLiked(Track t) => liked.any((e) => e.id == t.id);
  Future<void> toggleLike(Track t) async {
    if (isLiked(t)) {
      liked.removeWhere((e) => e.id == t.id);
    } else {
      liked.insert(0, t);
    }
    await save();
  }

  Future<void> recordPlay(Track t) async {
    history.removeWhere((e) => e.id == t.id);
    history.insert(0, t);
    if (history.length > 100) history = history.sublist(0, 100);
    playCounts[t.id] = (playCounts[t.id] ?? 0) + 1;
    await save();
  }

  int get totalPlays => playCounts.values.fold(0, (a, b) => a + b);
  String? get topArtist {
    final counts = <String, int>{};
    for (final t in [...liked, ...history]) {
      counts[t.artist] = (counts[t.artist] ?? 0) + (playCounts[t.id] ?? 1);
    }
    if (counts.isEmpty) return null;
    return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  /// Daily mixes generated locally from liked + history (seeded by date).
  List<List<Track>> dailyMixes() {
    final pool = <String, Track>{};
    for (final t in [...liked, ...history, ...localTracks]) {
      pool[t.id] = t;
    }
    final all = pool.values.where((t) => t.playableUri != null).toList();
    if (all.length < 4) return [];
    final now = DateTime.now();
    final mixes = <List<Track>>[];
    for (var i = 0; i < 3; i++) {
      final shuffled = List.of(all)
        ..shuffle(
            Random(now.year * 10000 + now.month * 100 + now.day + i * 7919));
      mixes.add(shuffled.take(20).toList());
    }
    return mixes;
  }

  // --- Playlists ---
  String newId() => 'pl-${DateTime.now().microsecondsSinceEpoch}';
  Future<Playlist> createPlaylist(String name,
      {String description = '',
      List<Track>? tracks,
      String? artworkUrl}) async {
    final p = Playlist(
        id: newId(),
        name: name,
        description: description,
        tracks: tracks ?? [],
        artworkUrl: artworkUrl);
    playlists.insert(0, p);
    await save();
    return p;
  }

  Future<void> deletePlaylist(Playlist p) async {
    playlists.removeWhere((e) => e.id == p.id);
    await save();
  }

  Future<bool> addToPlaylist(Playlist p, Track t) async {
    if (p.tracks.any((e) => e.id == t.id)) return false;
    p.tracks.add(t);
    p.updatedAt = DateTime.now();
    await save();
    return true;
  }

  Future<void> addSearch(String q) async {
    searchHistory.remove(q);
    searchHistory.insert(0, q);
    if (searchHistory.length > 20) searchHistory = searchHistory.sublist(0, 20);
    await saveSettings();
  }

  // --- Offline / local files ---
  Future<Directory> offlineDir() async {
    final dir = await getApplicationDocumentsDirectory();
    final d = Directory('${dir.path}/offline');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Copy a user-picked audio file into app storage for offline playback.
  Future<Track> importLocalFile(String sourcePath) async {
    final dir = await offlineDir();
    final name = sourcePath.split(Platform.pathSeparator).last;
    var dest = File('${dir.path}/$name');
    if (await dest.exists()) {
      dest = File('${dir.path}/${DateTime.now().millisecondsSinceEpoch}_$name');
    }
    await File(sourcePath).copy(dest.path);
    final base = name.replaceAll(RegExp(r'\.[^.]+$'), '');
    var title = base, artist = 'Local file';
    if (base.contains(' - ')) {
      final parts = base.split(' - ');
      artist = parts.first.trim();
      title = parts.sublist(1).join(' - ').trim();
    }
    final t = Track(
      id: 'local-${dest.path.hashCode}',
      title: title,
      artist: artist,
      localPath: dest.path,
      source: TrackSource.local,
    );
    localTracks.insert(0, t);
    await save();
    return t;
  }

  /// Batch-import every audio file in a folder (recursive).
  Future<int> importFolder(String folderPath) async {
    const exts = {'.mp3', '.m4a', '.aac', '.flac', '.wav', '.ogg', '.opus'};
    var count = 0;
    await for (final e in Directory(folderPath).list(recursive: true)) {
      if (e is File && exts.any((x) => e.path.toLowerCase().endsWith(x))) {
        await importLocalFile(e.path);
        count++;
      }
    }
    return count;
  }

  Future<int> offlineBytes() async {
    var total = 0;
    for (final t in localTracks) {
      if (t.localPath != null) {
        final f = File(t.localPath!);
        if (await f.exists()) total += await f.length();
      }
    }
    return total;
  }

  Future<void> deleteLocal(Track t) async {
    if (t.localPath != null) {
      final f = File(t.localPath!);
      if (await f.exists()) await f.delete();
    }
    localTracks.removeWhere((e) => e.id == t.id);
    await save();
  }

  // --- Optional Supabase sync (user's own project; local-first) ---
  bool get syncConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty && syncId.isNotEmpty;

  Map<String, String> get _syncHeaders => {
        'apikey': supabaseAnonKey,
        'Authorization': 'Bearer $supabaseAnonKey',
        'Content-Type': 'application/json',
      };

  Future<void> syncPush() async {
    if (!syncConfigured)
      throw Exception('Set Supabase URL, anon key and sync ID first.');
    final uri = Uri.parse(
        '${supabaseUrl.replaceAll(RegExp(r'/$'), '')}/rest/v1/library_sync');
    final res = await http
        .post(uri,
            headers: {..._syncHeaders, 'Prefer': 'resolution=merge-duplicates'},
            body: jsonEncode({
              'id': syncId,
              'data': libraryJson(),
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            }))
        .timeout(const Duration(seconds: 25));
    if (res.statusCode >= 300) {
      throw Exception('Sync push failed (${res.statusCode}): ${res.body}');
    }
  }

  Future<void> syncPull() async {
    if (!syncConfigured)
      throw Exception('Set Supabase URL, anon key and sync ID first.');
    final uri = Uri.parse(
        '${supabaseUrl.replaceAll(RegExp(r'/$'), '')}/rest/v1/library_sync?id=eq.${Uri.encodeQueryComponent(syncId)}&select=data');
    final res = await http
        .get(uri, headers: _syncHeaders)
        .timeout(const Duration(seconds: 25));
    if (res.statusCode >= 300) {
      throw Exception('Sync pull failed (${res.statusCode}): ${res.body}');
    }
    final list = jsonDecode(res.body) as List;
    if (list.isEmpty)
      throw Exception('No synced library found for this sync ID yet.');
    applyLibraryJson(
        ((list.first as Map)['data'] as Map).cast<String, dynamic>());
    await save();
  }
}

final store = LibraryStore();
DeezerCatalog deezer = DeezerCatalog();
LyricsService lyricsService = LyricsService();

/// Available after direct Google login (OAuth token) OR with the optional
/// API-key fallback. Null in pure guest mode with neither.
YouTubeCatalog? get youtubeCatalog => (youtubeAccessToken != null ||
        youtubeTokenRefresher != null ||
        store.googleEmail != null ||
        store.youtubeApiKey.isNotEmpty)
    ? YouTubeCatalog(store.youtubeApiKey)
    : null;

/// ---------------------------------------------------------------------------
/// Audius: free legal full-song streams via the public API (no key needed).
/// ---------------------------------------------------------------------------
class AudiusPlaylist {
  final String id;
  final String title;
  final String? artworkUrl;
  final int trackCount;
  final String creator;
  const AudiusPlaylist(
      {required this.id,
      required this.title,
      this.artworkUrl,
      this.trackCount = 0,
      this.creator = ''});
}

class AudiusCatalog implements MusicCatalog {
  static const _base = 'https://api.audius.co/v1';
  static const _app = 'app_name=SabiPlayMusic';

  /// Genre shelves for discovery (Audius genre names).
  static const genres = [
    'Afrobeats',
    'Hip-Hop/Rap',
    'R&B/Soul',
    'Electronic',
    'Pop',
    'Latin',
    'Reggae',
    'Rock',
    'Jazz',
    'Classical',
  ];

  Track _track(Map<String, dynamic> j) {
    final user = (j['user'] as Map?)?.cast<String, dynamic>() ?? {};
    final art = (j['artwork'] as Map?)?.cast<String, dynamic>() ?? {};
    final id = '${j['id']}';
    return Track(
      id: 'audius-$id',
      title: '${j['title'] ?? 'Unknown title'}',
      artist: '${user['name'] ?? 'Unknown artist'}',
      album: '${j['album'] ?? ''}',
      artworkUrl:
          (art['1000x1000'] ?? art['480x480'] ?? art['150x150']) as String?,
      durationSec: (j['duration'] as num?)?.toInt() ?? 0,
      streamUrl: '$_base/tracks/$id/stream?$_app',
      source: TrackSource.audius,
      verified: user['is_verified'] == true,
      genre: '${j['genre'] ?? ''}',
      year: '${j['release_date'] ?? ''}'.split('-').first,
    );
  }

  Future<List<Track>> _list(String path) async {
    final res = await http.get(Uri.parse('$_base$path'), headers: {
      'User-Agent': kUserAgent
    }).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200)
      throw Exception('Audius request failed (${res.statusCode})');
    final data = (jsonDecode(res.body)['data'] as List?) ?? [];
    return data
        .map((e) => (e as Map).cast<String, dynamic>())
        // Respect artist API-access opt-outs: only streamable tracks.
        .where((j) => j['is_streamable'] != false)
        .map(_track)
        .toList();
  }

  Future<List<Track>> trending({String? genre, bool verifiedOnly = false}) async {
    final g = genre == null
        ? ''
        : '&genre=${Uri.encodeQueryComponent(genre)}';
    final tracks = await _list('/tracks/trending?$_app&limit=50$g');
    final filtered =
        verifiedOnly ? tracks.where((t) => t.verified).toList() : tracks;
    return filtered.take(25).toList();
  }

  Future<List<AudiusPlaylist>> trendingPlaylists() async {
    final res = await http.get(
        Uri.parse('$_base/playlists/trending?$_app&limit=20'),
        headers: {'User-Agent': kUserAgent}).timeout(
        const Duration(seconds: 20));
    if (res.statusCode != 200) return [];
    final data = (jsonDecode(res.body)['data'] as List?) ?? [];
    return data.map((e) {
      final j = (e as Map).cast<String, dynamic>();
      final art = (j['artwork'] as Map?)?.cast<String, dynamic>() ?? {};
      final user = (j['user'] as Map?)?.cast<String, dynamic>() ?? {};
      return AudiusPlaylist(
        id: '${j['id']}',
        title: '${j['playlist_name'] ?? 'Audius playlist'}',
        artworkUrl:
            (art['1000x1000'] ?? art['480x480'] ?? art['150x150']) as String?,
        trackCount: ((j['tracks'] as List?) ?? []).length,
        creator: '${user['name'] ?? ''}',
      );
    }).toList();
  }

  Future<List<Track>> playlistTracks(String playlistId) async {
    final res = await http.get(
        Uri.parse('$_base/playlists/$playlistId?$_app'),
        headers: {'User-Agent': kUserAgent}).timeout(
        const Duration(seconds: 20));
    if (res.statusCode != 200) return [];
    final data = (jsonDecode(res.body)['data'] as List?) ?? [];
    if (data.isEmpty) return [];
    final first = (data.first as Map).cast<String, dynamic>();
    final tracks = (first['tracks'] as List?) ?? [];
    return tracks
        .map((e) => (e as Map).cast<String, dynamic>())
        .where((j) => j['is_streamable'] != false)
        .map(_track)
        .toList();
  }

  @override
  Future<List<Track>> searchTracks(String q) =>
      _list('/tracks/search?$_app&query=${Uri.encodeQueryComponent(q)}');
  @override
  Future<List<Album>> searchAlbums(String q) async => [];
  @override
  Future<List<Artist>> searchArtists(String q) async => [];
  @override
  Future<List<RemotePlaylist>> searchPlaylists(String q) async => [];
}

/// Jamendo: full streams, needs the user's free client_id (Settings).
class JamendoCatalog implements MusicCatalog {
  final String clientId;
  JamendoCatalog(this.clientId);
  @override
  Future<List<Track>> searchTracks(String q) async {
    final uri = Uri.parse(
        'https://api.jamendo.com/v3.0/tracks/?client_id=$clientId&format=json&limit=25&search=${Uri.encodeQueryComponent(q)}&audioformat=mp32&include=musicinfo+licenses');
    final res = await http.get(uri, headers: {
      'User-Agent': kUserAgent
    }).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200)
      throw Exception('Jamendo request failed (${res.statusCode})');
    final results = (jsonDecode(res.body)['results'] as List?) ?? [];
    return results.map((e) {
      final j = (e as Map).cast<String, dynamic>();
      return Track(
        id: 'jamendo-${j['id']}',
        title: '${j['name']}',
        artist: '${j['artist_name']}',
        album: '${j['album_name'] ?? ''}',
        artworkUrl: j['album_image'] as String?,
        durationSec: (j['duration'] as num?)?.toInt() ?? 0,
        streamUrl: j['audio'] as String?,
        downloadUrl: (j['audiodownload_allowed'] == true)
            ? j['audiodownload'] as String?
            : null,
        source: TrackSource.jamendo,
        // Jamendo requires attribution + licence display (CC, non-commercial
        // free tier). Surfaced in player details; see Settings note.
        license: '${j['license_ccurl'] ?? 'Creative Commons (Jamendo)'}',
        year: '${j['releasedate'] ?? ''}'.split('-').first,
      );
    }).toList();
  }

  @override
  Future<List<Album>> searchAlbums(String q) async => [];
  @override
  Future<List<Artist>> searchArtists(String q) async => [];
  @override
  Future<List<RemotePlaylist>> searchPlaylists(String q) async => [];
}

/// Internet Archive: public-domain / openly licensed audio, direct streams.
class ArchiveCatalog implements MusicCatalog {
  @override
  Future<List<Track>> searchTracks(String q) async {
    // Strict licence filter: Creative Commons / public-domain items only.
    // Uncleared mainstream re-uploads on Archive are never surfaced.
    final query = Uri.encodeQueryComponent(
        '($q) AND mediatype:audio AND (licenseurl:*creativecommons.org* OR licenseurl:*publicdomain*)');
    final uri = Uri.parse(
        'https://archive.org/advancedsearch.php?q=$query&fl[]=identifier&fl[]=title&fl[]=creator&fl[]=licenseurl&rows=8&output=json');
    final res = await http.get(uri, headers: {
      'User-Agent': kUserAgent
    }).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) return [];
    final docs = ((jsonDecode(res.body)['response']?['docs'] as List?) ?? []);
    final tracks = await Future.wait(docs.map((d) async {
      final j = (d as Map).cast<String, dynamic>();
      final id = '${j['identifier']}';
      try {
        final meta = await http
            .get(Uri.parse('https://archive.org/metadata/$id'), headers: {
          'User-Agent': kUserAgent
        }).timeout(const Duration(seconds: 15));
        if (meta.statusCode != 200) return null;
        final files = ((jsonDecode(meta.body)['files'] as List?) ?? []);
        for (final f in files) {
          final name = '${(f as Map)['name']}';
          if (name.toLowerCase().endsWith('.mp3') ||
              name.toLowerCase().endsWith('.ogg')) {
            return Track(
              id: 'archive-$id',
              title: '${j['title'] ?? name}',
              artist: '${j['creator'] ?? 'Internet Archive'}',
              artworkUrl: 'https://archive.org/services/img/$id',
              streamUrl:
                  'https://archive.org/download/$id/${Uri.encodeComponent(name)}',
              source: TrackSource.archive,
              license: '${j['licenseurl'] ?? 'Creative Commons / public domain'}',
            );
          }
        }
      } catch (_) {}
      return null;
    }));
    return tracks.whereType<Track>().toList();
  }

  @override
  Future<List<Album>> searchAlbums(String q) async => [];
  @override
  Future<List<Artist>> searchArtists(String q) async => [];
  @override
  Future<List<RemotePlaylist>> searchPlaylists(String q) async => [];
}

ArchiveCatalog archiveCatalog = ArchiveCatalog();

AudiusCatalog audius = AudiusCatalog();
JamendoCatalog? get jamendoCatalog => store.jamendoClientId.isEmpty
    ? null
    : JamendoCatalog(store.jamendoClientId);

/// Audiomack provider slot. The Audiomack Data API (OAuth 1.0a consumer
/// key/secret, official streaming_url) is the strongest legal route to
/// mainstream Afrobeats full songs, but keys require Audiomack approval —
/// a parent/user decision, not shipped code. This slot defines the exact
/// integration point: once keys are granted, implement [MusicCatalog]
/// here (search/charts/genres, request streaming_url just before play,
/// label tracks TrackSource.audiomack) and add it to findAdFreeMatch
/// priority ahead of YouTube. Until then it stays inert: no unofficial
/// endpoints, no scraping.
class AudiomackCatalog implements MusicCatalog {
  final String consumerKey;
  final String consumerSecret;
  const AudiomackCatalog(
      {required this.consumerKey, required this.consumerSecret});
  bool get isConfigured => consumerKey.isNotEmpty && consumerSecret.isNotEmpty;
  @override
  Future<List<Track>> searchTracks(String q) async => [];
  @override
  Future<List<Album>> searchAlbums(String q) async => [];
  @override
  Future<List<Artist>> searchArtists(String q) async => [];
  @override
  Future<List<RemotePlaylist>> searchPlaylists(String q) async => [];
}

/// Null until Audiomack grants consumer keys (see AudiomackCatalog).
AudiomackCatalog? get audiomackCatalog => null;

/// Spotube-style source priority, legal sources only: local/downloaded,
/// Audius and Jamendo direct audio before the official YouTube embed.
String sourceLabel(Track t) {
  if (t.isLocal) return 'Offline • ad-free';
  return switch (t.source) {
    TrackSource.audius => 'Audius • ad-free',
    TrackSource.jamendo => 'Jamendo • ad-free',
    TrackSource.archive => 'Internet Archive • ad-free',
    TrackSource.audiomack => 'Audiomack • ad-free',
    TrackSource.youtube => 'YouTube • ads may show',
    TrackSource.local => 'Offline • ad-free',
    _ => 'Full song',
  };
}

/// Short, never-truncated label for the player header.
String playerHeaderLabel(Track t,
    {required bool native, required bool hasVideo}) {
  if (native) return sourceLabel(t);
  if (hasVideo) return 'YouTube';
  if (t.album.isNotEmpty && t.album.length <= 24) return t.album;
  return 'Now playing';
}

String _normMatch(String v) => v
    .toLowerCase()
    .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

int adFreeMatchScore(Track wanted, Track candidate) {
  if (candidate.playableUri == null) return -1;
  final wt = _normMatch(wanted.title), ct = _normMatch(candidate.title);
  final wa = _normMatch(wanted.artist), ca = _normMatch(candidate.artist);
  var score = 0;
  if (wt == ct)
    score += 60;
  else if (ct.contains(wt) || wt.contains(ct)) score += 35;
  if (wa == ca)
    score += 40;
  else if (ca.contains(wa) || wa.contains(ca)) score += 20;
  if (wanted.durationSec > 0 && candidate.durationSec > 0) {
    final diff = (wanted.durationSec - candidate.durationSec).abs();
    if (diff <= 5)
      score += 10;
    else if (diff > 45) score -= 25;
  }
  return score;
}

Future<Track?> findAdFreeMatch(Track wanted) async {
  if (!store.preferAdFreeSources || wanted.playableUri != null) return null;
  final local = store.localTracks
      .where((t) => adFreeMatchScore(wanted, t) >= 70)
      .toList()
    ..sort((a, b) =>
        adFreeMatchScore(wanted, b).compareTo(adFreeMatchScore(wanted, a)));
  if (local.isNotEmpty) return local.first;
  final searches = <Future<List<Track>>>[
    audius.searchTracks('${wanted.artist} ${wanted.title}'),
    archiveCatalog.searchTracks('${wanted.artist} ${wanted.title}'),
    if (jamendoCatalog != null)
      jamendoCatalog!.searchTracks('${wanted.artist} ${wanted.title}'),
  ];
  final results =
      await Future.wait(searches.map((f) => f.catchError((_) => <Track>[])));
  final candidates = results.expand((e) => e).toList()
    ..sort((a, b) =>
        adFreeMatchScore(wanted, b).compareTo(adFreeMatchScore(wanted, a)));
  if (candidates.isEmpty || adFreeMatchScore(wanted, candidates.first) < 70) {
    return null;
  }
  final m = candidates.first;
  // Keep catalog identity/artwork; borrow only the lawful direct stream.
  return Track(
    id: wanted.id,
    title: wanted.title,
    artist: wanted.artist,
    album: wanted.album.isNotEmpty ? wanted.album : m.album,
    artworkUrl: wanted.artworkUrl ?? m.artworkUrl,
    durationSec: wanted.durationSec > 0 ? wanted.durationSec : m.durationSec,
    streamUrl: m.streamUrl,
    downloadUrl: m.downloadUrl,
    source: m.source,
    genre: wanted.genre.isNotEmpty ? wanted.genre : m.genre,
    year: wanted.year.isNotEmpty ? wanted.year : m.year,
    isrc: wanted.isrc,
  );
}

/// ---------------------------------------------------------------------------
/// Automatic metadata enrichment: iTunes Search (artwork/year/genre) +
/// MusicBrainz (ISRC/year), cached on device. No manual entry needed.
/// ---------------------------------------------------------------------------
class MetadataService {
  Future<File> _cacheFile(String id) async {
    final dir = await getApplicationDocumentsDirectory();
    final d = Directory('${dir.path}/metadata');
    if (!await d.exists()) await d.create(recursive: true);
    return File(
        '${d.path}/${id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.json');
  }

  Future<Track> enrich(Track t) async {
    try {
      final cache = await _cacheFile(t.id);
      if (await cache.exists()) {
        final j =
            jsonDecode(await cache.readAsString()) as Map<String, dynamic>;
        return t.copyWith(
          artworkUrl: (j['artworkUrl'] as String?) ?? t.artworkUrl,
          album: (j['album'] as String?)?.isNotEmpty == true
              ? j['album'] as String
              : t.album,
          genre: (j['genre'] as String?) ?? t.genre,
          year: (j['year'] as String?) ?? t.year,
          isrc: (j['isrc'] as String?) ?? t.isrc,
          youtubeId: (j['youtubeId'] as String?) ?? t.youtubeId,
        );
      }
    } catch (_) {}
    var out = t;
    // iTunes Search: hi-res artwork, album, genre, year.
    try {
      final uri = Uri.parse(
          'https://itunes.apple.com/search?term=${Uri.encodeQueryComponent('${t.artist} ${t.title}')}&media=music&limit=1');
      final res = await http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final results = (jsonDecode(res.body)['results'] as List?) ?? [];
        if (results.isNotEmpty) {
          final j = (results.first as Map).cast<String, dynamic>();
          final art =
              (j['artworkUrl100'] as String?)?.replaceAll('100x100', '600x600');
          out = out.copyWith(
            artworkUrl: art ?? out.artworkUrl,
            album:
                out.album.isEmpty ? '${j['collectionName'] ?? ''}' : out.album,
            genre: '${j['primaryGenreName'] ?? ''}',
            year: '${j['releaseDate'] ?? ''}'.split('-').first,
          );
        }
      }
    } catch (_) {}
    // MusicBrainz: ISRC + first release year.
    try {
      final q = Uri.encodeQueryComponent(
          'recording:"${t.title}" AND artist:"${t.artist}"');
      final res = await http.get(
        Uri.parse(
            'https://musicbrainz.org/ws/2/recording/?query=$q&fmt=json&limit=1'),
        headers: {'User-Agent': kUserAgent},
      ).timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final recs = (jsonDecode(res.body)['recordings'] as List?) ?? [];
        if (recs.isNotEmpty) {
          final j = (recs.first as Map).cast<String, dynamic>();
          final isrcs = (j['isrcs'] as List?) ?? [];
          out = out.copyWith(
            isrc: isrcs.isNotEmpty ? '${isrcs.first}' : out.isrc,
            year: out.year.isEmpty
                ? '${j['first-release-date'] ?? ''}'.split('-').first
                : out.year,
          );
          // Guest keyless matching: MusicBrainz URL relations often link
          // the official YouTube video for a recording.
          final mbid = '${j['id'] ?? ''}';
          if (out.youtubeId == null && mbid.isNotEmpty) {
            try {
              final r2 = await http.get(
                Uri.parse(
                    'https://musicbrainz.org/ws/2/recording/$mbid?inc=url-rels&fmt=json'),
                headers: {'User-Agent': kUserAgent},
              ).timeout(const Duration(seconds: 12));
              if (r2.statusCode == 200) {
                final rels = (jsonDecode(r2.body)['relations'] as List?) ?? [];
                for (final rel in rels) {
                  final url =
                      '${((rel as Map)['url'] as Map?)?['resource'] ?? ''}';
                  final m = RegExp(
                          r'youtube\.com/watch\?v=([\w-]{6,})|youtu\.be/([\w-]{6,})')
                      .firstMatch(url);
                  final vid = m?.group(1) ?? m?.group(2);
                  if (vid != null) {
                    out = out.copyWith(youtubeId: vid);
                    break;
                  }
                }
              }
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    try {
      final cache = await _cacheFile(t.id);
      await cache.writeAsString(jsonEncode({
        'artworkUrl': out.artworkUrl,
        'album': out.album,
        'genre': out.genre,
        'year': out.year,
        'isrc': out.isrc,
        'youtubeId': out.youtubeId,
      }));
    } catch (_) {}
    return out;
  }

  Future<void> cacheYoutubeId(Track t, String videoId) async {
    try {
      final cache = await _cacheFile(t.id);
      Map<String, dynamic> j = {};
      if (await cache.exists()) {
        j = jsonDecode(await cache.readAsString()) as Map<String, dynamic>;
      }
      j['youtubeId'] = videoId;
      await cache.writeAsString(jsonEncode(j));
    } catch (_) {}
  }
}

final metadataService = MetadataService();

/// ---------------------------------------------------------------------------
/// Download manager for user-supplied authorized direct audio URLs.
/// Progress, pause/resume (HTTP Range), cancel, retry. Never downloads
/// YouTube/Deezer catalog streams.
/// ---------------------------------------------------------------------------
enum DownloadState { queued, downloading, paused, done, failed, cancelled }

class DownloadTask {
  final String id;
  String title;
  String artist;
  final String url;
  final String? artworkUrl;
  DownloadState state = DownloadState.queued;
  double progress = 0;
  int received = 0;
  int total = 0;
  String? filePath;
  String? error;
  DownloadTask({
    required this.id,
    required this.title,
    required this.artist,
    required this.url,
    this.artworkUrl,
  });
}

class DownloadManager extends ChangeNotifier {
  final List<DownloadTask> tasks = [];
  final Map<String, http.Client> _clients = {};
  final Map<String, bool> _pauseFlags = {};

  Future<bool> _wifiOk() async {
    if (!store.wifiOnlyDownloads) return true;
    try {
      final interfaces = await NetworkInterface.list();
      return interfaces.any((i) =>
          i.name.startsWith('wlan') ||
          i.name.startsWith('eth') ||
          i.name.startsWith('en'));
    } catch (_) {
      return true;
    }
  }

  Future<DownloadTask> add(String url,
      {String title = '', String artist = ''}) async {
    final name = Uri.parse(url).pathSegments.isNotEmpty
        ? Uri.decodeComponent(Uri.parse(url).pathSegments.last)
        : 'download.mp3';
    final task = DownloadTask(
      id: 'dl-${DateTime.now().microsecondsSinceEpoch}',
      title:
          title.isNotEmpty ? title : name.replaceAll(RegExp(r'\.[^.]+$'), ''),
      artist: artist.isNotEmpty ? artist : 'Downloaded file',
      url: url,
    );
    tasks.insert(0, task);
    notifyListeners();
    unawaited(_run(task));
    return task;
  }

  Future<void> _run(DownloadTask task) async {
    if (!await _wifiOk()) {
      task.state = DownloadState.failed;
      task.error =
          'Wi-Fi only is on and no Wi-Fi/Ethernet connection was found.';
      notifyListeners();
      return;
    }
    final dir = await store.offlineDir();
    final ext = task.url.contains('.')
        ? task.url.split('.').last.split('?').first
        : 'mp3';
    final safe = task.title.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '');
    final file = File('${dir.path}/$safe.$ext');
    final part = File('${file.path}.part');
    task.filePath = file.path;
    task.state = DownloadState.downloading;
    task.error = null;
    _pauseFlags[task.id] = false;
    notifyListeners();
    final client = http.Client();
    _clients[task.id] = client;
    try {
      var existing = await part.exists() ? await part.length() : 0;
      final req = http.Request('GET', Uri.parse(task.url));
      if (existing > 0) req.headers['Range'] = 'bytes=$existing-';
      final res = await client.send(req);
      if (res.statusCode != 200 && res.statusCode != 206) {
        throw Exception('Server returned ${res.statusCode}');
      }
      if (res.statusCode == 200) existing = 0; // server ignored Range
      task.total = existing + (res.contentLength ?? 0);
      task.received = existing;
      final sink =
          part.openWrite(mode: existing > 0 ? FileMode.append : FileMode.write);
      await for (final chunk in res.stream) {
        if (_pauseFlags[task.id] == true) {
          await sink.close();
          task.state = DownloadState.paused;
          notifyListeners();
          return;
        }
        sink.add(chunk);
        task.received += chunk.length;
        task.progress = task.total > 0 ? task.received / task.total : 0;
        notifyListeners();
      }
      await sink.close();
      if (await file.exists()) await file.delete();
      await part.rename(file.path);
      task.state = DownloadState.done;
      task.progress = 1;
      final track = Track(
        id: 'local-${file.path.hashCode}',
        title: task.title,
        artist: task.artist,
        localPath: file.path,
        artworkUrl: task.artworkUrl,
        source: TrackSource.local,
        downloadUrl: task.url,
      );
      store.localTracks.insert(0, track);
      await store.save();
    } catch (e) {
      if (task.state != DownloadState.cancelled) {
        task.state = DownloadState.failed;
        task.error = '$e';
      }
    } finally {
      client.close();
      _clients.remove(task.id);
      notifyListeners();
    }
  }

  void pause(DownloadTask task) => _pauseFlags[task.id] = true;
  void resume(DownloadTask task) => unawaited(_run(task));
  void retry(DownloadTask task) => unawaited(_run(task));
  Future<void> cancel(DownloadTask task) async {
    task.state = DownloadState.cancelled;
    _clients[task.id]?.close();
    notifyListeners();
  }
}

final downloadManager = DownloadManager();
