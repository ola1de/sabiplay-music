import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'lyrics.dart';
import 'models.dart';
import 'player.dart';
import 'queue_logic.dart';
import 'services.dart';
import 'settings_screen.dart' show googleSignIn;
import 'widgets.dart';

String fmtDur(Duration d) {
  final m = d.inMinutes;
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Unified full-song player.
/// - Local/downloaded/Audius/Jamendo tracks: native audio (background,
///   lock-screen, offline where downloaded).
/// - Catalog tracks: FULL song in the official YouTube embedded player,
///   visible on this screen, autoplay, queue/seek/shuffle/repeat wired to
///   the embed. No previews, no extraction, no ad-blocking.
class FullPlayerScreen extends StatefulWidget {
  final List<Track>? queue;
  final int index;
  const FullPlayerScreen({super.key, this.queue, this.index = 0});
  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  late List<Track> _queue;
  late int _index;
  bool _shuffle = false;
  SabiRepeatMode _repeat = SabiRepeatMode.off;
  YoutubePlayerController? _yt;
  StreamSubscription? _ytSub;
  bool _ytPlaying = false;
  bool _resolving = false;
  String? _ytError;
  bool _needsKey = false;
  Track? _enriched;
  String? _videoId;
  bool _showVideo = false;

  Track get track => _enriched ?? _queue[_index];
  bool get isNative => track.playableUri != null;

  @override
  void initState() {
    super.initState();
    _queue = widget.queue ?? player.queueTracks;
    _index = widget.queue != null ? widget.index : player.index;
    if (_queue.isEmpty) _queue = store.history;
    if (_index < 0 || _index >= _queue.length) _index = 0;
    _startCurrent();
  }

  @override
  void dispose() {
    player.onSleepExpire = null;
    _ytSub?.cancel();
    _yt?.close();
    super.dispose();
  }

  Future<void> _startCurrent({bool autoplayVideo = false}) async {
    _enriched = null;
    final t = _queue[_index];
    metadataService.enrich(t).then((e) {
      if (mounted && _queue[_index].id == t.id) setState(() => _enriched = e);
    });
    store.recordPlay(t);
    if (t.playableUri != null) {
      _ytSub?.cancel();
      _yt?.close();
      _yt = null;
      _videoId = null;
      _showVideo = false;
      await player.playTracks(_queue, _index);
      if (mounted) setState(() {});
      return;
    }
    // Prefer ad-free direct audio before any YouTube fallback.
    final adFree = await findAdFreeMatch(t);
    if (adFree != null && mounted && _queue[_index].id == t.id) {
      setState(() => _enriched = adFree);
      await player.playTracks([adFree], 0);
      if (mounted) setState(() {});
      return;
    }
    await player.pause();
    player.onSleepExpire = () async => _yt?.pauseVideo();
    await _startYouTube(t, autoplayVideo: autoplayVideo);
  }

  Future<void> _startYouTube(Track t, {bool autoplayVideo = false}) async {
    setState(() {
      _resolving = true;
      _ytError = null;
      _needsKey = false;
      _showVideo = false;
      _videoId = null;
    });
    var videoId = track.youtubeId ?? t.youtubeId;
    final yt = youtubeCatalog;
    if (videoId == null && yt != null) {
      try {
        final results =
            await yt.searchTracks('${t.artist} ${t.title} official audio');
        if (results.isNotEmpty) {
          videoId = results.first.youtubeId;
          if (videoId != null) metadataService.cacheYoutubeId(t, videoId);
        }
      } catch (_) {
        _ytError =
            "Couldn't reach YouTube. Check your connection and try again.";
      }
    }
    if (!mounted) return;
    _ytSub?.cancel();
    _yt?.close();
    _yt = null;
    _ytPlaying = false;
    setState(() {
      _resolving = false;
      _videoId = videoId;
      _needsKey = videoId == null;
    });
    // Queue advance from Video view stays in Video view and autoplays,
    // with the official player visible.
    if (autoplayVideo && videoId != null && mounted) {
      setState(() => _showVideo = true);
      await _revealVideo();
    }
  }

  Future<void> _revealVideo() async {
    final videoId = _videoId;
    if (videoId == null) return;
    if (_yt != null) {
      await _yt!.playVideo();
      return;
    }
    _yt = YoutubePlayerController(
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        enableCaption: true,
        strictRelatedVideos: true,
        color: 'white',
      ),
    );
    _ytSub = _yt!.stream.listen((v) {
      if (!mounted) return;
      final playing = v.playerState == PlayerState.playing;
      if (playing != _ytPlaying) setState(() => _ytPlaying = playing);
      if (v.playerState == PlayerState.ended) _next(auto: true);
    });
    if (mounted) setState(() => _showVideo = true);
    await Future.delayed(const Duration(milliseconds: 250));
    if (!mounted || _yt == null) return;
    await _yt!.loadVideoById(videoId: videoId);
  }

  Future<void> _next({bool auto = false}) async {
    final n = QueueLogic.nextIndex(
        current: _index,
        length: _queue.length,
        repeat: _repeat,
        shuffle: _shuffle,
        auto: auto);
    if (n == null) return;
    if (n == _index && auto && _repeat == SabiRepeatMode.one) {
      if (isNative) {
        await player.seek(Duration.zero);
        await player.play();
      } else {
        await _yt?.seekTo(seconds: 0);
        await _yt?.playVideo();
      }
      return;
    }
    final wasVideo = _showVideo;
    setState(() => _index = n);
    await _startCurrent(autoplayVideo: wasVideo);
  }

  Future<void> _previous() async {
    final p = QueueLogic.previousIndex(
        current: _index, length: _queue.length, repeat: _repeat);
    if (p == null) return;
    final wasVideo = _showVideo;
    setState(() => _index = p);
    await _startCurrent(autoplayVideo: wasVideo);
  }

  @override
  Widget build(BuildContext context) {
    if (_queue.isEmpty) {
      return const Scaffold(
          body: EmptyState(
              icon: Icons.music_off,
              title: 'Nothing playing',
              message: 'Pick a song to start.'));
    }
    final t = track;
    final radius = switch (store.playerStyle) {
      'circle' => 999.0,
      'square' => 8.0,
      _ => 28.0,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(
            playerHeaderLabel(t,
                native: isNative, hasVideo: _videoId != null),
            maxLines: 1,
            style: const TextStyle(fontSize: 14, fontFamily: 'Roboto')),
        actions: [
          IconButton(
            icon: const Icon(Icons.lyrics),
            tooltip: 'Lyrics',
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => LyricsScreen(
                          track: t,
                          onSeek: isNative
                              ? null
                              : (d) =>
                                  _yt?.seekTo(seconds: d.inMilliseconds / 1000),
                          positionStream:
                              isNative ? null : _yt?.getCurrentPositionStream(),
                        ))),
          ),
          IconButton(
            icon: const Icon(Icons.queue_music),
            tooltip: 'Queue',
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => QueueScreen(
                          queue: _queue,
                          currentIndex: _index,
                          onJump: (i) {
                            setState(() => _index = i);
                            _startCurrent();
                          },
                        ))),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (v) {
              if (v == 'sleep') _sleepSheet(context);
              if (v == 'details') _detailsSheet(context, t);
              if (v == 'audio') _audioSheet(context);
              if (v == 'track') showTrackMenu(context, t);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'sleep',
                  child: ListTile(
                      leading: Icon(Icons.bedtime),
                      title: Text('Sleep timer'))),
              PopupMenuItem(
                  value: 'details',
                  child: ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('Credits & details'))),
              PopupMenuItem(
                  value: 'audio',
                  child: ListTile(
                      leading: Icon(Icons.tune),
                      title: Text('Volume & speed'))),
              PopupMenuItem(
                  value: 'track',
                  child: ListTile(
                      leading: Icon(Icons.more_horiz),
                      title: Text('More actions'))),
            ],
          ),
        ],
      ),
      body: Stack(children: [
        if (t.artworkUrl != null)
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
              child: t.artworkUrl!.startsWith('http')
                  ? Image.network(t.artworkUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox())
                  : Image.file(File(t.artworkUrl!),
                      fit: BoxFit.cover,
                      cacheWidth: 720,
                      errorBuilder: (_, __, ___) => const SizedBox()),
            ),
          ),
        Positioned.fill(
            child: Container(
                color: Theme.of(context)
                    .scaffoldBackgroundColor
                    .withValues(alpha: 0.74))),
        SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(children: [
              const SizedBox(height: 8),
              if (!isNative && _videoId != null) ...[
                _songVideoToggle(),
                const SizedBox(height: 16),
              ],
              GestureDetector(
                onHorizontalDragEnd: (d) {
                  if (_showVideo) return;
                  final v = d.primaryVelocity ?? 0;
                  if (v < -300) {
                    HapticFeedback.lightImpact();
                    _next();
                  }
                  if (v > 300) {
                    HapticFeedback.lightImpact();
                    _previous();
                  }
                },
                onVerticalDragEnd: (d) {
                  if (_showVideo) return;
                  if ((d.primaryVelocity ?? 0) > 400)
                    Navigator.maybePop(context);
                },
                child: LayoutBuilder(builder: (context, c) {
                  if (_showVideo && !isNative && _videoId != null) {
                    return AnimatedSwitcher(
                      duration: Motion.standard,
                      child: _videoView(context, t, c.maxWidth),
                    );
                  }
                  final size = (c.maxWidth * 0.82).clamp(220.0, 360.0);
                  return Hero(
                    tag: 'now-playing-artwork',
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(radius),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.55),
                              blurRadius: 36,
                              offset: const Offset(0, 18)),
                        ],
                      ),
                      child: AnimatedSwitcher(
                        duration: Motion.standard,
                        child: Artwork(
                            key: ValueKey(t.id),
                            url: t.artworkUrl,
                            size: size,
                            radius: radius),
                      ),
                    ),
                  );
                }),
              ),
              if (_resolving)
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2)),
                        SizedBox(width: 10),
                        Text('Finding the full song…'),
                      ]),
                ),
              if (_needsKey)
                Container(
                  margin: const EdgeInsets.only(top: 14),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHigh
                        .withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Column(children: [
                    const Text('Sign in with Google to play full songs',
                        style: TextStyle(
                            fontFamily: 'Roboto',
                            fontWeight: FontWeight.w900,
                            fontSize: 17)),
                    const SizedBox(height: 8),
                    Text(
                      'One tap signs you in and every song plays in full, automatically matched — no API key to paste. Prefer guest mode? Audius songs and your downloads already play with no account.',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(color: Colors.grey.shade400, height: 1.45),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            icon: const Icon(Icons.login),
                            label: const Text('Sign in with Google'),
                            onPressed: () async {
                              await googleSignIn(context);
                              if (mounted && store.googleEmail != null) {
                                await _startCurrent();
                              }
                            },
                          ),
                          FilledButton.tonalIcon(
                            icon: const Icon(Icons.smart_display),
                            label: const Text('Search on YouTube'),
                            onPressed: () => launchUrl(
                              Uri.parse(
                                  'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('${t.artist} ${t.title}')}'),
                              mode: LaunchMode.externalApplication,
                            ),
                          ),
                        ]),
                  ]),
                ),
              if (_ytError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_ytError!,
                      style: TextStyle(color: Colors.red.shade300)),
                ),
              const SizedBox(height: 22),
              Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () => _detailsSheet(context, t),
                          child: Text(t.title,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                        ),
                        GestureDetector(
                          onTap: () => openArtistTrack?.call(context, t),
                          onLongPress: () => openAlbumTrack?.call(context, t),
                          child: Text(
                              '${t.artist}${t.album.isNotEmpty ? ' • ${t.album}' : ''}',
                              style: TextStyle(color: Colors.grey.shade400),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ),
                      ]),
                ),
                ListenableBuilder(
                  listenable: store,
                  builder: (context, _) => IconButton(
                    icon: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.6, end: 1.0),
                      duration: Motion.standard,
                      curve: Motion.spring,
                      key: ValueKey(store.isLiked(t)),
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: Icon(
                          store.isLiked(t)
                              ? Icons.favorite
                              : Icons.favorite_border,
                          color: store.isLiked(t) ? kAccent : null,
                          size: 30),
                    ),
                    onPressed: () => store.toggleLike(t),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              if (isNative)
                StreamBuilder<Duration>(
                  stream: player.positionStream,
                  builder: (context, snap) {
                    final pos = snap.data ?? Duration.zero;
                    final dur =
                        player.duration ?? Duration(seconds: t.durationSec);
                    return _seekBar(pos, dur, (d) => player.seek(d));
                  },
                )
              else if (_yt != null)
                StreamBuilder<Duration>(
                  stream: _yt!.getCurrentPositionStream(),
                  builder: (context, snap) {
                    final pos = snap.data ?? Duration.zero;
                    final dur = Duration(seconds: t.durationSec);
                    return _seekBar(pos, dur,
                        (d) => _yt!.seekTo(seconds: d.inMilliseconds / 1000));
                  },
                )
              else
                _seekBar(
                    Duration.zero, Duration(seconds: t.durationSec), (_) {}),
              ListenableBuilder(
                listenable: player,
                builder: (context, _) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        icon: Icon(Icons.shuffle,
                            color: _shuffle ? kAccent : null),
                        onPressed: () => setState(() => _shuffle = !_shuffle),
                      ),
                      IconButton(
                          icon: const Icon(Icons.skip_previous, size: 40),
                          onPressed: _previous),
                      IconButton(
                        icon: PlayPauseIcon(
                            playing: isNative ? player.playing : _ytPlaying,
                            size: 76),
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          if (isNative) {
                            player.playing ? player.pause() : player.play();
                          } else if (_yt != null) {
                            _ytPlaying ? _yt?.pauseVideo() : _yt?.playVideo();
                          } else if (_videoId != null) {
                            // Song view + play => switch to Video view so
                            // the official player is visible while playing.
                            setState(() => _showVideo = true);
                            _revealVideo();
                          } else if (_needsKey) {
                            toast(context,
                                'Sign in with Google to play full songs — guest songs still play');
                          }
                        },
                      ),
                      IconButton(
                          icon: const Icon(Icons.skip_next, size: 40),
                          onPressed: () => _next()),
                      IconButton(
                        icon: Icon(
                          _repeat == SabiRepeatMode.one
                              ? Icons.repeat_one
                              : Icons.repeat,
                          color: _repeat == SabiRepeatMode.off ? null : kAccent,
                        ),
                        onPressed: () => setState(() {
                          _repeat = switch (_repeat) {
                            SabiRepeatMode.off => SabiRepeatMode.all,
                            SabiRepeatMode.all => SabiRepeatMode.one,
                            SabiRepeatMode.one => SabiRepeatMode.off,
                          };
                        }),
                      ),
                    ]),
              ),
              const SizedBox(height: 28),
            ]),
          ),
        ),
      ]),
    );
  }

  /// YouTube Music-style Song/Video toggle. Song view is artwork only;
  /// Video view shows the official embed (visible while playing, per
  /// YouTube terms). Switching back to Song pauses the video — playback
  /// is never hidden.
  Widget _songVideoToggle() {
    Widget seg(String label, IconData icon, bool selected, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? kAccent : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon,
                size: 16, color: selected ? Colors.white : Colors.grey.shade400),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : Colors.grey.shade400)),
          ]),
        ),
      );
    }

    return Center(
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          seg('Song', Icons.music_note, !_showVideo, () async {
            if (!_showVideo) return;
            final wasPlaying = _ytPlaying;
            await _yt?.pauseVideo();
            if (!mounted) return;
            setState(() => _showVideo = false);
            if (wasPlaying) {
              toast(context, 'Video paused — YouTube playback stays visible');
            }
          }),
          seg('Video', Icons.smart_display, _showVideo, () {
            if (_showVideo) return;
            HapticFeedback.selectionClick();
            setState(() => _showVideo = true);
            _revealVideo();
          }),
        ]),
      ),
    );
  }

  Widget _videoView(BuildContext context, Track t, double width) {
    return Column(
      key: const ValueKey('video-view'),
      children: [
        Container(
          width: width,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 24,
                  offset: const Offset(0, 12)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: _yt != null
                ? YoutubePlayer(controller: _yt!, aspectRatio: 16 / 9)
                : AspectRatio(
                    aspectRatio: 16 / 9,
                    child: InkWell(
                      onTap: _revealVideo,
                      child: Stack(fit: StackFit.expand, children: [
                        Image.network(
                          'https://i.ytimg.com/vi/$_videoId/hqdefault.jpg',
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Artwork(url: t.artworkUrl, size: width, radius: 0),
                        ),
                        Container(color: Colors.black.withValues(alpha: 0.28)),
                        const Center(
                          child: CircleAvatar(
                            radius: 28,
                            backgroundColor: Colors.black54,
                            child: Icon(Icons.play_arrow,
                                color: Colors.white, size: 34),
                          ),
                        ),
                      ]),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        Text('YouTube • ads may show',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
      ],
    );
  }

  void _detailsSheet(BuildContext context, Track t) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 28),
          child: _detailsCard(context, t),
        ),
      ),
    );
  }

  void _audioSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Volume & speed',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 16),
              Row(children: [
                const Icon(Icons.volume_down),
                Expanded(
                  child: Slider(
                    value: player.volume,
                    onChanged: isNative
                        ? (v) {
                            player.setVolume(v);
                            setLocal(() {});
                          }
                        : null,
                  ),
                ),
                const Icon(Icons.volume_up),
              ]),
              Wrap(spacing: 8, children: [
                for (final sp in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                  ChoiceChip(
                    label: Text('${sp}x'),
                    selected: player.speed == sp,
                    onSelected: isNative
                        ? (_) {
                            player.setSpeed(sp);
                            setLocal(() {});
                          }
                        : null,
                  ),
              ]),
              if (!isNative)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Volume and speed apply to direct-audio songs.'),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  void _sleepSheet(BuildContext context) {
    var customMins = 20.0;
    var stop = player.sleepStop;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Sleep timer',
                style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 20,
                    fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            ValueListenableBuilder<Duration?>(
              valueListenable: player.sleepRemaining,
              builder: (context, left, _) => Text(
                left != null
                    ? 'Music ${stop ? 'stops' : 'pauses'} in ${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')} — volume fades in the last minute'
                    : player.sleepAtTrackEnd
                        ? 'Music ${stop ? 'stops' : 'pauses'} at the end of this track'
                        : 'Fade out and ${stop ? 'stop' : 'pause'} when the timer ends',
                style: TextStyle(color: Colors.grey.shade500),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  for (final m in [5, 10, 15, 30, 45, 60])
                    ActionChip(
                      label: Text('$m min'),
                      onPressed: () {
                        player.setSleepTimer(Duration(minutes: m), stop: stop);
                        Navigator.pop(ctx);
                        toast(context, 'Sleep timer: $m minutes');
                      },
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.skip_next, size: 18),
                    label: const Text('End of track'),
                    onPressed: () {
                      player.setSleepTimer(null, atTrackEnd: true, stop: stop);
                      Navigator.pop(ctx);
                      toast(context,
                          'Will ${stop ? 'stop' : 'pause'} at end of track');
                    },
                  ),
                ]),
            const SizedBox(height: 18),
            Row(children: [
              const Text('Custom'),
              Expanded(
                child: Slider(
                  value: customMins,
                  min: 1,
                  max: 120,
                  divisions: 119,
                  label: '${customMins.round()} min',
                  onChanged: (v) => setLocal(() => customMins = v),
                ),
              ),
              Text('${customMins.round()} min'),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  player.setSleepTimer(Duration(minutes: customMins.round()),
                      stop: stop);
                  Navigator.pop(ctx);
                  toast(context, 'Sleep timer: ${customMins.round()} minutes');
                },
                child: const Text('Set'),
              ),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Stop playback (instead of pause)'),
              value: stop,
              onChanged: (v) => setLocal(() => stop = v),
            ),
            if (player.sleepEndsAt != null || player.sleepAtTrackEnd)
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                if (player.sleepEndsAt != null)
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.add),
                    label: const Text('Extend +10 min'),
                    onPressed: () {
                      player.extendSleepTimer();
                      Navigator.pop(ctx);
                      toast(context, 'Sleep timer extended by 10 minutes');
                    },
                  ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.close),
                  label: const Text('Cancel timer'),
                  onPressed: () {
                    player.setSleepTimer(null);
                    Navigator.pop(ctx);
                    toast(context, 'Sleep timer off');
                  },
                ),
              ]),
          ]),
        ),
      ),
    );
  }

  Widget _seekBar(Duration pos, Duration dur, ValueChanged<Duration> onSeek) {
    final maxMs = dur.inMilliseconds > 0 ? dur.inMilliseconds.toDouble() : 1.0;
    return Column(children: [
      Slider(
        value: pos.inMilliseconds.clamp(0, maxMs.toInt()).toDouble(),
        max: maxMs,
        activeColor: kAccent,
        onChanged: (v) => onSeek(Duration(milliseconds: v.toInt())),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child:
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(fmtDur(pos)),
          Text(fmtDur(dur)),
        ]),
      ),
    ]);
  }

  Widget _detailsCard(BuildContext context, Track t) {
    final rows = <(String, String)>[
      ('Artist', t.artist),
      if (t.album.isNotEmpty) ('Album', t.album),
      if (t.year.isNotEmpty) ('Year', t.year),
      if (t.genre.isNotEmpty) ('Genre', t.genre),
      if (t.isrc.isNotEmpty) ('ISRC', t.isrc),
      if (t.durationSec > 0) ('Duration', t.durationLabel),
      if (t.verified) ('Artist', '${t.artist} ✓ verified on Audius'),
      if (t.license.isNotEmpty) ('Licence', t.license),
      if (t.source == TrackSource.jamendo)
        ('Attribution', '${t.title} by ${t.artist} via Jamendo (CC)'),
      if (t.source == TrackSource.archive)
        ('Attribution', 'Via Internet Archive — CC / public domain only'),
      (
        'Source',
        switch (t.source) {
          TrackSource.local => 'Downloaded / local file (offline)',
          TrackSource.audius => 'Audius (full stream)',
          TrackSource.jamendo => 'Jamendo (full stream)',
          TrackSource.archive => 'Internet Archive (full stream)',
          TrackSource.youtube => 'YouTube • ads may show',
          _ => sourceLabel(t),
        }
      ),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHigh
            .withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Credits & details',
            style: TextStyle(
                fontFamily: 'Roboto',
                fontWeight: FontWeight.w800,
                fontSize: 16)),
        const SizedBox(height: 10),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              SizedBox(
                  width: 92,
                  child: Text(r.$1,
                      style: TextStyle(color: Colors.grey.shade500))),
              Expanded(
                  child: Text(r.$2,
                      style: const TextStyle(fontWeight: FontWeight.w600))),
            ]),
          ),
      ]),
    );
  }
}

class QueueScreen extends StatelessWidget {
  final List<Track>? queue;
  final int currentIndex;
  final ValueChanged<int>? onJump;
  const QueueScreen(
      {super.key, this.queue, this.currentIndex = -1, this.onJump});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Queue')),
      body: ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final tracks = queue ?? player.queueTracks;
          final current = queue != null ? currentIndex : player.index;
          if (tracks.isEmpty) {
            return const EmptyState(
                icon: Icons.queue_music,
                title: 'Queue is empty',
                message: 'Songs you play will appear here.');
          }
          return ReorderableListView.builder(
            itemCount: tracks.length,
            onReorder: (oldI, newI) {
              if (queue == null) player.reorderQueue(oldI, newI);
            },
            itemBuilder: (context, i) {
              final t = tracks[i];
              final tile = TrackTile(
                key: ValueKey('q-${t.id}-$i'),
                track: t,
                onTap: () {
                  if (onJump != null) {
                    onJump!(i);
                    Navigator.pop(context);
                  } else {
                    player.jumpTo(i);
                  }
                },
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (i == current)
                    EqBars(playing: player.playing)
                  else if (queue == null)
                    IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => player.removeFromQueue(i)),
                  const Icon(Icons.drag_handle, color: Colors.grey),
                ]),
              );
              if (queue != null || i == current) return tile;
              return Dismissible(
                key: ValueKey('dismiss-q-${t.id}-$i'),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: Colors.red.shade700,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                onDismissed: (_) {
                  player.removeFromQueue(i);
                  toastUndo(context, 'Removed from queue',
                      () => player.addToQueue(t));
                },
                child: tile,
              );
            },
          );
        },
      ),
    );
  }
}

/// Spotify-feel synced lyrics: large bold lines over blurred artwork,
/// current line bright + scaled, smooth centred auto-scroll, tap to seek,
/// word highlight when enhanced LRC data exists, per-track sync offset.
class LyricsScreen extends StatefulWidget {
  final Track track;
  final ValueChanged<Duration>? onSeek;
  final Stream<Duration>? positionStream;
  const LyricsScreen(
      {super.key, required this.track, this.onSeek, this.positionStream});
  @override
  State<LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<LyricsScreen> {
  late Future<LyricsResult> _future;
  final _scroll = ScrollController();
  int _lastActive = -1;
  static const _lineHeight = 64.0;

  double get _offset => store.lyricsOffsets[widget.track.id] ?? 0;

  @override
  void initState() {
    super.initState();
    _future = lyricsService.fetch(widget.track);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _seek(Duration d) {
    if (widget.onSeek != null) {
      widget.onSeek!(d);
    } else {
      player.seek(d);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.track;
    return Scaffold(
      appBar: AppBar(
        title: Text('Lyrics • ${t.title}', overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.remove),
            tooltip: 'Lyrics earlier (-0.1s)',
            onPressed: () async {
              store.lyricsOffsets[t.id] = _offset - 0.1;
              await store.saveSettings();
              setState(() => _lastActive = -1);
            },
          ),
          Center(
              child: Text(
                  '${_offset >= 0 ? '+' : ''}${_offset.toStringAsFixed(1)}s')),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Lyrics later (+0.1s)',
            onPressed: () async {
              store.lyricsOffsets[t.id] = _offset + 0.1;
              await store.saveSettings();
              setState(() => _lastActive = -1);
            },
          ),
        ],
      ),
      body: Stack(children: [
        if (t.artworkUrl != null)
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 56, sigmaY: 56),
              child: t.artworkUrl!.startsWith('http')
                  ? Image.network(t.artworkUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox())
                  : Image.file(File(t.artworkUrl!),
                      fit: BoxFit.cover,
                      cacheWidth: 720,
                      errorBuilder: (_, __, ___) => const SizedBox()),
            ),
          ),
        Positioned.fill(
            child: Container(
                color: Theme.of(context)
                    .scaffoldBackgroundColor
                    .withValues(alpha: 0.72))),
        FutureBuilder<LyricsResult>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final result = snap.data ?? const LyricsResult();
            if (result.isEmpty) {
              return EmptyState(
                icon: Icons.lyrics_outlined,
                title: 'No lyrics found',
                message:
                    'LRCLIB has no lyrics for "${t.title}" by ${t.artist} yet. Lyrics are shown only from real timestamped data — never guessed.',
                actionLabel: 'Retry',
                onAction: () =>
                    setState(() => _future = lyricsService.fetch(t)),
              );
            }
            if (!result.hasSynced) {
              final plain = result.plain!.trim();
              final instrumental =
                  plain.toLowerCase().contains('instrumental') &&
                      plain.length < 40;
              return ListView(padding: const EdgeInsets.all(24), children: [
                Chip(
                    label: Text(instrumental
                        ? 'Instrumental'
                        : 'Unsynchronised lyrics • LRCLIB')),
                const SizedBox(height: 16),
                if (!instrumental)
                  Text(plain,
                      style: TextStyle(
                          fontFamily: 'Roboto',
                          fontSize: store.lyricsFontSize,
                          fontWeight: FontWeight.w700,
                          height: 1.6)),
              ]);
            }
            final lines = result.synced;
            return StreamBuilder<Duration>(
              stream: widget.positionStream ?? player.positionStream,
              builder: (context, posSnap) {
                final rawPos = posSnap.data ?? player.position;
                final pos =
                    rawPos + Duration(milliseconds: (_offset * 1000).round());
                final active = activeLyricIndex(lines, pos);
                if (active != _lastActive &&
                    active >= 0 &&
                    _scroll.hasClients) {
                  _lastActive = active;
                  final target = (active * _lineHeight) -
                      (MediaQuery.of(context).size.height / 3);
                  _scroll.animateTo(
                      target.clamp(0.0, _scroll.position.maxScrollExtent),
                      duration: Motion.slow,
                      curve: Motion.curve);
                }
                final highlight =
                    store.lyricsHighlightAccent ? kAccent : Colors.white;
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(24, 48, 24, 160),
                  itemExtent: _lineHeight,
                  itemCount: lines.length,
                  itemBuilder: (context, i) {
                    final isActive = i == active;
                    final line = lines[i];
                    Widget text;
                    if (isActive && line.hasWordSync) {
                      text = RichText(
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(children: [
                          for (final w in line.words)
                            TextSpan(
                              text: '${w.word} ',
                              style: TextStyle(
                                fontFamily: 'Roboto',
                                fontSize: store.lyricsFontSize + 5,
                                fontWeight: FontWeight.w900,
                                color: w.time <= pos
                                    ? highlight
                                    : Colors.white.withValues(alpha: 0.45),
                              ),
                            ),
                        ]),
                      );
                    } else {
                      text = AnimatedDefaultTextStyle(
                        duration: Motion.standard,
                        style: TextStyle(
                          fontFamily: 'Roboto',
                          fontSize: isActive
                              ? store.lyricsFontSize + 5
                              : store.lyricsFontSize,
                          fontWeight:
                              isActive ? FontWeight.w900 : FontWeight.w700,
                          color: isActive
                              ? highlight
                              : Colors.white
                                  .withValues(alpha: i < active ? 0.32 : 0.48),
                          height: 1.25,
                        ),
                        child: Text(line.text.isEmpty ? '♪' : line.text,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                      );
                    }
                    return InkWell(
                      onTap: () => _seek(line.time -
                          Duration(milliseconds: (_offset * 1000).round())),
                      child:
                          Align(alignment: Alignment.centerLeft, child: text),
                    );
                  },
                );
              },
            );
          },
        ),
      ]),
    );
  }
}

/// Official YouTube embedded player. The video stays visible, YouTube's own
/// ads/controls apply, and there is no background playback or downloading.
class YouTubeScreen extends StatefulWidget {
  final Track track;
  const YouTubeScreen({super.key, required this.track});
  @override
  State<YouTubeScreen> createState() => _YouTubeScreenState();
}

class _YouTubeScreenState extends State<YouTubeScreen> {
  YoutubePlayerController? _controller;
  String? _error;
  bool _loading = true;
  List<Track> _related = [];

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    var videoId = widget.track.youtubeId;
    final yt = youtubeCatalog;
    if (videoId == null && yt != null) {
      try {
        final results = await yt
            .searchTracks('${widget.track.artist} ${widget.track.title}');
        if (results.isNotEmpty) {
          videoId = results.first.youtubeId;
          _related = results.skip(1).toList();
        }
      } catch (e) {
        _error = '$e';
      }
    }
    if (!mounted) return;
    if (videoId == null) {
      setState(() {
        _loading = false;
        _error ??=
            'Sign in with Google in Profile to play full songs here, or open YouTube search in your browser. Guest mode still plays Audius and downloads.';
      });
      return;
    }
    _controller = YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        enableCaption: true,
      ),
    );
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.track;
    return Scaffold(
      appBar: AppBar(title: const Text('YouTube • Official player')),
      body: ListView(children: [
        if (_loading)
          const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()))
        else if (_controller != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              decoration: BoxDecoration(
                  color: Colors.black, borderRadius: BorderRadius.circular(24)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: YoutubePlayer(
                    controller: _controller!, aspectRatio: 16 / 9),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Artwork(url: t.artworkUrl, size: 160, radius: 20),
              const SizedBox(height: 16),
              Text(_error ?? '', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text('Search on YouTube (browser)'),
                onPressed: () => launchUrl(
                  Uri.parse(
                      'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('${t.artist} ${t.title}')}'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.all(20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.title,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text(t.artist, style: TextStyle(color: Colors.grey.shade400)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                Icon(Icons.info_outline, color: kAccent),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                      'This is YouTube\'s official embedded player. YouTube ads may show. Background playback and downloads are not available for YouTube tracks — SabiPlay never blocks ads or bypasses YouTube restrictions.'),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            Row(children: [
              FilledButton.tonalIcon(
                icon: Icon(
                    store.isLiked(t) ? Icons.favorite : Icons.favorite_border),
                label: const Text('Like'),
                onPressed: () async {
                  await store.toggleLike(t);
                  setState(() {});
                },
              ),
              const SizedBox(width: 10),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.playlist_add),
                label: const Text('Add to playlist'),
                onPressed: () => showAddToPlaylist(context, t),
              ),
            ]),
          ]),
        ),
        if (_related.isNotEmpty) ...[
          const SectionHeader(title: 'More on YouTube'),
          for (final r in _related.take(10))
            TrackTile(
              track: r,
              onTap: () => Navigator.pushReplacement(context,
                  MaterialPageRoute(builder: (_) => YouTubeScreen(track: r))),
            ),
        ],
        const SizedBox(height: 32),
      ]),
    );
  }
}
