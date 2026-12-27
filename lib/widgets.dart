import 'dart:io';
import 'dart:ui';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';
import 'player.dart';
import 'services.dart';

/// User-customizable accent colour (Settings > Customize).
Color get kAccent =>
    Color((store.dynamicAccent && store.dynamicAccentValue != null)
        ? store.dynamicAccentValue!
        : store.accentColor);
const kAccent2 = Color(0xFF14D8C4); // teal
const kBg = Color(0xFF0B0B10);
const kSurface = Color(0xFF17171F);

/// One spacing / radius / motion system for the whole app.
class Design {
  static const pagePad = 20.0;
  static const cardRadius = 24.0;
  static const sheetRadius = 28.0;
  static const sectionGap = 28.0;
}

class Motion {
  static const fast = Duration(milliseconds: 180);
  static const standard = Duration(milliseconds: 300);
  static const slow = Duration(milliseconds: 450);
  static const curve = Curves.easeOutCubic;
  static const spring = Curves.easeOutBack;
}

bool reducedMotion(BuildContext context) =>
    MediaQuery.maybeOf(context)?.disableAnimations ?? false;

void Function(BuildContext, Track)? openYouTubeTrack;
void Function(BuildContext)? openFullPlayer;
void Function(BuildContext, List<Track>, int)? openPlayerQueue;
void Function(BuildContext, Track)? openArtistTrack;
void Function(BuildContext, Track)? openAlbumTrack;

SnackBar _sabiSnack(String msg, {SnackBarAction? action, int seconds = 2}) =>
    SnackBar(
      content: Text(msg,
          style: const TextStyle(color: Colors.white, fontSize: 14)),
      backgroundColor: const Color(0xFF23232E),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      duration: Duration(seconds: seconds),
      action: action,
    );

void toastUndo(BuildContext context, String msg, VoidCallback onUndo) {
  ScaffoldMessenger.of(context).showSnackBar(_sabiSnack(msg,
      seconds: 4,
      action: SnackBarAction(
          label: 'Undo', textColor: kAccent, onPressed: onUndo)));
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(_sabiSnack(msg));
}

class Artwork extends StatelessWidget {
  final String? url;
  final double size;
  final double radius;
  final IconData icon;
  const Artwork(
      {super.key,
      this.url,
      this.size = 56,
      this.radius = 12,
      this.icon = Icons.music_note});
  @override
  Widget build(BuildContext context) {
    Widget placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: const Color(0xFF23232E),
      ),
      child: Icon(icon, color: kAccent, size: size * 0.45),
    );
    if (url == null || url!.isEmpty) return placeholder;
    // Decode at display size (no full-res jank) and fade in like a native
    // app; local art via FileImage, never synchronous byte reads in build.
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    Widget fade(Widget child, int? frame, bool sync) => AnimatedOpacity(
          opacity: frame == null && !sync ? 0 : 1,
          duration: Motion.fast,
          child: child,
        );
    final img = url!.startsWith('http')
        ? Image.network(url!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: px,
            cacheHeight: px,
            frameBuilder: (c, child, frame, sync) =>
                Stack(children: [placeholder, fade(child, frame, sync)]),
            errorBuilder: (_, __, ___) => placeholder)
        : Image.file(File(url!),
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: px,
            cacheHeight: px,
            errorBuilder: (_, __, ___) => placeholder);
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: img);
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onSeeAll;
  const SectionHeader(
      {super.key, required this.title, this.subtitle, this.onSeeAll});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
      child: Row(
        children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              if (subtitle != null)
                Text(subtitle!,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: Colors.grey)),
            ]),
          ),
          if (onSeeAll != null)
            TextButton(onPressed: onSeeAll, child: const Text('See all')),
        ],
      ),
    );
  }
}

Future<void> showAddToPlaylist(BuildContext context, Track track) async {
  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(
            title: Text('Add to playlist',
                style: TextStyle(fontWeight: FontWeight.w800))),
        ListTile(
          leading: Icon(Icons.add_circle, color: kAccent),
          title: const Text('New playlist'),
          onTap: () async {
            Navigator.pop(ctx);
            final name =
                await promptText(context, 'New playlist', 'Playlist name');
            if (name != null && name.trim().isNotEmpty) {
              final p = await store.createPlaylist(name.trim());
              await store.addToPlaylist(p, track);
              if (context.mounted) toast(context, 'Added to ${p.name}');
            }
          },
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final p in store.playlists)
                ListTile(
                  leading:
                      Artwork(url: p.cover, size: 44, icon: Icons.queue_music),
                  title: Text(p.name),
                  subtitle: Text('${p.tracks.length} songs'),
                  onTap: () async {
                    final added = await store.addToPlaylist(p, track);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      toast(
                          context,
                          added
                              ? 'Added to ${p.name}'
                              : 'Already in ${p.name}');
                    }
                  },
                ),
            ],
          ),
        ),
      ]),
    ),
  );
}

Future<String?> promptText(BuildContext context, String title, String hint,
    {String initial = ''}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Save')),
      ],
    ),
  );
}

void showTrackMenu(BuildContext context, Track t) {
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: Artwork(url: t.artworkUrl, size: 48),
          title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle:
              Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: null,
        ),
        const Divider(height: 1),
        ListTile(
          leading: Icon(Icons.play_arrow, color: kAccent),
          title: const Text('Play full song'),
          subtitle: Text(t.hasFullAudio
              ? '${sourceLabel(t)} • background play'
              : sourceLabel(t)),
          onTap: () {
            Navigator.pop(ctx);
            openPlayerQueue?.call(context, [t], 0);
          },
        ),
        if (t.playableUri != null) ...[
          ListTile(
            leading: const Icon(Icons.skip_next),
            title: const Text('Play next'),
            onTap: () {
              Navigator.pop(ctx);
              player.playNext(t);
              toast(context, 'Playing next');
            },
          ),
          ListTile(
            leading: const Icon(Icons.queue_music),
            title: const Text('Add to queue'),
            onTap: () {
              Navigator.pop(ctx);
              player.addToQueue(t);
              toast(context, 'Added to queue');
            },
          ),
        ],
        ListTile(
          leading: Icon(
              store.isLiked(t) ? Icons.favorite : Icons.favorite_border,
              color: store.isLiked(t) ? kAccent : null),
          title: Text(store.isLiked(t) ? 'Remove from Liked Songs' : 'Like'),
          onTap: () async {
            Navigator.pop(ctx);
            await store.toggleLike(t);
          },
        ),
        ListTile(
          leading: const Icon(Icons.playlist_add),
          title: const Text('Add to playlist'),
          onTap: () {
            Navigator.pop(ctx);
            showAddToPlaylist(context, t);
          },
        ),
        if (t.downloadUrl != null && t.localPath == null)
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('Download for offline'),
            onTap: () {
              Navigator.pop(ctx);
              downloadManager.add(t.downloadUrl!,
                  title: t.title, artist: t.artist);
              toast(context, 'Downloading for offline…');
            },
          ),
        if (t.artistId != null)
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Go to artist'),
            onTap: () {
              Navigator.pop(ctx);
              openArtistTrack?.call(context, t);
            },
          ),
        if (t.albumId != null)
          ListTile(
            leading: const Icon(Icons.album),
            title: const Text('Go to album'),
            onTap: () {
              Navigator.pop(ctx);
              openAlbumTrack?.call(context, t);
            },
          ),
        ListTile(
          leading: const Icon(Icons.smart_display, color: Color(0xFFFF0033)),
          title: const Text('Play full song on YouTube'),
          subtitle: const Text('Official YouTube player — ads may show'),
          onTap: () {
            Navigator.pop(ctx);
            openYouTubeTrack?.call(context, t);
          },
        ),
      ]),
    ),
  );
}

class TrackTile extends StatelessWidget {
  final Track track;
  final List<Track>? queueContext;
  final int? indexInQueue;
  final VoidCallback? onTap;
  final Widget? trailing;
  const TrackTile({
    super.key,
    required this.track,
    this.queueContext,
    this.indexInQueue,
    this.onTap,
    this.trailing,
  });
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final isCurrent = player.current?.id == track.id;
        return ListTile(
          leading: Artwork(url: track.artworkUrl, size: 52),
          title: Row(children: [
            Flexible(
              child: Text(track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isCurrent ? kAccent : null)),
            ),
            if (track.isLocal) ...[
              const SizedBox(width: 6),
              Icon(Icons.offline_pin, size: 16, color: kAccent2),
            ],
          ]),
          subtitle: Text(
              '${track.artist}${track.durationLabel.isNotEmpty ? ' • ${track.durationLabel}' : ''} • ${sourceLabel(track)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          trailing: trailing ??
              (isCurrent
                  ? Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: EqBars(playing: player.playing),
                    )
                  : IconButton(
                      icon: const Icon(Icons.more_vert),
                      onPressed: () => showTrackMenu(context, track),
                    )),
          onLongPress: () {
            HapticFeedback.mediumImpact();
            showTrackMenu(context, track);
          },
          onTap: onTap ??
              () {
                HapticFeedback.selectionClick();
                if (queueContext != null && indexInQueue != null) {
                  openPlayerQueue?.call(context, queueContext!, indexInQueue!);
                } else {
                  openPlayerQueue?.call(context, [track], 0);
                }
              },
        );
      },
    );
  }
}

class MediaCard extends StatelessWidget {
  final String? artworkUrl;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool round;
  final IconData icon;
  final bool overlay;
  const MediaCard({
    super.key,
    this.artworkUrl,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.round = false,
    this.icon = Icons.music_note,
    this.overlay = false,
  });
  @override
  Widget build(BuildContext context) {
    if (overlay && !round) {
      return SizedBox(
        width: 168,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Stack(children: [
              Artwork(url: artworkUrl, size: 156, radius: 20, icon: icon),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                      stops: [0.42, 1.0],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 10,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: 'Roboto',
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15)),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'Roboto',
                              color: Colors.white.withValues(alpha: 0.75),
                              fontSize: 12.5)),
                    ]),
              ),
            ]),
          ),
        ),
      );
    }
    return SizedBox(
      width: 152,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Artwork(
                url: artworkUrl,
                size: 140,
                radius: round ? 70 : 18,
                icon: icon),
            const SizedBox(height: 8),
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontFamily: 'Roboto', fontWeight: FontWeight.w700)),
            Text(subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
          ]),
        ),
      ),
    );
  }
}

class HScroll extends StatelessWidget {
  final List<Widget> children;
  const HScroll({super.key, required this.children});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 208,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: children,
        ),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64, color: Colors.grey.shade600),
            const SizedBox(height: 16),
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(message,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade500)),
            if (actionLabel != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ]),
        ),
      );
}

class ErrorRetry extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const ErrorRetry({super.key, required this.error, required this.onRetry});
  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.cloud_off,
        title: 'Something went wrong',
        message: 'Check your connection and try again.\n$error',
        actionLabel: 'Retry',
        onAction: onRetry,
      );
}

/// Persistent mini-player above the navigation bar.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final t = player.current;
        if (t == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Material(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHigh
                    .withValues(
                        alpha: store.miniPlayerStyle == 'solid' ? 1.0 : 0.82),
                borderRadius: BorderRadius.circular(24),
                child: GestureDetector(
                  // Native gesture: swipe mini-player left/right for next/prev.
                  onVerticalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v < -250) openFullPlayer?.call(context);
                    if (v > 350) {
                      HapticFeedback.mediumImpact();
                      player.dismiss();
                    }
                  },
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v < -250) {
                      HapticFeedback.lightImpact();
                      player.next();
                    }
                    if (v > 250) {
                      HapticFeedback.lightImpact();
                      player.previous();
                    }
                  },
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => openFullPlayer?.call(context),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                        child: Row(children: [
                          Hero(
                              tag: 'now-playing-artwork',
                              child: Artwork(
                                  url: t.artworkUrl, size: 48, radius: 12)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Flexible(
                                      child: Text(t.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                    ),
                                  ]),
                                  ValueListenableBuilder<Duration?>(
                                      valueListenable: player.sleepRemaining,
                                      builder: (context, left, _) => Text(
                                          left != null
                                              ? '${t.artist} • Sleep ${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}'
                                              : t.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              color: Colors.grey.shade500,
                                              fontSize: 12))),
                                ]),
                          ),
                          IconButton(
                            icon: const Icon(Icons.skip_previous),
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              player.previous();
                            },
                          ),
                          IconButton(
                            icon: PlayPauseIcon(playing: player.playing),
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              player.playing ? player.pause() : player.play();
                            },
                          ),
                          IconButton(
                              icon: const Icon(Icons.skip_next),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                player.next();
                              }),
                        ]),
                      ),
                      StreamBuilder<Duration>(
                        stream: player.positionStream,
                        builder: (context, snap) {
                          final dur = player.duration?.inMilliseconds ?? 0;
                          final pos = snap.data?.inMilliseconds ?? 0;
                          return LinearProgressIndicator(
                            value: dur > 0 ? (pos / dur).clamp(0.0, 1.0) : 0,
                            minHeight: 2.5,
                            color: kAccent,
                            backgroundColor: Colors.white12,
                          );
                        },
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Live equalizer-bars playing indicator (pauses with reduced motion).
class EqBars extends StatefulWidget {
  final bool playing;
  const EqBars({super.key, required this.playing});
  @override
  State<EqBars> createState() => _EqBarsState();
}

class _EqBarsState extends State<EqBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.playing || reducedMotion(context)) {
      return Icon(Icons.equalizer, color: kAccent, size: 20);
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 3.5,
              height: 6 + 10 * (0.5 + 0.5 * sin((_c.value * 2 * pi) + i * 1.4)),
              margin: const EdgeInsets.only(right: 2.5),
              decoration: BoxDecoration(
                  color: kAccent, borderRadius: BorderRadius.circular(2)),
            ),
        ],
      ),
    );
  }
}

/// Shimmer skeleton placeholder while content loads.
class Shimmer extends StatefulWidget {
  final double width;
  final double height;
  final double radius;
  const Shimmer(
      {super.key, required this.width, required this.height, this.radius = 18});
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHigh;
    if (reducedMotion(context)) {
      return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
              color: base, borderRadius: BorderRadius.circular(widget.radius)));
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: Alignment(-1 + 2 * _c.value, 0),
            end: Alignment(1 + 2 * _c.value, 0),
            colors: [base, base.withValues(alpha: 0.45), base],
          ),
        ),
      ),
    );
  }
}

class SkeletonRow extends StatelessWidget {
  const SkeletonRow({super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 208,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            for (var i = 0; i < 4; i++)
              const Padding(
                padding: EdgeInsets.only(right: 14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Shimmer(width: 140, height: 140),
                      SizedBox(height: 10),
                      Shimmer(width: 110, height: 14, radius: 7),
                      SizedBox(height: 6),
                      Shimmer(width: 80, height: 12, radius: 6),
                    ]),
              ),
          ],
        ),
      );
}

/// Animated play/pause morph.
class PlayPauseIcon extends StatelessWidget {
  final bool playing;
  final double size;
  const PlayPauseIcon({super.key, required this.playing, this.size = 38});
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.fast,
        transitionBuilder: (child, anim) => ScaleTransition(
          scale: Tween(begin: 0.7, end: 1.0)
              .animate(CurvedAnimation(parent: anim, curve: Motion.spring)),
          child: FadeTransition(opacity: anim, child: child),
        ),
        child: Icon(
          playing ? Icons.pause_circle_filled : Icons.play_circle_filled,
          key: ValueKey(playing),
          size: size,
          color: kAccent,
        ),
      );
}

/// Slim credit strip for Home/Library footers.
class SlimCreditStrip extends StatelessWidget {
  const SlimCreditStrip({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => launchUrl(Uri.parse('https://github.com/ola1de'),
              mode: LaunchMode.externalApplication),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHigh
                  .withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(children: [
              Icon(Icons.coffee, color: kAccent, size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                    'Built by Omotoso Omotayo Olawande — github.com/ola1de',
                    style: TextStyle(
                        fontFamily: 'Roboto',
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5)),
              ),
              const Icon(Icons.open_in_new, size: 16, color: Colors.grey),
            ]),
          ),
        ),
      );
}

/// Credit strip: exact credit line + animated steaming coffee cup +
/// animated tap-to-copy BTC/ETH/BNB coins (copies address only).
class CreditStrip extends StatefulWidget {
  const CreditStrip({super.key});
  @override
  State<CreditStrip> createState() => _CreditStripState();
}

class _CreditStripState extends State<CreditStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 2))
        ..repeat();

  static const coins = [
    (
      'BTC',
      '₿',
      'bc1qylg5s8eta989ltn6ggyvrqfk0ptjztv3h5q3ty',
      Color(0xFFF7931A)
    ),
    (
      'ETH',
      'Ξ',
      '0x158Fe4B4e1d0F456586fcFE4D2F1a7e64aF50185',
      Color(0xFF627EEA)
    ),
    (
      'BNB',
      '◆',
      '0x158Fe4B4e1d0F456586fcFE4D2F1a7e64aF50185',
      Color(0xFFF0B90B)
    ),
  ];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) => CustomPaint(
              size: const Size(72, 56),
              painter: _CoffeePainter(_c.value),
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => launchUrl(Uri.parse('https://github.com/ola1de'),
                mode: LaunchMode.externalApplication),
            child: const Text(
                'Built by Omotoso Omotayo Olawande — github.com/ola1de',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontFamily: 'Roboto', fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 4),
          Text(
              'Free forever • No ads inserted by this app • Buy the builder a coffee:',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < coins.length; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                AnimatedBuilder(
                  animation: _c,
                  builder: (context, child) {
                    final bounce = sin((_c.value * 2 * pi) + i * 1.1) * 4;
                    return Transform.translate(
                        offset: Offset(0, bounce), child: child);
                  },
                  child: InkWell(
                    borderRadius: BorderRadius.circular(28),
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: coins[i].$3));
                      if (context.mounted)
                        toast(context, '${coins[i].$1} address copied');
                    },
                    child: Column(children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(colors: [
                            coins[i].$4.withValues(alpha: 0.95),
                            coins[i].$4.withValues(alpha: 0.55),
                          ]),
                          boxShadow: [
                            BoxShadow(
                                color: coins[i].$4.withValues(alpha: 0.5),
                                blurRadius: 10)
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Text(coins[i].$2,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(height: 4),
                      Text(coins[i].$1,
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text('Tap a coin to copy its address',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
        ]),
      ),
    );
  }
}

class _CoffeePainter extends CustomPainter {
  final double t;
  _CoffeePainter(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final steam = Paint()
      ..color = kAccent2.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final x = size.width * (0.35 + i * 0.15);
      final phase = (t + i * 0.33) % 1.0;
      final path = Path()
        ..moveTo(x, 22)
        ..quadraticBezierTo(x + sin(phase * 2 * pi) * 5, 14, x, 6 - phase * 2);
      canvas.drawPath(
          path, steam..color = kAccent2.withValues(alpha: 0.85 - phase * 0.5));
    }
    final cup = Paint()..color = kAccent;
    final rect = RRect.fromRectAndCorners(
      Rect.fromLTWH(size.width * 0.22, 26, size.width * 0.46, 24),
      bottomLeft: const Radius.circular(10),
      bottomRight: const Radius.circular(10),
    );
    canvas.drawRRect(rect, cup);
    final handle = Paint()
      ..color = kAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawArc(Rect.fromLTWH(size.width * 0.66, 30, 16, 14), -pi / 2, pi,
        false, handle);
    final saucer = Paint()..color = Colors.grey.shade500;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(size.width * 0.16, 52, size.width * 0.58, 4),
            const Radius.circular(2)),
        saucer);
  }

  @override
  bool shouldRepaint(_CoffeePainter old) => old.t != t;
}
