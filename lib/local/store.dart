import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lyrics.dart';
import 'models.dart';
import 'tags.dart';

const _mediaChannel = MethodChannel('ng.olawande.sabiplay/media');

class AppStore extends ChangeNotifier {
  SharedPreferences? _p;
  List<Track> tracks = [];
  List<Playlist> playlists = [];
  Set<String> liked = {};
  List<String> history = [];
  List<PlayEvent> events = [];
  List<String> folders = []; // watched folders (desktop / imported)
  bool scanning = false;
  bool permissionDenied = false;
  String scanMessage = '';

  // settings
  String themeMode = 'dark'; // dark|light|system
  int accent = 0xFFFF5A3C;
  bool dynamicAccent = false;
  String iconVariant = 'default';
  double fontScale = 1.0;
  bool autoLyrics = true;
  bool lyricsWifiOnly = false;
  bool backupTags = true;
  double speed = 1.0;
  bool crossfade = false;

  final Map<String, LyricsResult> _lyricsCache = {};
  final Map<String, double> lyricsOffset = {};
  final Set<String> lyricsMissing = {};

  Track? byId(String id) {
    for (final t in tracks) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    final p = _p!;
    themeMode = p.getString('v2.themeMode') ?? 'dark';
    accent = p.getInt('v2.accent') ?? accent;
    dynamicAccent = p.getBool('v2.dynamicAccent') ?? false;
    iconVariant = p.getString('v2.icon') ?? 'default';
    fontScale = p.getDouble('v2.fontScale') ?? 1.0;
    autoLyrics = p.getBool('v2.autoLyrics') ?? true;
    lyricsWifiOnly = p.getBool('v2.lyricsWifiOnly') ?? false;
    backupTags = p.getBool('v2.backupTags') ?? true;
    speed = p.getDouble('v2.speed') ?? 1.0;
    crossfade = p.getBool('v2.crossfade') ?? false;
    liked = (p.getStringList('v2.liked') ?? []).toSet();
    history = p.getStringList('v2.history') ?? [];
    folders = p.getStringList('v2.folders') ?? [];
    try {
      playlists = (jsonDecode(p.getString('v2.playlists') ?? '[]') as List)
          .map((e) => Playlist.fromJson(e as Map<String, dynamic>))
          .toList();
      events = (jsonDecode(p.getString('v2.events') ?? '[]') as List)
          .map((e) => PlayEvent.fromJson(e as Map<String, dynamic>))
          .toList();
      final off = jsonDecode(p.getString('v2.lyricsOffset') ?? '{}')
          as Map<String, dynamic>;
      off.forEach((k, v) => lyricsOffset[k] = (v as num).toDouble());
      lyricsMissing.addAll(p.getStringList('v2.lyricsMissing') ?? []);
    } catch (_) {}
    await _loadLyricsCache();
    notifyListeners();
  }

  Future<File> _cacheFile(String name) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$name');
  }

  Future<void> _loadLyricsCache() async {
    try {
      final f = await _cacheFile('lyrics_cache.json');
      if (await f.exists()) {
        final map = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        map.forEach((k, v) =>
            _lyricsCache[k] = LyricsResult.fromJson(v as Map<String, dynamic>));
      }
    } catch (_) {}
  }

  Future<void> _saveLyricsCache() async {
    try {
      final f = await _cacheFile('lyrics_cache.json');
      await f.writeAsString(jsonEncode(
          _lyricsCache.map((k, v) => MapEntry(k, v.toJson()))));
    } catch (_) {}
  }

  void saveSettings() {
    final p = _p;
    if (p == null) return;
    p.setString('v2.themeMode', themeMode);
    p.setInt('v2.accent', accent);
    p.setBool('v2.dynamicAccent', dynamicAccent);
    p.setString('v2.icon', iconVariant);
    p.setDouble('v2.fontScale', fontScale);
    p.setBool('v2.autoLyrics', autoLyrics);
    p.setBool('v2.lyricsWifiOnly', lyricsWifiOnly);
    p.setBool('v2.backupTags', backupTags);
    p.setDouble('v2.speed', speed);
    p.setBool('v2.crossfade', crossfade);
    notifyListeners();
  }

  void saveUserData() {
    final p = _p;
    if (p == null) return;
    p.setStringList('v2.liked', liked.toList());
    p.setStringList('v2.history', history.take(200).toList());
    p.setStringList('v2.folders', folders);
    p.setString('v2.playlists',
        jsonEncode(playlists.map((e) => e.toJson()).toList()));
    p.setString(
        'v2.events', jsonEncode(events.map((e) => e.toJson()).toList()));
    p.setString('v2.lyricsOffset', jsonEncode(lyricsOffset));
    p.setStringList('v2.lyricsMissing', lyricsMissing.toList());
    notifyListeners();
  }

  // ---------- Library scanning ----------
  Future<void> scan() async {
    if (scanning) return;
    scanning = true;
    scanMessage = 'Scanning your music…';
    notifyListeners();
    final found = <String, Track>{};
    try {
      if (Platform.isAndroid) {
        final granted =
            await _mediaChannel.invokeMethod<bool>('requestAudioPermission') ??
                false;
        permissionDenied = !granted;
        if (granted) {
          final rows = await _mediaChannel.invokeListMethod<dynamic>('queryAudio') ?? [];
          for (final r in rows) {
            final m = Map<String, dynamic>.from(r as Map);
            final t = Track(
              id: m['uri'] as String,
              uri: m['uri'] as String,
              path: (m['path'] as String?)?.isEmpty ?? true ? null : m['path'] as String,
              title: (m['title'] ?? 'Unknown') as String,
              artist: (m['artist'] ?? 'Unknown artist') as String,
              album: (m['album'] ?? 'Unknown album') as String,
              genre: (m['genre'] ?? '') as String,
              year: (m['year'] ?? 0) as int,
              trackNo: (m['track'] ?? 0) as int,
              durationMs: (m['duration'] ?? 0) as int,
              dateAdded: ((m['dateAdded'] ?? 0) as int) * 1000,
              sizeBytes: (m['size'] ?? 0) as int,
              albumId: (m['albumId'] ?? 0) as int,
              format: ((m['mime'] ?? '') as String).split('/').last,
            );
            if (t.durationMs >= 5000) found[t.id] = t;
          }
        }
      }
      for (final folder in folders) {
        await _scanFolder(folder, found);
      }
      if (!Platform.isAndroid && folders.isEmpty) {
        scanMessage = 'Add a music folder to build your library.';
      }
      tracks = found.values.toList()
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      _migrateLegacy();
      scanMessage = tracks.isEmpty
          ? (permissionDenied
              ? 'Music permission denied. Grant it to see your songs.'
              : 'No songs found yet.')
          : '${tracks.length} songs';
    } catch (e) {
      scanMessage = 'Scan failed: $e';
    }
    scanning = false;
    notifyListeners();
    if (autoLyrics) fetchMissingLyrics();
  }

  static const _exts = {'.mp3', '.flac', '.m4a', '.aac', '.ogg', '.opus', '.wav', '.wma'};

  Future<void> _scanFolder(String folder, Map<String, Track> found) async {
    final dir = Directory(folder);
    if (!await dir.exists()) return;
    await for (final e in dir.list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final lower = e.path.toLowerCase();
      if (!_exts.any(lower.endsWith)) continue;
      if (found.containsKey(e.path)) continue;
      try {
        final stat = await e.stat();
        final bytes = await _readHead(e, 512 * 1024);
        final tags = readTags(bytes, e.path);
        final name = e.path.replaceAll('\\', '/').split('/').last;
        final base = name.substring(0, name.lastIndexOf('.'));
        var title = tags.title, artist = tags.artist;
        if (title.isEmpty) {
          final parts = base.split(' - ');
          if (parts.length >= 2) {
            artist = artist.isEmpty ? parts.first.trim() : artist;
            title = parts.sublist(1).join(' - ').trim();
          } else {
            title = base;
          }
        }
        found[e.path] = Track(
          id: e.path,
          path: e.path,
          title: title,
          artist: artist.isEmpty ? 'Unknown artist' : artist,
          album: tags.album.isEmpty ? 'Unknown album' : tags.album,
          albumArtist: tags.albumArtist,
          genre: tags.genre,
          composer: tags.composer,
          year: tags.year,
          trackNo: tags.trackNo,
          discNo: tags.discNo,
          dateAdded: stat.modified.millisecondsSinceEpoch,
          sizeBytes: stat.size,
          format: detectFormat(bytes, e.path),
        );
      } catch (_) {}
    }
  }

  Future<Uint8List> _readHead(File f, int max) async {
    final raf = await f.open();
    try {
      final len = await raf.length();
      return await raf.read(len < max ? len : max);
    } finally {
      await raf.close();
    }
  }

  /// Best-effort import of v1 liked/playlists/history by title match.
  void _migrateLegacy() {
    final p = _p;
    if (p == null || p.getBool('v2.migrated') == true) return;
    try {
      final byTitle = <String, Track>{};
      for (final t in tracks) {
        byTitle[cleanName('${t.title} ${t.artist}')] = t;
        byTitle[cleanName(t.title)] = t;
      }
      for (final key in p.getKeys()) {
        if (key.startsWith('v2.')) continue;
        final v = p.get(key);
        final text = v is String ? v : (v is List ? v.join(' ') : '');
        if (text.isEmpty) continue;
        final lowerKey = key.toLowerCase();
        if (!lowerKey.contains('liked') &&
            !lowerKey.contains('playlist') &&
            !lowerKey.contains('history')) {
          continue;
        }
        for (final entry in byTitle.entries) {
          if (entry.key.length > 3 &&
              cleanName(text).contains(entry.key)) {
            if (lowerKey.contains('liked')) liked.add(entry.value.id);
            if (lowerKey.contains('history') &&
                !history.contains(entry.value.id)) {
              history.add(entry.value.id);
            }
          }
        }
      }
    } catch (_) {}
    p.setBool('v2.migrated', true);
    saveUserData();
  }

  Future<Uint8List?> artwork(Track t) async {
    try {
      if (Platform.isAndroid && t.albumId > 0) {
        final bytes = await _mediaChannel
            .invokeMethod<Uint8List>('albumArt', {'albumId': t.albumId});
        if (bytes != null && bytes.isNotEmpty) return bytes;
      }
      final bytes = await readTrackBytes(t, headOnly: true);
      if (bytes != null) return readTags(bytes, t.path ?? t.id).artwork;
    } catch (_) {}
    return null;
  }

  Future<Uint8List?> readTrackBytes(Track t, {bool headOnly = false}) async {
    try {
      if (t.path != null && await File(t.path!).exists()) {
        final f = File(t.path!);
        return headOnly ? await _readHead(f, 1024 * 1024) : await f.readAsBytes();
      }
      if (Platform.isAndroid && t.uri != null) {
        return await _mediaChannel.invokeMethod<Uint8List>(
            'readBytes', {'uri': t.uri, 'headOnly': headOnly});
      }
    } catch (_) {}
    return null;
  }

  /// Write tag-edited bytes back. Returns null on success, error text else.
  Future<String?> writeTrackBytes(Track t, Uint8List bytes) async {
    try {
      if (backupTags) {
        final original = await readTrackBytes(t);
        if (original != null) {
          final dir = await getApplicationDocumentsDirectory();
          final backupDir = Directory('${dir.path}/tag_backups');
          await backupDir.create(recursive: true);
          final safe = t.title.replaceAll(RegExp(r'[^\w ]'), '').trim();
          await File('${backupDir.path}/$safe-${DateTime.now().millisecondsSinceEpoch}.bak')
              .writeAsBytes(original);
        }
      }
      if (t.path != null && !Platform.isAndroid) {
        final tmp = File('${t.path}.sabiplay-tmp');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(t.path!);
        return null;
      }
      if (Platform.isAndroid && t.uri != null) {
        final ok = await _mediaChannel
            .invokeMethod<bool>('writeBytes', {'uri': t.uri, 'bytes': bytes});
        return ok == true
            ? null
            : 'Android did not grant write access to this file.';
      }
      if (t.path != null) {
        final tmp = File('${t.path}.sabiplay-tmp');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(t.path!);
        return null;
      }
      return 'Cannot locate this file for writing.';
    } catch (e) {
      return 'Write failed: $e';
    }
  }

  // ---------- Lyrics ----------
  LyricsResult? cachedLyrics(Track t) => _lyricsCache[t.id];

  Future<LyricsResult?> lyricsFor(Track t, {bool force = false}) async {
    if (!force && _lyricsCache.containsKey(t.id)) return _lyricsCache[t.id];
    // 1. embedded
    try {
      final bytes = await readTrackBytes(t, headOnly: true);
      if (bytes != null) {
        final tags = readTags(bytes, t.path ?? t.id);
        if (tags.lyrics.trim().isNotEmpty) {
          final res = fromText(tags.lyrics, 'embedded');
          _lyricsCache[t.id] = res;
          _saveLyricsCache();
          return res;
        }
      }
    } catch (_) {}
    // 2. .lrc sidecar
    if (t.path != null) {
      try {
        final base = t.path!.substring(0, t.path!.lastIndexOf('.'));
        for (final ext in ['.lrc', '.LRC', '.txt']) {
          final f = File('$base$ext');
          if (await f.exists()) {
            final res = fromText(await f.readAsString(), 'sidecar');
            _lyricsCache[t.id] = res;
            _saveLyricsCache();
            return res;
          }
        }
      } catch (_) {}
    }
    // 3. LRCLIB
    final res = await fetchLrclib(t);
    if (res != null && !res.isEmpty) {
      _lyricsCache[t.id] = res;
      lyricsMissing.remove(t.id);
      _saveLyricsCache();
      saveUserData();
      return res;
    }
    lyricsMissing.add(t.id);
    saveUserData();
    return null;
  }

  void setLyrics(Track t, LyricsResult res) {
    _lyricsCache[t.id] = res;
    lyricsMissing.remove(t.id);
    _saveLyricsCache();
    saveUserData();
    notifyListeners();
  }

  bool _fetchingLyrics = false;
  int lyricsProgress = 0, lyricsTotal = 0;
  Future<void> fetchMissingLyrics() async {
    if (_fetchingLyrics || tracks.isEmpty) return;
    _fetchingLyrics = true;
    final queue = tracks
        .where((t) =>
            !_lyricsCache.containsKey(t.id) && !lyricsMissing.contains(t.id))
        .toList();
    lyricsTotal = queue.length;
    lyricsProgress = 0;
    notifyListeners();
    for (final t in queue) {
      if (!autoLyrics) break;
      await lyricsFor(t);
      lyricsProgress++;
      if (lyricsProgress % 5 == 0) notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    _fetchingLyrics = false;
    notifyListeners();
  }

  int get lyricsReadyCount =>
      tracks.where((t) => _lyricsCache.containsKey(t.id)).length;

  // ---------- User data ops ----------
  void toggleLiked(Track t) {
    liked.contains(t.id) ? liked.remove(t.id) : liked.add(t.id);
    saveUserData();
  }

  void recordHistory(String id) {
    history.remove(id);
    history.insert(0, id);
    saveUserData();
  }

  void recordEvent(PlayEvent e) {
    events.add(e);
    if (events.length > 20000) events = events.sublist(events.length - 20000);
    saveUserData();
  }

  Playlist createPlaylist(String name) {
    final pl = Playlist(
        DateTime.now().millisecondsSinceEpoch.toString(), name, []);
    playlists.add(pl);
    saveUserData();
    return pl;
  }

  Map<String, int> playCounts() {
    final m = <String, int>{};
    for (final e in events) {
      if (e.listenedSec >= 5) m[e.trackId] = (m[e.trackId] ?? 0) + 1;
    }
    return m;
  }

  String exportBackup() => jsonEncode({
        'app': 'SabiPlay Music', 'version': 2,
        'playlists': playlists.map((e) => e.toJson()).toList(),
        'liked': liked.toList(), 'history': history,
        'events': events.map((e) => e.toJson()).toList(),
        'lyricsOffset': lyricsOffset,
      });

  bool importBackup(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      playlists = ((j['playlists'] ?? []) as List)
          .map((e) => Playlist.fromJson(e as Map<String, dynamic>))
          .toList();
      liked = ((j['liked'] ?? []) as List).cast<String>().toSet();
      history = ((j['history'] ?? []) as List).cast<String>();
      events = ((j['events'] ?? []) as List)
          .map((e) => PlayEvent.fromJson(e as Map<String, dynamic>))
          .toList();
      saveUserData();
      return true;
    } catch (_) {
      return false;
    }
  }
}
