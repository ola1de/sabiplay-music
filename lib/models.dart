import 'dart:convert';

/// Core data models for SabiPlay Music.
enum TrackSource {
  deezer,
  local,
  youtube,
  imported,
  audius,
  jamendo,
  archive,
  audiomack // provider slot: activates once Audiomack grants API keys
}

class Track {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String? artworkUrl;
  final int durationSec;
  final String? previewUrl; // Deezer 30s preview (labelled in UI)
  final String? localPath; // user-owned audio file on device
  final String? youtubeId; // played only via official embedded player
  final TrackSource source;
  final String? downloadUrl; // user-supplied authorized direct audio URL
  final String?
      streamUrl; // legal full-stream URL (Audius/Jamendo/local server)
  final String genre;
  final String year;
  final String isrc;
  final int? artistId;
  final int? albumId;
  final bool verified; // verified artist on the source platform (Audius)
  final String license; // CC/PD licence label where the source requires it

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    this.album = '',
    this.artworkUrl,
    this.durationSec = 0,
    this.previewUrl,
    this.localPath,
    this.youtubeId,
    this.source = TrackSource.deezer,
    this.downloadUrl,
    this.streamUrl,
    this.genre = '',
    this.year = '',
    this.isrc = '',
    this.artistId,
    this.albumId,
    this.verified = false,
    this.license = '',
  });

  /// Deezer previews are no longer a listening mode (full-song-first).
  bool get isPreview => false;
  bool get hasFullAudio => localPath != null || streamUrl != null;
  bool get isLocal => localPath != null;
  bool get isYoutube => source == TrackSource.youtube && youtubeId != null;

  /// URI the native player can play directly (local file or preview stream).
  /// YouTube tracks intentionally return null: they play only in the
  /// official embedded player.
  String? get playableUri {
    if (localPath != null) return Uri.file(localPath!).toString();
    return streamUrl;
  }

  String get durationLabel {
    if (durationSec <= 0) return '';
    final m = durationSec ~/ 60;
    final s = (durationSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Track copyWith(
          {String? youtubeId,
          String? artworkUrl,
          String? localPath,
          String? album,
          String? genre,
          String? year,
          String? isrc,
          int? durationSec}) =>
      Track(
        id: id,
        title: title,
        artist: artist,
        album: album ?? this.album,
        artworkUrl: artworkUrl ?? this.artworkUrl,
        durationSec: durationSec ?? this.durationSec,
        previewUrl: previewUrl,
        localPath: localPath ?? this.localPath,
        youtubeId: youtubeId ?? this.youtubeId,
        downloadUrl: downloadUrl,
        streamUrl: streamUrl,
        genre: genre ?? this.genre,
        year: year ?? this.year,
        isrc: isrc ?? this.isrc,
        source: source,
        artistId: artistId,
        albumId: albumId,
        verified: verified,
        license: license,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'artworkUrl': artworkUrl,
        'durationSec': durationSec,
        'previewUrl': previewUrl,
        'localPath': localPath,
        'youtubeId': youtubeId,
        'downloadUrl': downloadUrl,
        'streamUrl': streamUrl,
        'genre': genre,
        'year': year,
        'isrc': isrc,
        'source': source.name,
        'artistId': artistId,
        'albumId': albumId,
        'verified': verified,
        'license': license,
      };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        id: '${j['id']}',
        title: '${j['title'] ?? 'Unknown title'}',
        artist: '${j['artist'] ?? 'Unknown artist'}',
        album: '${j['album'] ?? ''}',
        artworkUrl: j['artworkUrl'] as String?,
        durationSec: (j['durationSec'] as num?)?.toInt() ?? 0,
        previewUrl: j['previewUrl'] as String?,
        localPath: j['localPath'] as String?,
        youtubeId: j['youtubeId'] as String?,
        downloadUrl: j['downloadUrl'] as String?,
        streamUrl: j['streamUrl'] as String?,
        genre: '${j['genre'] ?? ''}',
        year: '${j['year'] ?? ''}',
        isrc: '${j['isrc'] ?? ''}',
        source: TrackSource.values.firstWhere(
          (e) => e.name == j['source'],
          orElse: () => TrackSource.imported,
        ),
        artistId: (j['artistId'] as num?)?.toInt(),
        albumId: (j['albumId'] as num?)?.toInt(),
        verified: j['verified'] == true,
        license: '${j['license'] ?? ''}',
      );

  factory Track.fromDeezer(Map<String, dynamic> j) {
    final artist = (j['artist'] as Map?)?.cast<String, dynamic>() ?? {};
    final album = (j['album'] as Map?)?.cast<String, dynamic>() ?? {};
    return Track(
      id: 'dz-${j['id']}',
      title: '${j['title'] ?? 'Unknown title'}',
      artist: '${artist['name'] ?? 'Unknown artist'}',
      album: '${album['title'] ?? ''}',
      artworkUrl: (album['cover_big'] ?? album['cover_medium']) as String?,
      durationSec: (j['duration'] as num?)?.toInt() ?? 0,
      previewUrl: j['preview'] as String?,
      source: TrackSource.deezer,
      artistId: (artist['id'] as num?)?.toInt(),
      albumId: (album['id'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) => other is Track && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class Album {
  final int id;
  final String title;
  final String artist;
  final String? artworkUrl;
  final int trackCount;
  final String releaseDate;
  const Album({
    required this.id,
    required this.title,
    required this.artist,
    this.artworkUrl,
    this.trackCount = 0,
    this.releaseDate = '',
  });
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'artworkUrl': artworkUrl,
        'trackCount': trackCount,
        'releaseDate': releaseDate,
      };
  factory Album.fromJson(Map<String, dynamic> j) => Album(
        id: (j['id'] as num).toInt(),
        title: '${j['title']}',
        artist: '${j['artist']}',
        artworkUrl: j['artworkUrl'] as String?,
        trackCount: (j['trackCount'] as num?)?.toInt() ?? 0,
        releaseDate: '${j['releaseDate'] ?? ''}',
      );
  factory Album.fromDeezer(Map<String, dynamic> j) {
    final artist = (j['artist'] as Map?)?.cast<String, dynamic>() ?? {};
    return Album(
      id: (j['id'] as num).toInt(),
      title: '${j['title'] ?? 'Unknown album'}',
      artist: '${artist['name'] ?? ''}',
      artworkUrl: (j['cover_big'] ?? j['cover_medium']) as String?,
      trackCount: (j['nb_tracks'] as num?)?.toInt() ?? 0,
      releaseDate: '${j['release_date'] ?? ''}',
    );
  }
  @override
  bool operator ==(Object other) => other is Album && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class Artist {
  final int id;
  final String name;
  final String? pictureUrl;
  final int fans;
  const Artist(
      {required this.id, required this.name, this.pictureUrl, this.fans = 0});
  factory Artist.fromDeezer(Map<String, dynamic> j) => Artist(
        id: (j['id'] as num).toInt(),
        name: '${j['name'] ?? 'Unknown artist'}',
        pictureUrl: (j['picture_big'] ?? j['picture_medium']) as String?,
        fans: (j['nb_fan'] as num?)?.toInt() ?? 0,
      );
}

class RemotePlaylist {
  final int id;
  final String title;
  final String? artworkUrl;
  final int trackCount;
  final String creator;
  final String? youtubePlaylistId;
  const RemotePlaylist({
    required this.id,
    required this.title,
    this.artworkUrl,
    this.trackCount = 0,
    this.creator = '',
    this.youtubePlaylistId,
  });
  factory RemotePlaylist.fromDeezer(Map<String, dynamic> j) {
    final user = (j['user'] as Map?)?.cast<String, dynamic>() ?? {};
    return RemotePlaylist(
      id: (j['id'] as num).toInt(),
      title: '${j['title'] ?? 'Playlist'}',
      artworkUrl: (j['picture_big'] ?? j['picture_medium']) as String?,
      trackCount: (j['nb_tracks'] as num?)?.toInt() ?? 0,
      creator: '${user['name'] ?? ''}',
    );
  }
}

class Playlist {
  String id;
  String name;
  String description;
  String? artworkUrl; // network URL or local file path
  List<Track> tracks;
  DateTime createdAt;
  DateTime updatedAt;
  bool isPublic;

  Playlist({
    required this.id,
    required this.name,
    this.description = '',
    this.artworkUrl,
    List<Track>? tracks,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.isPublic = false,
  })  : tracks = tracks ?? [],
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  String? get cover =>
      artworkUrl ?? (tracks.isNotEmpty ? tracks.first.artworkUrl : null);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'artworkUrl': artworkUrl,
        'tracks': tracks.map((t) => t.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'isPublic': isPublic,
      };

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        id: '${j['id']}',
        name: '${j['name'] ?? 'Playlist'}',
        description: '${j['description'] ?? ''}',
        artworkUrl: j['artworkUrl'] as String?,
        tracks: ((j['tracks'] as List?) ?? [])
            .map((e) => Track.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        createdAt: DateTime.tryParse('${j['createdAt']}') ?? DateTime.now(),
        updatedAt: DateTime.tryParse('${j['updatedAt']}') ?? DateTime.now(),
        isPublic: j['isPublic'] == true,
      );

  String exportJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  String exportCsv() {
    String esc(String s) => '"${s.replaceAll('"', '""')}"';
    final b = StringBuffer('title,artist,album,durationSec,source\n');
    for (final t in tracks) {
      b.writeln(
          '${esc(t.title)},${esc(t.artist)},${esc(t.album)},${t.durationSec},${t.source.name}');
    }
    return b.toString();
  }
}

/// Pure playlist operations (unit-tested).
class PlaylistOps {
  static Playlist duplicate(Playlist p, String newId) => Playlist(
        id: newId,
        name: '${p.name} (copy)',
        description: p.description,
        artworkUrl: p.artworkUrl,
        tracks: List.of(p.tracks),
        isPublic: p.isPublic,
      );

  /// Merge [b] into [a], skipping tracks already present. Returns count added.
  static int mergeInto(Playlist a, Playlist b) {
    final ids = a.tracks.map((t) => t.id).toSet();
    var added = 0;
    for (final t in b.tracks) {
      if (ids.add(t.id)) {
        a.tracks.add(t);
        added++;
      }
    }
    a.updatedAt = DateTime.now();
    return added;
  }

  static void sortBy(Playlist p, String key) {
    switch (key) {
      case 'title':
        p.tracks.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case 'artist':
        p.tracks.sort(
            (a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
        break;
      case 'duration':
        p.tracks.sort((a, b) => a.durationSec.compareTo(b.durationSec));
        break;
    }
    p.updatedAt = DateTime.now();
  }

  static int dedupe(Playlist p) {
    final seen = <String>{};
    final before = p.tracks.length;
    p.tracks.removeWhere((t) => !seen.add(t.id));
    return before - p.tracks.length;
  }
}
