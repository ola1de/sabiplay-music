import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'editor.dart';
import 'lyrics.dart';
import 'models.dart';
import 'player.dart';
import 'store.dart';
import 'track_widgets.dart';
import 'ui.dart';

class MiniPlayer extends StatelessWidget {
  final AppStore store;
  final PlayerController player;
  final VoidCallback onExpand;
  final VoidCallback? onToggleLyrics;
  const MiniPlayer(this.store, this.player, this.onExpand,
      {super.key, this.onToggleLyrics});
  @override
  Widget build(BuildContext context) {
    final t = player.current;
    if (t == null) return const SizedBox.shrink();
    return GestureDetector(
      onTap: onExpand,
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) onExpand();
      },
      onHorizontalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) player.next();
        if ((d.primaryVelocity ?? 0) > 200) player.previous();
      },
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(blurRadius: 18, color: Colors.black26)],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: Artwork(t, store, size: 46, radius: 10),
            title: Text(t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (onToggleLyrics != null)
                IconButton(
                    icon: const Icon(Icons.lyrics_rounded),
                    tooltip: 'Lyrics panel',
                    onPressed: onToggleLyrics),
              IconButton(
                  icon: Icon(player.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded),
                  iconSize: 32,
                  onPressed: player.toggle),
              IconButton(
                  icon: const Icon(Icons.skip_next_rounded),
                  onPressed: player.next),
            ]),
          ),
          StreamBuilder<Duration>(
            stream: player.positionStream,
            builder: (context, snap) {
              final total = player.duration ?? t.duration;
              final pos = snap.data ?? Duration.zero;
              final v = total.inMilliseconds == 0
                  ? 0.0
                  : (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
              return ClipRRect(
                borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(18)),
                child: LinearProgressIndicator(value: v, minHeight: 3),
              );
            },
          ),
        ]),
      ),
    );
  }
}

class PlayerScreen extends StatefulWidget {
  final AppStore store;
  final PlayerController player;
  const PlayerScreen(this.store, this.player, {super.key});
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {

  void _openLyrics(BuildContext context, Track t) {
    HapticFeedback.selectionClick();
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (wide) {
      // Desktop: toggle the side panel instead of a full-screen route.
      widget.store.desktopLyricsPanel = !widget.store.desktopLyricsPanel;
      widget.store.saveSettings();
      setState(() {});
      return;
    }
    Navigator.push(
        context,
        MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => LyricsScreen(t, widget.store, widget.player)));
  }
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.player,
      builder: (context, _) {
        final t = widget.player.current;
        if (t == null) {
          return const Scaffold(
              body: EmptyState(Icons.music_note_rounded, 'Nothing playing',
                  'Pick a song from your library.'));
        }
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                onPressed: () => Navigator.pop(context)),
            title: Text(t.album,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14)),
            actions: [
              IconButton(
                  icon: const Icon(Icons.lyrics_rounded),
                  tooltip: 'Lyrics',
                  onPressed: () => _openLyrics(context, t)),
              IconButton(
                  icon: const Icon(Icons.queue_music_rounded),
                  tooltip: 'Queue',
                  onPressed: () => _showQueue(context)),
              PopupMenuButton<String>(
                onSelected: (v) => _menu(context, t, v),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                      value: 'sleep', child: Text('Sleep timer')),
                  const PopupMenuItem(
                      value: 'speed', child: Text('Playback speed')),
                  const PopupMenuItem(
                      value: 'edit', child: Text('Edit tags & artwork')),
                  const PopupMenuItem(
                      value: 'details', child: Text('Song details')),
                ],
              ),
            ],
          ),
          body: SafeArea(
            child: Row(children: [
              Expanded(
                child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(children: [
                const SizedBox(height: 8),
                Expanded(
                  child: GestureDetector(
                          onTap: () => _openLyrics(context, t),
                          onHorizontalDragEnd: (d) {
                            if ((d.primaryVelocity ?? 0) < -250) {
                              widget.player.next();
                            } else if ((d.primaryVelocity ?? 0) > 250) {
                              widget.player.previous();
                            }
                          },
                          onVerticalDragEnd: (d) {
                            if ((d.primaryVelocity ?? 0) > 300) {
                              Navigator.pop(context);
                            }
                          },
                          child: Center(
                            child: Hero(
                              tag: 'art-${t.id}',
                              child: Artwork(t, widget.store,
                                  size: MediaQuery.sizeOf(context).width >= 900
                                      ? 440
                                      : MediaQuery.sizeOf(context).width - 72,
                                  radius: 28),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 20),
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
                          Text('${t.artist} • ${t.album}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant)),
                        ]),
                  ),
                  IconButton(
                    icon: Icon(widget.store.liked.contains(t.id)
                        ? Icons.favorite
                        : Icons.favorite_border),
                    color: widget.store.liked.contains(t.id)
                        ? Theme.of(context).colorScheme.primary
                        : null,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      widget.store.toggleLiked(t);
                      setState(() {});
                    },
                  ),
                ]),
                const SizedBox(height: 8),
                _SeekBar(widget.player, t),
                const SizedBox(height: 8),
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: Icon(Icons.shuffle_rounded,
                            color: widget.player.shuffle
                                ? Theme.of(context).colorScheme.primary
                                : null),
                        onPressed: () =>
                            widget.player.setShuffle(!widget.player.shuffle),
                      ),
                      IconButton(
                          icon: const Icon(Icons.skip_previous_rounded),
                          iconSize: 40,
                          onPressed: widget.player.previous),
                      FilledButton(
                        style: FilledButton.styleFrom(
                            shape: const CircleBorder(),
                            padding: const EdgeInsets.all(20)),
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          widget.player.toggle();
                        },
                        child: Icon(
                            widget.player.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 36),
                      ),
                      IconButton(
                          icon: const Icon(Icons.skip_next_rounded),
                          iconSize: 40,
                          onPressed: widget.player.next),
                      IconButton(
                        icon: Icon(
                            widget.player.loop == LoopMode.one
                                ? Icons.repeat_one_rounded
                                : Icons.repeat_rounded,
                            color: widget.player.loop != LoopMode.off
                                ? Theme.of(context).colorScheme.primary
                                : null),
                        onPressed: widget.player.cycleLoop,
                      ),
                    ]),
                if (widget.player.sleepEnds != null ||
                    widget.player.sleepEndOfTrack)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Chip(
                      avatar: const Icon(Icons.bedtime_rounded, size: 16),
                      label: Text(widget.player.sleepEndOfTrack
                          ? 'Sleep: end of track'
                          : 'Sleep timer on'),
                      onDeleted: () => widget.player.setSleepTimer(null),
                    ),
                  ),
                const SizedBox(height: 20),
              ]),
                ),
              ),
              if (MediaQuery.sizeOf(context).width >= 900 &&
                  widget.store.desktopLyricsPanel)
                DesktopLyricsPanel(widget.store, widget.player,
                    onCollapse: () {
                  widget.store.desktopLyricsPanel = false;
                  widget.store.saveSettings();
                  setState(() {});
                }),
            ]),
          ),
        );
      },
    );
  }

  void _menu(BuildContext context, Track t, String v) {
    switch (v) {
      case 'sleep':
        showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const ListTile(
                  title: Text('Sleep timer',
                      style: TextStyle(fontWeight: FontWeight.w800))),
              for (final m in [5, 10, 15, 30, 45, 60])
                ListTile(
                    title: Text('$m minutes'),
                    onTap: () {
                      widget.player.setSleepTimer(Duration(minutes: m));
                      Navigator.pop(ctx);
                    }),
              ListTile(
                  title: const Text('End of this track'),
                  onTap: () {
                    widget.player.setSleepTimer(null, endOfTrack: true);
                    Navigator.pop(ctx);
                  }),
              ListTile(
                  title: const Text('Off'),
                  onTap: () {
                    widget.player.setSleepTimer(null);
                    Navigator.pop(ctx);
                  }),
            ]),
          ),
        );
        break;
      case 'speed':
        showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const ListTile(
                  title: Text('Playback speed',
                      style: TextStyle(fontWeight: FontWeight.w800))),
              for (final s in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                ListTile(
                    title: Text('${s}x'),
                    trailing: widget.store.speed == s
                        ? const Icon(Icons.check_rounded)
                        : null,
                    onTap: () {
                      widget.player.setSpeed(s);
                      Navigator.pop(ctx);
                    }),
            ]),
          ),
        );
        break;
      case 'edit':
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => TagEditorScreen(t, widget.store)));
        break;
      case 'details':
        showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Song details',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    _detail('Title', t.title),
                    _detail('Artist', t.artist),
                    _detail('Album', t.album),
                    if (t.albumArtist.isNotEmpty)
                      _detail('Album artist', t.albumArtist),
                    if (t.genre.isNotEmpty) _detail('Genre', t.genre),
                    if (t.year > 0) _detail('Year', '${t.year}'),
                    if (t.trackNo > 0) _detail('Track', '${t.trackNo}'),
                    _detail('Format', t.format.toUpperCase()),
                    _detail('File', t.path ?? t.id),
                  ]),
            ),
          ),
        );
        break;
    }
  }

  Widget _detail(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 110,
              child: Text(k,
                  style: TextStyle(
                      color:
                          Theme.of(context).colorScheme.onSurfaceVariant))),
          Expanded(child: Text(v)),
        ]),
      );

  void _showQueue(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .75,
        builder: (ctx, scroll) => StatefulBuilder(
          builder: (ctx, setSheet) => Column(children: [
            const ListTile(
                title: Text('Queue',
                    style: TextStyle(fontWeight: FontWeight.w800))),
            Expanded(
              child: ReorderableListView.builder(
                scrollController: scroll,
                itemCount: widget.player.queue.length,
                onReorder: (a, b) {
                  widget.player.reorderQueue(a, b);
                  setSheet(() {});
                },
                itemBuilder: (ctx, i) {
                  final qt = widget.player.queue[i];
                  return Dismissible(
                    key: ValueKey('q-$i-${qt.id}'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                        color: Theme.of(context).colorScheme.errorContainer,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete_rounded)),
                    onDismissed: (_) {
                      final removed = qt;
                      widget.player.removeFromQueue(i);
                      setSheet(() {});
                      toast(context, 'Removed from queue',
                          action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () =>
                                  widget.player.addToQueue(removed)));
                    },
                    child: ListTile(
                      leading: Artwork(qt, widget.store, size: 44),
                      title: Text(qt.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: i == widget.player.index
                                  ? FontWeight.w800
                                  : FontWeight.w600)),
                      subtitle: Text(qt.artist,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.drag_handle_rounded),
                      onTap: () {
                        widget.player.playQueue(widget.player.queue, i);
                        Navigator.pop(ctx);
                      },
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SeekBar extends StatefulWidget {
  final PlayerController player;
  final Track track;
  const _SeekBar(this.player, this.track);
  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _drag;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Duration>(
      stream: widget.player.positionStream,
      builder: (context, snap) {
        final total = widget.player.duration ?? widget.track.duration;
        final pos = snap.data ?? Duration.zero;
        final value = _drag ??
            (total.inMilliseconds == 0
                ? 0.0
                : (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0));
        return Column(children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 8)),
            child: Slider(
              value: value,
              onChanged: (v) => setState(() => _drag = v),
              onChangeEnd: (v) {
                widget.player.seek(Duration(
                    milliseconds: (total.inMilliseconds * v).round()));
                setState(() => _drag = null);
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(fmtDur(Duration(
                milliseconds: (total.inMilliseconds * value).round()))),
            Text(fmtDur(total)),
          ]),
        ]);
      },
    );
  }
}

class LyricsView extends StatefulWidget {
  final Track track;
  final AppStore store;
  final PlayerController player;
  final Stream<Duration>? positionStreamOverride;
  final void Function(Duration)? onSeekOverride;
  const LyricsView(this.track, this.store, this.player,
      {super.key, this.positionStreamOverride, this.onSeekOverride});
  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  LyricsResult? _lyrics;
  bool _loading = true;
  final _scroll = ScrollController();
  int _active = -1;
  Duration _pos = Duration.zero;
  StreamSubscription<Duration>? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = (widget.positionStreamOverride ?? widget.player.positionStream).listen(_onPos);
  }

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.track.id != widget.track.id) {
      _active = -1;
      _load();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    if (mounted) setState(() => _loading = true);
    final res = force
        ? await widget.store.lyricsFor(widget.track, force: true)
        : widget.store.cachedLyrics(widget.track) ??
            await widget.store.lyricsFor(widget.track);
    if (mounted) {
      setState(() {
        _lyrics = res;
        _loading = false;
        _active = -1;
      });
      _onPos(widget.player.position);
    }
  }

  Future<void> _fixTagsAndRetry() async {
    final guess = bestGuessIdentity(widget.track);
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => TagEditorScreen(widget.track, widget.store,
                prefillTitle: guess.title,
                prefillArtist: guess.artist.isEmpty ? null : guess.artist)));
    if (saved == true && mounted) {
      widget.store.clearLyricsMissing(widget.track);
      await _load(force: true);
    }
  }

  void _onPos(Duration pos) {
    _pos = pos;
    final lines = _lyrics?.lines ?? [];
    if (lines.isEmpty) return;
    final offset = widget.store.lyricsOffset[widget.track.id] ?? 0;
    final effective = pos + Duration(milliseconds: (offset * 1000).round());
    var idx = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].time <= effective) idx = i;
    }
    if (mounted) {
      final changed = idx != _active;
      setState(() => _active = idx);
      if (changed && idx >= 0 && _scroll.hasClients) {
        final viewport = _scroll.position.viewportDimension;
        final target = (idx * 64.0 - viewport / 2 + 72)
            .clamp(0.0, _scroll.position.maxScrollExtent);
        _scroll.animateTo(target,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        CircularProgressIndicator(),
        SizedBox(height: 12),
        Text('Finding lyrics…'),
      ]));
    }
    final res = _lyrics;
    if (res == null || res.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lyrics_rounded,
                size: 52, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 14),
            const Text('No lyrics found yet',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
                'Checked the file, .lrc sidecar and LRCLIB for '
                '"${bestGuessIdentity(widget.track).title}"'
                '${bestGuessIdentity(widget.track).artist.isEmpty ? '' : ' by ${bestGuessIdentity(widget.track).artist}'}.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 20),
            Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                      onPressed: () => _load(force: true),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Retry')),
                  OutlinedButton.icon(
                      onPressed: _manualSearch,
                      icon: const Icon(Icons.search_rounded),
                      label: const Text('Search manually')),
                  OutlinedButton.icon(
                      onPressed: _editLyrics,
                      icon: const Icon(Icons.content_paste_rounded),
                      label: const Text('Paste lyrics')),
                  OutlinedButton.icon(
                      onPressed: _fixTagsAndRetry,
                      icon: const Icon(Icons.auto_fix_high_rounded),
                      label: const Text('Fix tags & retry')),
                ]),
          ]),
        ),
      );
    }
    if (res.instrumental) {
      return const EmptyState(Icons.music_note_rounded, 'Instrumental',
          'This track has no lyrics.');
    }
    final accent = Theme.of(context).colorScheme.primary;
    return Stack(children: [
      Positioned.fill(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(children: [
            Positioned.fill(
                child: Artwork(widget.track, widget.store,
                    size: 600, radius: 28)),
            Positioned.fill(
                child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
                    child: Container(color: Colors.black.withValues(alpha: .55)))),
          ]),
        ),
      ),
      Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          IconButton(
              icon: const Icon(Icons.tune_rounded, color: Colors.white),
              tooltip: 'Sync offset',
              onPressed: _offsetSheet),
          IconButton(
              icon: const Icon(Icons.search_rounded, color: Colors.white),
              tooltip: 'Search other lyrics',
              onPressed: _manualSearch),
          IconButton(
              icon: const Icon(Icons.edit_rounded, color: Colors.white),
              tooltip: 'Edit / paste lyrics',
              onPressed: _editLyrics),
        ]),
        Expanded(
          child: res.synced
              ? ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(24, 40, 24, 80),
                  itemCount: res.lines.length,
                  itemBuilder: (context, i) {
                    final line = res.lines[i];
                    final active = i == _active;
                    return InkWell(
                      onTap: () => widget.onSeekOverride != null
                          ? widget.onSeekOverride!(line.time)
                          : widget.player.seek(line.time),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 64),
                        alignment: Alignment.centerLeft,
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 250),
                          style: DefaultTextStyle.of(context).style.merge(
                              TextStyle(
                            fontSize: active ? 26 : 21,
                            fontWeight:
                                active ? FontWeight.w900 : FontWeight.w700,
                            color: active
                                ? Colors.white
                                : Colors.white.withValues(alpha: .45),
                            height: 1.25,
                          )),
                          child: active && line.words.isNotEmpty
                              ? _wordSyncText(line)
                              : Text(line.text.isEmpty ? '♪' : line.text),
                        ),
                      ),
                    );
                  },
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Text(res.plain,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 19, height: 1.5)),
                ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
              res.synced ? 'Synced lyrics • ${res.source}' : 'Lyrics • ${res.source}',
              style: TextStyle(color: accent, fontSize: 12)),
        ),
      ]),
    ]);
  }

  Widget _wordSyncText(LyricLine line) {
    final offset = widget.store.lyricsOffset[widget.track.id] ?? 0;
    final effective =
        _pos + Duration(milliseconds: (offset * 1000).round());
    return Text.rich(TextSpan(children: [
      for (var i = 0; i < line.words.length; i++)
        TextSpan(
          text: i == 0 ? line.words[i].word : ' ${line.words[i].word}',
          style: TextStyle(
              color: line.words[i].time <= effective
                  ? Colors.white
                  : Colors.white.withValues(alpha: .38)),
        ),
    ]));
  }

  void _offsetSheet() {
    var value = widget.store.lyricsOffset[widget.track.id] ?? 0;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Lyrics sync offset',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              Text('${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}s'),
              Slider(
                value: value, min: -5, max: 5, divisions: 100,
                onChanged: (v) {
                  setSheet(() => value = v);
                  widget.store.lyricsOffset[widget.track.id] = v;
                  widget.store.saveUserData();
                },
              ),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                TextButton(
                    onPressed: () {
                      setSheet(() => value = 0);
                      widget.store.lyricsOffset.remove(widget.track.id);
                      widget.store.saveUserData();
                    },
                    child: const Text('Reset')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Done')),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _manualSearch() async {
    final query = await promptText(context, 'Search lyrics', 'Song and artist',
        initial: '${widget.track.title} ${widget.track.artist}');
    if (query == null || query.trim().isEmpty || !mounted) return;
    toast(context, 'Searching LRCLIB…');
    final results = await searchLrclib(query.trim());
    if (!mounted) return;
    if (results.isEmpty) {
      toast(context, 'No lyrics matches found');
      return;
    }
    final pick = await showModalBottomSheet<LyricsResult>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const ListTile(
              title: Text('Choose lyrics',
                  style: TextStyle(fontWeight: FontWeight.w800))),
          for (final r in results)
            ListTile(
              leading: Icon(r.result.synced
                  ? Icons.lyrics_rounded
                  : Icons.notes_rounded),
              title: Text(r.title),
              subtitle: Text(
                  '${r.artist} • ${r.album} • ${fmtDur(Duration(seconds: r.durationSec))}${r.result.synced ? ' • synced' : ''}'),
              onTap: () => Navigator.pop(ctx, r.result),
            ),
        ]),
      ),
    );
    if (pick != null) {
      widget.store.setLyrics(widget.track, pick);
      setState(() => _lyrics = pick);
    }
  }

  Future<void> _editLyrics() async {
    final controller = TextEditingController(
        text: _lyrics?.synced == true
            ? toLrc(_lyrics!.lines)
            : (_lyrics?.plain ?? ''));
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit lyrics'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
              controller: controller,
              maxLines: 14,
              decoration: const InputDecoration(
                  hintText: 'Paste plain lyrics or LRC with [mm:ss.xx] timestamps')),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (saved == true && controller.text.trim().isNotEmpty) {
      final res = fromText(controller.text, 'manual');
      widget.store.setLyrics(widget.track, res);
      setState(() => _lyrics = res);
    }
  }
}


/// Full-screen synced lyrics (phone: tap the cover). Playback continues;
/// close returns to the player.
class LyricsScreen extends StatelessWidget {
  final Track track;
  final AppStore store;
  final PlayerController player;
  final Stream<Duration>? positionStreamOverride;
  final void Function(Duration)? onSeekOverride;
  final Widget? controlsOverride;
  const LyricsScreen(this.track, this.store, this.player,
      {super.key,
      this.positionStreamOverride,
      this.onSeekOverride,
      this.controlsOverride});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final t = player.current ?? track;
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                tooltip: 'Back to player',
                onPressed: () => Navigator.pop(context)),
            title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(t.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
                ]),
          ),
          body: SafeArea(
            child: Column(children: [
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: LyricsView(t, store, player,
                          positionStreamOverride: positionStreamOverride,
                          onSeekOverride: onSeekOverride))),
              if (controlsOverride != null)
                controlsOverride!
              else
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 14),
                child: Column(children: [
                  _SeekBar(player, t),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                            icon: const Icon(Icons.skip_previous_rounded),
                            iconSize: 36,
                            onPressed: player.previous),
                        FilledButton(
                          style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                              padding: const EdgeInsets.all(16)),
                          onPressed: player.toggle,
                          child: Icon(
                              player.playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 30),
                        ),
                        IconButton(
                            icon: const Icon(Icons.skip_next_rounded),
                            iconSize: 36,
                            onPressed: player.next),
                      ]),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// Desktop right panel (three-pane shell): Now Playing + synced lyrics
/// automatically beside the main layout while a song plays, queue below.
/// Collapsible (remembered), drag edge to resize.
class DesktopLyricsPanel extends StatelessWidget {
  final AppStore store;
  final PlayerController player;
  final VoidCallback onCollapse;
  const DesktopLyricsPanel(this.store, this.player,
      {super.key, required this.onCollapse});
  @override
  Widget build(BuildContext context) {
    final t = player.current;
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
            leading: Artwork(t, store, size: 40, radius: 9),
            title: Text(t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${t.artist} • Now playing',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
                icon: const Icon(Icons.keyboard_double_arrow_right_rounded),
                tooltip: 'Hide lyrics panel',
                onPressed: onCollapse),
          ),
          Expanded(
              flex: 3,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 14, 8),
                  child: LyricsView(t, store, player))),
          if (player.queue.length > 1) ...[
            const ListTile(
                dense: true,
                title: Text('Queue',
                    style: TextStyle(fontWeight: FontWeight.w800))),
            Expanded(
              flex: 2,
              child: ListView.builder(
                itemCount: player.queue.length,
                itemBuilder: (context, i) {
                  final qt = player.queue[i];
                  final current = i == player.index;
                  return ListTile(
                    dense: true,
                    leading: Artwork(qt, store, size: 36, radius: 8),
                    title: Text(qt.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight:
                                current ? FontWeight.w800 : FontWeight.w600,
                            color: current
                                ? Theme.of(context).colorScheme.primary
                                : null)),
                    subtitle: Text(qt.artist,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: current
                        ? Icon(Icons.graphic_eq_rounded,
                            color: Theme.of(context).colorScheme.primary)
                        : null,
                    onTap: () => player.playQueue(player.queue, i),
                  );
                },
              ),
            ),
          ],
        ]),
      ),
    ]);
  }
}
