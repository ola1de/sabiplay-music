import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../local/models.dart';
import '../local/player.dart';
import '../local/player_screen.dart';
import '../local/stats.dart';
import '../local/store.dart';
import '../local/ui.dart';
import 'online.dart';

/// Online playback controller: official YouTube embed, always visible
/// while playing. Song view = artwork hero; Video view = the embed.
/// Pressing play in Song view switches to Video (never hidden playback).
class OnlinePlayer extends ChangeNotifier {
  final AppStore store;
  final GoogleAuth auth;
  final Catalog catalog = Catalog();
  late final YouTubeMatcher matcher =
      YouTubeMatcher(auth, () => store.youtubeApiKey);
  YoutubePlayerController? yt;
  List<OnlineTrack> queue = [];
  int index = -1;
  bool showVideo = false;
  bool matching = false;
  bool playing = false;
  String? error;
  bool needsSignIn = false;
  StreamSubscription<YoutubeVideoState>? _stateSub;
  final _position = StreamController<Duration>.broadcast();
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  VoidCallback? onPlayStarted; // cross-pause local player

  OnlinePlayer(this.store, this.auth);

  OnlineTrack? get current =>
      index >= 0 && index < queue.length ? queue[index] : null;
  Stream<Duration> get positionStream => _position.stream;

  Future<void> playQueue(List<OnlineTrack> tracks, int start) async {
    if (tracks.isEmpty) return;
    queue = List.of(tracks);
    index = start;
    showVideo = true; // full song plays in the visible official embed
    await _start();
  }

  Future<void> _start() async {
    final t = current;
    if (t == null) return;
    matching = true;
    error = null;
    needsSignIn = false;
    notifyListeners();
    store.ensureLyricsForPlayback(t.toLocalTrack(), null);
    try {
      final videoId = await matcher.match(t);
      matching = false;
      if (videoId == null) {
        needsSignIn = !matcher.canMatch;
        error = needsSignIn
            ? 'Sign in with Google (or add a YouTube API key in Settings) '
                'to play full songs online. Browsing, search, lyrics and '
                'your local library work without an account.'
            : 'No official video match found for this song yet.';
        notifyListeners();
        return;
      }
      onPlayStarted?.call();
      yt ??= YoutubePlayerController(
        params: const YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: true,
          strictRelatedVideos: true,
          enableCaption: false,
        ),
      );
      _stateSub ??= yt!.videoStateStream.listen((state) {
        position = state.position;
        _position.add(position);
        notifyListeners();
      });
      yt!.listen((value) {
        playing = value.playerState == PlayerState.playing;
        if (value.playerState == PlayerState.ended) next();
        notifyListeners();
      });
      await yt!.loadVideoById(videoId: videoId);
      yt!.duration.then((d) {
        if (d > 0) duration = Duration(milliseconds: (d * 1000).round());
      }).catchError((_) {});
      playing = true;
      store.recordEvent(PlayEvent('online:${t.id}', t.title, t.artist,
          t.album, '', DateTime.now().millisecondsSinceEpoch, 30, false, false));
    } catch (e) {
      matching = false;
      error = '$e'.replaceAll('Exception: ', '');
    }
    notifyListeners();
  }

  Future<void> toggle() async {
    if (yt == null) {
      await _start();
      return;
    }
    if (playing) {
      await yt!.pauseVideo();
    } else {
      onPlayStarted?.call();
      await yt!.playVideo();
    }
  }

  Future<void> pause() async {
    await yt?.pauseVideo();
    playing = false;
    notifyListeners();
  }

  Future<void> next() async {
    if (index + 1 < queue.length) {
      index++;
      await _start();
    }
  }

  Future<void> previous() async {
    if (position.inSeconds > 4) {
      await seek(Duration.zero);
    } else if (index > 0) {
      index--;
      await _start();
    }
  }

  Future<void> seek(Duration d) async {
    await yt?.seekTo(seconds: d.inMilliseconds / 1000, allowSeekAhead: true);
  }

  void setShowVideo(bool v) {
    showVideo = v;
    notifyListeners();
  }

  bool isLiked(OnlineTrack t) =>
      store.onlineLiked.any((e) => (jsonDecode(e) as Map)['id'] == t.id);

  void toggleLiked(OnlineTrack t) {
    if (isLiked(t)) {
      store.onlineLiked
          .removeWhere((e) => (jsonDecode(e) as Map)['id'] == t.id);
    } else {
      store.onlineLiked.add(jsonEncode(t.toJson()));
    }
    store.saveSettings();
    notifyListeners();
  }

  List<OnlineTrack> get likedTracks => store.onlineLiked
      .map((e) => OnlineTrack.fromJson(jsonDecode(e) as Map<String, dynamic>))
      .toList();
}

Widget onlineArtwork(OnlineTrack t, double size, {double radius = 12}) {
  Widget placeholder() {
    final hue = (t.album.hashCode % 360).abs().toDouble();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(colors: [
          HSLColor.fromAHSL(1, hue, .45, .32).toColor(),
          HSLColor.fromAHSL(1, (hue + 40) % 360, .5, .18).toColor(),
        ]),
      ),
      child: Icon(Icons.music_note_rounded,
          color: Colors.white70, size: size * .45),
    );
  }

  if (t.artworkUrl.isEmpty) return placeholder();
  return ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Image.network(t.artworkUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        errorBuilder: (_, __, ___) => placeholder()),
  );
}

class OnlineTrackTile extends StatelessWidget {
  final OnlineTrack track;
  final List<OnlineTrack> queueContext;
  final int indexInQueue;
  final OnlinePlayer online;
  final AppStore store;
  final PlayerController player;
  final String? trailingText;
  const OnlineTrackTile(this.track, this.queueContext, this.indexInQueue,
      this.online, this.store, this.player,
      {super.key, this.trailingText});
  @override
  Widget build(BuildContext context) {
    final isCurrent = online.current?.id == track.id;
    final accent = Theme.of(context).colorScheme.primary;
    return ListTile(
      leading: onlineArtwork(track, 52),
      title: Text(track.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
              color: isCurrent ? accent : null)),
      subtitle: Text(
          trailingText ??
              '${track.artist}${track.album.isEmpty ? '' : ' • ${track.album}'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (isCurrent && online.playing)
          Icon(Icons.graphic_eq_rounded, color: accent, size: 20),
        if (track.durationSec > 0)
          Text(fmtDur(Duration(seconds: track.durationSec)),
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12)),
        IconButton(
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => _menu(context)),
      ]),
      onTap: () {
        HapticFeedback.selectionClick();
        online.playQueue(queueContext, indexInQueue);
        Navigator.push(
            context,
            MaterialPageRoute(
                fullscreenDialog: true,
                builder: (_) => OnlinePlayerScreen(online, store, player)));
      },
      onLongPress: () => _menu(context),
    );
  }

  void _menu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: onlineArtwork(track, 48),
              title: Text(track.title),
              subtitle: Text(track.artist)),
          ListTile(
              leading: Icon(online.isLiked(track)
                  ? Icons.favorite
                  : Icons.favorite_border),
              title: Text(online.isLiked(track) ? 'Unlike' : 'Like'),
              onTap: () {
                online.toggleLiked(track);
                Navigator.pop(ctx);
              }),
          if (track.artistId > 0)
            ListTile(
                leading: const Icon(Icons.person_rounded),
                title: const Text('Go to artist'),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => OnlineArtistScreen(
                              OnlineArtist(track.artistId, track.artist, '', 0),
                              online, store, player)));
                }),
          if (track.albumId > 0)
            ListTile(
                leading: const Icon(Icons.album_rounded),
                title: const Text('Go to album'),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => OnlineAlbumScreen(
                              OnlineAlbum(track.albumId, track.album,
                                  track.artist, track.artworkUrl, 0, 0),
                              online, store, player)));
                }),
        ]),
      ),
    );
  }
}

/// Online home shelves: Nigeria Top 50, Global Top 50, Made for you,
/// plus local library entry. Freefy-style shelves, lawful sources.
class OnlineShelves extends StatefulWidget {
  final OnlinePlayer online;
  final AppStore store;
  final PlayerController player;
  const OnlineShelves(this.online, this.store, this.player, {super.key});
  @override
  State<OnlineShelves> createState() => _OnlineShelvesState();
}

class _OnlineShelvesState extends State<OnlineShelves> {
  List<OnlineTrack> _ng = [], _global = [], _mix = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        widget.online.catalog.chart('ng'),
        widget.online.catalog.chart('us'),
      ]);
      _ng = results[0];
      _global = results[1];
      // Made for you: seed from top local artist/genre, else Afrobeats.
      final summary = summarize(widget.store.events, StatsRange.allTime);
      final seed = summary.topArtists.isNotEmpty
          ? summary.topArtists.first.title
          : 'Afrobeats';
      try {
        _mix = await widget.online.catalog.searchTracks(seed);
      } catch (_) {}
    } catch (_) {
      _error = 'Online charts unavailable right now. '
          'Your local library still works fully offline.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Card(
            child: ListTile(
                leading: const Icon(Icons.cloud_off_rounded),
                title: const Text('Online unavailable'),
                subtitle: Text(_error!),
                trailing: IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: () {
                      setState(() => _loading = true);
                      _load();
                    }))),
      );
    }
    return Column(children: [
      _shelf(context, 'Nigeria Top 50', _ng,
          subtitle: 'See what Nigeria is playing'),
      _shelf(context, 'Made for you', _mix,
          subtitle: 'Built from the music you love'),
      _shelf(context, 'Global Top 50', _global,
          subtitle: 'See what the world is playing'),
    ]);
  }

  Widget _shelf(BuildContext context, String title, List<OnlineTrack> tracks,
      {required String subtitle}) {
    if (tracks.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      SectionTitle(title,
          onMore: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => OnlineCollectionScreen(
                      title, tracks, widget.online, widget.store,
                      widget.player,
                      subtitle: subtitle)))),
      SizedBox(
        height: 196,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: tracks.take(15).length,
          itemBuilder: (context, i) {
            final t = tracks[i];
            return InkWell(
              onTap: () {
                widget.online.playQueue(tracks, i);
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        fullscreenDialog: true,
                        builder: (_) => OnlinePlayerScreen(
                            widget.online, widget.store, widget.player)));
              },
              borderRadius: BorderRadius.circular(18),
              child: Container(
                width: 132,
                padding: const EdgeInsets.all(6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      onlineArtwork(t, 120, radius: 18),
                      const SizedBox(height: 8),
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 12)),
                    ]),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

class OnlineCollectionScreen extends StatelessWidget {
  final String title;
  final List<OnlineTrack> tracks;
  final OnlinePlayer online;
  final AppStore store;
  final PlayerController player;
  final String? subtitle;
  const OnlineCollectionScreen(
      this.title, this.tracks, this.online, this.store, this.player,
      {super.key, this.subtitle});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView.builder(
        itemCount: tracks.length + 2,
        itemBuilder: (context, i) {
          if (i == 0) {
            final hue = (title.hashCode % 360).abs().toDouble();
            return Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(colors: [
                  HSLColor.fromAHSL(1, hue, .5, .30).toColor(),
                  HSLColor.fromAHSL(1, (hue + 40) % 360, .55, .16).toColor(),
                ]),
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (tracks.isNotEmpty)
                      onlineArtwork(tracks.first, 132, radius: 18),
                    const SizedBox(height: 16),
                    Text(title,
                        style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                            color: Colors.white)),
                    Text(subtitle ?? '${tracks.length} songs',
                        style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 16),
                    Row(children: [
                      FilledButton.icon(
                          onPressed: () => online.playQueue(tracks, 0),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Play')),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                          onPressed: () {
                            final s = [...tracks]..shuffle();
                            online.playQueue(s, 0);
                          },
                          icon: const Icon(Icons.shuffle_rounded),
                          label: const Text('Shuffle')),
                    ]),
                  ]),
            );
          }
          if (i == tracks.length + 1) return const SizedBox(height: 90);
          final ti = i - 1;
          return OnlineTrackTile(tracks[ti], tracks, ti, online, store, player,
              trailingText:
                  '#${ti + 1} • ${tracks[ti].artist}');
        },
      ),
    );
  }
}

class OnlineArtistScreen extends StatefulWidget {
  final OnlineArtist artist;
  final OnlinePlayer online;
  final AppStore store;
  final PlayerController player;
  const OnlineArtistScreen(this.artist, this.online, this.store, this.player,
      {super.key});
  @override
  State<OnlineArtistScreen> createState() => _OnlineArtistScreenState();
}

class _OnlineArtistScreenState extends State<OnlineArtistScreen> {
  List<OnlineTrack> _top = [];
  List<OnlineAlbum> _albums = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        widget.online.catalog.artistTop(widget.artist.id),
        widget.online.catalog.artistAlbums(widget.artist.id),
      ]);
      _top = r[0] as List<OnlineTrack>;
      _albums = r[1] as List<OnlineAlbum>;
    } catch (_) {
      _error = 'Could not load this artist online right now.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.artist;
    return Scaffold(
      appBar: AppBar(title: Text(a.name)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyState(Icons.cloud_off_rounded, 'Unavailable', _error!,
                  actionLabel: 'Retry', onAction: _load)
              : ListView(children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      if (a.pictureUrl.isNotEmpty)
                        ClipRRect(
                            borderRadius: BorderRadius.circular(36),
                            child: Image.network(a.pictureUrl,
                                width: 72, height: 72, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    const Icon(Icons.person_rounded, size: 72)))
                      else if (_top.isNotEmpty)
                        onlineArtwork(_top.first, 72, radius: 36),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.name,
                                  style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w900)),
                              Text(
                                  '${_albums.length} albums • ${_top.length} popular songs'),
                            ]),
                      ),
                      FilledButton.icon(
                          onPressed: _top.isEmpty
                              ? null
                              : () => widget.online.playQueue(_top, 0),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Play')),
                    ]),
                  ),
                  const SectionTitle('Albums'),
                  SizedBox(
                    height: 190,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: _albums.length,
                      itemBuilder: (context, i) {
                        final album = _albums[i];
                        return InkWell(
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => OnlineAlbumScreen(album,
                                      widget.online, widget.store,
                                      widget.player))),
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            width: 142,
                            padding: const EdgeInsets.all(6),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                      borderRadius: BorderRadius.circular(18),
                                      child: Image.network(album.coverUrl,
                                          width: 130,
                                          height: 130,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(
                                                  Icons.album_rounded,
                                                  size: 130))),
                                  const SizedBox(height: 8),
                                  Text(album.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  Text(
                                      '${album.year > 0 ? '${album.year} • ' : ''}${album.tracks} songs',
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                          fontSize: 12)),
                                ]),
                          ),
                        );
                      },
                    ),
                  ),
                  const SectionTitle('Popular'),
                  for (var i = 0; i < _top.take(10).length; i++)
                    OnlineTrackTile(_top[i], _top, i, widget.online,
                        widget.store, widget.player,
                        trailingText: '${i + 1} • ${_top[i].artist}'),
                  const SizedBox(height: 90),
                ]),
    );
  }
}

class OnlineAlbumScreen extends StatefulWidget {
  final OnlineAlbum album;
  final OnlinePlayer online;
  final AppStore store;
  final PlayerController player;
  const OnlineAlbumScreen(this.album, this.online, this.store, this.player,
      {super.key});
  @override
  State<OnlineAlbumScreen> createState() => _OnlineAlbumScreenState();
}

class _OnlineAlbumScreenState extends State<OnlineAlbumScreen> {
  List<OnlineTrack> _tracks = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    widget.online.catalog.albumTracks(widget.album.id).then((t) {
      if (mounted) {
        setState(() {
          // Album endpoint may omit album/artwork; fill from album.
          _tracks = t
              .map((e) => OnlineTrack(
                    id: e.id,
                    title: e.title,
                    artist: e.artist.isEmpty ? widget.album.artist : e.artist,
                    album: e.album.isEmpty ? widget.album.title : e.album,
                    artworkUrl:
                        e.artworkUrl.isEmpty ? widget.album.coverUrl : e.artworkUrl,
                    durationSec: e.durationSec,
                    artistId: e.artistId,
                    albumId: widget.album.id,
                  ))
              .toList();
          _loading = false;
        });
      }
    }).catchError((_) {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
          appBar: AppBar(title: Text(widget.album.title)),
          body: const Center(child: CircularProgressIndicator()));
    }
    return OnlineCollectionScreen(widget.album.title, _tracks, widget.online,
        widget.store, widget.player,
        subtitle: widget.album.artist);
  }
}

/// Full-screen online player: Song/Video toggle, artwork hero (tap =
/// lyrics), official embed visible in Video view, labelled honestly.
class OnlinePlayerScreen extends StatelessWidget {
  final OnlinePlayer online;
  final AppStore store;
  final PlayerController player;
  const OnlinePlayerScreen(this.online, this.store, this.player, {super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: online,
      builder: (context, _) {
        final t = online.current;
        if (t == null) {
          return const Scaffold(
              body: EmptyState(Icons.music_note_rounded, 'Nothing playing',
                  'Pick a song to play the full track.'));
        }
        final wide = MediaQuery.sizeOf(context).width >= 900;
        final main = Column(children: [
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                  value: false,
                  icon: Icon(Icons.album_rounded),
                  label: Text('Song')),
              ButtonSegment(
                  value: true,
                  icon: Icon(Icons.smart_display_rounded),
                  label: Text('Video')),
            ],
            selected: {online.showVideo},
            onSelectionChanged: (v) {
              if (v.first && online.yt == null) {
                online.playQueue(online.queue, online.index);
              } else {
                online.setShowVideo(v.first);
                if (!v.first) online.pause();
              }
            },
          ),
          const SizedBox(height: 16),
          Expanded(
            child: online.showVideo && online.yt != null
                ? Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: YoutubePlayer(controller: online.yt!),
                    ),
                  )
                : GestureDetector(
                    onTap: () => _openLyrics(context, t),
                    onHorizontalDragEnd: (d) {
                      if ((d.primaryVelocity ?? 0) < -250) online.next();
                      if ((d.primaryVelocity ?? 0) > 250) online.previous();
                    },
                    child: Center(
                        child: onlineArtwork(
                            t,
                            wide
                                ? 440
                                : MediaQuery.sizeOf(context).width - 72,
                            radius: 28)),
                  ),
          ),
          if (online.matching)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 10),
                Text('Finding the official full song…'),
              ]),
            ),
          if (online.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
              child: Card(
                child: ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(online.needsSignIn
                      ? 'Sign in to play full songs'
                      : 'Could not play'),
                  subtitle: Text(online.error!),
                  trailing: online.needsSignIn
                      ? FilledButton(
                          onPressed: () async {
                            final err = await online.auth.signIn();
                            if (err != null && context.mounted) {
                              toast(context, err);
                            } else {
                              store.googleName = online.auth.name;
                              store.googleEmail = online.auth.email;
                              store.googlePhotoUrl = online.auth.photoUrl;
                              store.saveSettings();
                              online.playQueue(online.queue, online.index);
                            }
                          },
                          child: const Text('Sign in'))
                      : null,
                ),
              ),
            ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w900)),
                    Text(
                        '${t.artist}${t.album.isEmpty ? '' : ' • ${t.album}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant)),
                    Text('Full song • YouTube • ads may show',
                        style: TextStyle(
                            fontSize: 12,
                            color:
                                Theme.of(context).colorScheme.primary)),
                  ]),
            ),
            IconButton(
              icon: Icon(online.isLiked(t)
                  ? Icons.favorite
                  : Icons.favorite_border),
              color: online.isLiked(t)
                  ? Theme.of(context).colorScheme.primary
                  : null,
              onPressed: () => online.toggleLiked(t),
            ),
          ]),
          const SizedBox(height: 8),
          StreamBuilder<Duration>(
            stream: online.positionStream,
            builder: (context, snap) {
              final total = online.duration.inSeconds > 0
                  ? online.duration
                  : Duration(seconds: t.durationSec);
              final pos = snap.data ?? Duration.zero;
              final v = total.inMilliseconds == 0
                  ? 0.0
                  : (pos.inMilliseconds / total.inMilliseconds)
                      .clamp(0.0, 1.0);
              return Column(children: [
                Slider(
                  value: v,
                  onChanged: (value) => online.seek(Duration(
                      milliseconds:
                          (total.inMilliseconds * value).round())),
                ),
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [Text(fmtDur(pos)), Text(fmtDur(total))]),
              ]);
            },
          ),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            IconButton(
                icon: const Icon(Icons.lyrics_rounded),
                tooltip: 'Lyrics — tap a lyric, jump to it',
                onPressed: () => _openLyrics(context, t)),
            IconButton(
                icon: const Icon(Icons.skip_previous_rounded),
                iconSize: 40,
                onPressed: online.previous),
            FilledButton(
              style: FilledButton.styleFrom(
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(20)),
              onPressed: () {
                if (!online.showVideo) online.setShowVideo(true);
                online.toggle();
              },
              child: Icon(
                  online.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 36),
            ),
            IconButton(
                icon: const Icon(Icons.skip_next_rounded),
                iconSize: 40,
                onPressed: online.next),
            IconButton(
                icon: const Icon(Icons.queue_music_rounded),
                tooltip: 'Queue',
                onPressed: () => _showQueue(context)),
          ]),
          const SizedBox(height: 20),
        ]);
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                onPressed: () => Navigator.pop(context)),
            title: Text(t.album.isEmpty ? 'Now playing' : t.album,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14)),
          ),
          body: SafeArea(
            child: Row(children: [
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: main)),
              if (wide && store.desktopLyricsPanel)
                DesktopOnlinePanel(online, store, player, onCollapse: () {
                  store.desktopLyricsPanel = false;
                  store.saveSettings();
                }),
            ]),
          ),
        );
      },
    );
  }

  void _openLyrics(BuildContext context, OnlineTrack t) {
    HapticFeedback.selectionClick();
    Navigator.push(
        context,
        MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => LyricsScreen(t.toLocalTrack(), store, player,
                positionStreamOverride: online.positionStream,
                onSeekOverride: online.seek,
                controlsOverride: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 14),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                            icon: const Icon(Icons.skip_previous_rounded),
                            iconSize: 36,
                            onPressed: online.previous),
                        FilledButton(
                          style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                              padding: const EdgeInsets.all(16)),
                          onPressed: online.toggle,
                          child: Icon(
                              online.playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 30),
                        ),
                        IconButton(
                            icon: const Icon(Icons.skip_next_rounded),
                            iconSize: 36,
                            onPressed: online.next),
                      ]),
                ))));
  }

  void _showQueue(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: online.queue.length,
          itemBuilder: (ctx, i) {
            final qt = online.queue[i];
            return ListTile(
              leading: onlineArtwork(qt, 44),
              title: Text(qt.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: i == online.index
                          ? FontWeight.w800
                          : FontWeight.w600)),
              subtitle: Text(qt.artist,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () {
                online.playQueue(online.queue, i);
                Navigator.pop(ctx);
              },
            );
          },
        ),
      ),
    );
  }
}

/// Desktop right panel for online: embed (visible) + synced lyrics + queue.
class DesktopOnlinePanel extends StatelessWidget {
  final OnlinePlayer online;
  final AppStore store;
  final PlayerController player;
  final VoidCallback onCollapse;
  const DesktopOnlinePanel(this.online, this.store, this.player,
      {super.key, required this.onCollapse});
  @override
  Widget build(BuildContext context) {
    final t = online.current;
    if (t == null) return const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (d) {
            store.lyricsPanelWidth =
                (store.lyricsPanelWidth - d.delta.dx).clamp(300.0, 640.0);
            store.saveSettings();
          },
          child: const SizedBox(
              width: 10, child: VerticalDivider(width: 10, thickness: 1)),
        ),
      ),
      SizedBox(
        width: store.lyricsPanelWidth,
        child: Column(children: [
          ListTile(
            leading: onlineArtwork(t, 40, radius: 9),
            title: Text(t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${t.artist} • YouTube • ads may show',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
                icon: const Icon(Icons.keyboard_double_arrow_right_rounded),
                tooltip: 'Hide panel',
                onPressed: onCollapse),
          ),
          if (online.yt != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 14, 8),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: YoutubePlayer(controller: online.yt!)),
            ),
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 14, 14),
                  child: LyricsView(t.toLocalTrack(), store, player,
                      positionStreamOverride: online.positionStream,
                      onSeekOverride: online.seek))),
        ]),
      ),
    ]);
  }
}

class OnlineMiniPlayer extends StatelessWidget {
  final OnlinePlayer online;
  final AppStore store;
  final PlayerController player;
  final VoidCallback onExpand;
  const OnlineMiniPlayer(this.online, this.store, this.player, this.onExpand,
      {super.key});
  @override
  Widget build(BuildContext context) {
    final t = online.current;
    if (t == null) return const SizedBox.shrink();
    return GestureDetector(
      onTap: onExpand,
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(blurRadius: 18, color: Colors.black26)],
        ),
        child: ListTile(
          leading: onlineArtwork(t, 46, radius: 10),
          title: Text(t.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${t.artist} • YouTube',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                icon: Icon(online.playing
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded),
                iconSize: 32,
                onPressed: online.toggle),
            IconButton(
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: online.next),
          ]),
        ),
      ),
    );
  }
}
