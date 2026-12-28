import 'dart:convert';

class Track {
  String id; // content uri or file path
  String title, artist, album, albumArtist, genre, composer;
  int year, trackNo, discNo, durationMs, dateAdded, sizeBytes;
  String? path; // filesystem path when known
  String? uri; // android content uri
  int albumId;
  String format;
  Track({
    required this.id,
    required this.title,
    this.artist = 'Unknown artist',
    this.album = 'Unknown album',
    this.albumArtist = '',
    this.genre = '',
    this.composer = '',
    this.year = 0,
    this.trackNo = 0,
    this.discNo = 0,
    this.durationMs = 0,
    this.dateAdded = 0,
    this.sizeBytes = 0,
    this.path,
    this.uri,
    this.albumId = 0,
    this.format = '',
  });
  String get folder {
    final p = path ?? id;
    final i = p.replaceAll('\\', '/').lastIndexOf('/');
    return i > 0 ? p.substring(0, i) : 'Device music';
  }

  String get folderName {
    final f = folder.replaceAll('\\', '/');
    return f.split('/').last.isEmpty ? f : f.split('/').last;
  }

  Duration get duration => Duration(milliseconds: durationMs);
  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'artist': artist, 'album': album,
        'albumArtist': albumArtist, 'genre': genre, 'composer': composer,
        'year': year, 'trackNo': trackNo, 'discNo': discNo,
        'durationMs': durationMs, 'dateAdded': dateAdded,
        'sizeBytes': sizeBytes, 'path': path, 'uri': uri,
        'albumId': albumId, 'format': format,
      };
  factory Track.fromJson(Map<String, dynamic> j) => Track(
        id: j['id'] as String,
        title: (j['title'] ?? 'Unknown') as String,
        artist: (j['artist'] ?? 'Unknown artist') as String,
        album: (j['album'] ?? 'Unknown album') as String,
        albumArtist: (j['albumArtist'] ?? '') as String,
        genre: (j['genre'] ?? '') as String,
        composer: (j['composer'] ?? '') as String,
        year: (j['year'] ?? 0) as int,
        trackNo: (j['trackNo'] ?? 0) as int,
        discNo: (j['discNo'] ?? 0) as int,
        durationMs: (j['durationMs'] ?? 0) as int,
        dateAdded: (j['dateAdded'] ?? 0) as int,
        sizeBytes: (j['sizeBytes'] ?? 0) as int,
        path: j['path'] as String?,
        uri: j['uri'] as String?,
        albumId: (j['albumId'] ?? 0) as int,
        format: (j['format'] ?? '') as String,
      );
  Track copy() => Track.fromJson(toJson());
}

class Playlist {
  String id, name;
  List<String> trackIds;
  String folder;
  Playlist(this.id, this.name, this.trackIds, {this.folder = ''});
  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'trackIds': trackIds, 'folder': folder};
  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
      j['id'] as String,
      j['name'] as String,
      ((j['trackIds'] ?? []) as List).cast<String>(),
      folder: (j['folder'] ?? '') as String);
}

class PlayEvent {
  String trackId, title, artist, album, genre;
  int ts; // epoch ms, start
  int listenedSec;
  bool completed, skipped;
  PlayEvent(this.trackId, this.title, this.artist, this.album, this.genre,
      this.ts, this.listenedSec, this.completed, this.skipped);
  Map<String, dynamic> toJson() => {
        't': trackId, 'ti': title, 'ar': artist, 'al': album, 'g': genre,
        'ts': ts, 's': listenedSec, 'c': completed, 'k': skipped
      };
  factory PlayEvent.fromJson(Map<String, dynamic> j) => PlayEvent(
      j['t'] as String,
      (j['ti'] ?? '') as String,
      (j['ar'] ?? '') as String,
      (j['al'] ?? '') as String,
      (j['g'] ?? '') as String,
      j['ts'] as int,
      (j['s'] ?? 0) as int,
      j['c'] == true,
      j['k'] == true);
}

String fmtDur(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  return '$m:${s.toString().padLeft(2, '0')}';
}

String cleanName(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ')
    .replaceAll(RegExp(r'feat\.?.*|ft\.?.*'), ' ')
    .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String encodeJson(Object o) => jsonEncode(o);
