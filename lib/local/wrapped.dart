import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'models.dart';
import 'player.dart';
import 'stats.dart';
import 'store.dart';
import 'track_widgets.dart';
import 'ui.dart';

class StatsScreen extends StatefulWidget {
  final AppStore store;
  final PlayerController player;
  const StatsScreen(this.store, this.player, {super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsRange _range = StatsRange.month;
  @override
  Widget build(BuildContext context) {
    final s = summarize(widget.store.events, _range);
    return Scaffold(
      appBar: AppBar(title: const Text('Most Played')),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SegmentedButton<StatsRange>(
            segments: StatsRange.values
                .map((r) =>
                    ButtonSegment(value: r, label: Text(r.label.split(' ').last)))
                .toList(),
            selected: {_range},
            onSelectionChanged: (v) => setState(() => _range = v.first),
          ),
        ),
        if (s.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 64),
            child: EmptyState(Icons.bar_chart_rounded, 'No listening yet',
                'Play some songs and your most played, top artists and Wrapped will grow here.'),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _stat('${s.totalMinutes}', 'minutes'),
                      _stat('${s.totalPlays}', 'plays'),
                      _stat('${s.uniqueArtists}', 'artists'),
                      _stat('${s.streakDays}d', 'streak'),
                    ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              WrappedScreen(widget.store, _range))),
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: Text('Open ${_range.label} Wrapped'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final queue = s.topSongs
                        .map((e) => widget.store.byId(e.key))
                        .whereType<Track>()
                        .toList();
                    if (queue.isNotEmpty) {
                      widget.player.playQueue(queue, 0);
                    }
                  },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Listen to my Rewind'),
                ),
              ),
            ]),
          ),
          const SectionTitle('Top songs'),
          for (var i = 0; i < s.topSongs.take(20).length; i++)
            _rankedSong(i, s.topSongs[i]),
          const SectionTitle('Top artists'),
          for (var i = 0; i < s.topArtists.take(10).length; i++)
            _rankedRow(i, s.topArtists[i], Icons.person_rounded),
          const SectionTitle('Top albums'),
          for (var i = 0; i < s.topAlbums.take(10).length; i++)
            _rankedRow(i, s.topAlbums[i], Icons.album_rounded),
          if (s.topGenres.isNotEmpty) ...[
            const SectionTitle('Top genres'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final g in s.topGenres.take(8))
                  Chip(label: Text('${g.title} • ${g.plays}')),
              ]),
            ),
          ],
          const SizedBox(height: 32),
        ],
      ]),
    );
  }

  Widget _stat(String v, String label) => Column(children: [
        Text(v,
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Theme.of(context).colorScheme.primary)),
        Text(label,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12)),
      ]);

  Widget _rankedSong(int i, Ranked r) {
    final track = widget.store.byId(r.key);
    if (track == null) return _rankedRow(i, r, Icons.music_note_rounded);
    final queue = summarize(widget.store.events, _range)
        .topSongs
        .map((e) => widget.store.byId(e.key))
        .whereType<Track>()
        .toList();
    return TrackTile(track, widget.store, widget.player,
        queueContext: queue,
        indexInQueue: queue.indexOf(track),
        trailingText: '${r.plays} plays • ${track.artist}');
  }

  Widget _rankedRow(int i, Ranked r, IconData icon) => ListTile(
        leading: CircleAvatar(
            child: Text('${i + 1}',
                style: const TextStyle(fontWeight: FontWeight.w800))),
        title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(r.subtitle),
        trailing: Text('${r.plays} plays'),
      );
}

class WrappedScreen extends StatefulWidget {
  final AppStore store;
  final StatsRange range;
  const WrappedScreen(this.store, this.range, {super.key});
  @override
  State<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends State<WrappedScreen> {
  final _page = PageController();
  final _shareKey = GlobalKey();
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final s = summarize(widget.store.events, widget.range);
    final accent = Theme.of(context).colorScheme.primary;
    final cards = <({String kicker, String big, String sub, IconData icon})>[
      (
        kicker: 'SABIPLAY WRAPPED',
        big: widget.range.label,
        sub: 'Your music, your story.',
        icon: Icons.auto_awesome_rounded
      ),
      (
        kicker: 'YOU LISTENED FOR',
        big: '${s.totalMinutes} minutes',
        sub: '${s.totalPlays} plays across ${s.uniqueTracks} songs',
        icon: Icons.schedule_rounded
      ),
      if (s.topArtists.isNotEmpty)
        (
          kicker: 'TOP ARTIST',
          big: s.topArtists.first.title,
          sub: '${s.topArtists.first.plays} plays',
          icon: Icons.person_rounded
        ),
      if (s.topSongs.isNotEmpty)
        (
          kicker: 'TOP SONG',
          big: s.topSongs.first.title,
          sub: '${s.topSongs.first.subtitle} • ${s.topSongs.first.plays} plays',
          icon: Icons.music_note_rounded
        ),
      if (s.topAlbums.isNotEmpty)
        (
          kicker: 'TOP ALBUM',
          big: s.topAlbums.first.title,
          sub: s.topAlbums.first.subtitle,
          icon: Icons.album_rounded
        ),
      if (s.topGenres.isNotEmpty)
        (
          kicker: 'TOP GENRE',
          big: s.topGenres.first.title,
          sub: '${s.topGenres.first.plays} plays',
          icon: Icons.category_rounded
        ),
      (
        kicker: 'YOUR STREAK',
        big: '${s.streakDays} days',
        sub: s.peakHour >= 0
            ? 'You listen most around ${s.peakHour}:00'
            : 'Keep the music going',
        icon: Icons.local_fire_department_rounded
      ),
      (
        kicker: 'THAT\'S A WRAP',
        big: 'SabiPlay Music',
        sub: 'Built by Omotoso Omotayo Olawande',
        icon: Icons.favorite_rounded
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wrapped'),
        actions: [
          IconButton(
              icon: const Icon(Icons.share_rounded),
              tooltip: 'Share this card',
              onPressed: _share),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: PageView.builder(
            controller: _page,
            itemCount: cards.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) {
              final c = cards[i];
              final hue = (accent.toARGB32() + i * 47) % 360;
              return Padding(
                padding: const EdgeInsets.all(20),
                child: RepaintBoundary(
                  key: i == _index ? _shareKey : null,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(32),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          HSLColor.fromAHSL(1, hue.toDouble(), .65, .32)
                              .toColor(),
                          HSLColor.fromAHSL(
                                  1, (hue + 60) % 360, .7, .16)
                              .toColor(),
                        ],
                      ),
                    ),
                    padding: const EdgeInsets.all(28),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(c.icon, color: Colors.white, size: 44),
                          const Spacer(),
                          Text(c.kicker,
                              style: const TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2)),
                          const SizedBox(height: 10),
                          Text(c.big,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 40,
                                  fontWeight: FontWeight.w900,
                                  height: 1.05)),
                          const SizedBox(height: 10),
                          Text(c.sub,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 16)),
                          const SizedBox(height: 24),
                          const Text('SabiPlay Music',
                              style: TextStyle(
                                  color: Colors.white54,
                                  fontWeight: FontWeight.w700)),
                        ]),
                  ),
                ),
              );
            },
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < cards.length; i++)
            Container(
              width: i == _index ? 22 : 8, height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 16),
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: i == _index
                      ? accent
                      : Theme.of(context).colorScheme.surfaceContainerHighest),
            ),
        ]),
      ]),
    );
  }

  Future<void> _share() async {
    try {
      final boundary = _shareKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/sabiplay-wrapped.png');
      await file.writeAsBytes(data.buffer.asUint8List());
      await SharePlus.instance.share(ShareParams(
          files: [XFile(file.path)], text: 'My SabiPlay Wrapped'));
    } catch (_) {
      if (mounted) toast(context, 'Sharing is not available right now');
    }
  }
}
