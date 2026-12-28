import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'editor.dart';
import 'models.dart';
import 'player.dart';
import 'stats.dart';
import 'store.dart';
import 'track_widgets.dart';
import 'ui.dart';
import 'wrapped.dart';
import '../online/online.dart';
import '../online/online_screens.dart';

Map<String, List<Track>> groupBy(List<Track> tracks, String Function(Track) k) {
  final m = <String, List<Track>>{};
  for (final t in tracks) {
    m.putIfAbsent(k(t), () => []).add(t);
  }
  return m;
}

class HomeScreen extends StatelessWidget {
  final AppStore store;
  final PlayerController player;
  final VoidCallback onAddFolder;
  final OnlinePlayer? online;
  const HomeScreen(this.store, this.player, this.onAddFolder,
      {super.key, this.online});
  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 17
            ? 'Good afternoon'
            : 'Good evening';
    if (store.tracks.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('SabiPlay Music')),
        body: ListView(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(greeting,
                      style: const TextStyle(
                          fontSize: 28, fontWeight: FontWeight.w900)),
                  Text('Online charts and full songs, plus your own files.',
                      style: TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant)),
                ]),
          ),
          if (online != null) OnlineShelves(online!, store, player),
          const SectionTitle('Your local library'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.library_music_rounded),
                title: const Text('Your music, beautifully played'),
                subtitle: Text(store.permissionDenied
                    ? 'Allow music access so SabiPlay can find songs on this phone.'
                    : 'No local songs found yet. Add a folder or grant music access.'),
                trailing: FilledButton(
                    onPressed: store.scan,
                    child: Text(
                        store.permissionDenied ? 'Grant access' : 'Scan')),
              ),
            ),
          ),
          const CreditStrip(),
          const SizedBox(height: 90),
        ]),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: onAddFolder,
            icon: const Icon(Icons.folder_open_rounded),
            label: const Text('Add folder')),
      );
    }
    final recent = [...store.tracks]
      ..sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
    final counts = store.playCounts();
    final mostPlayed = store.tracks.where((t) => (counts[t.id] ?? 0) > 0).toList()
      ..sort((a, b) => (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0));
    final historyTracks = store.history
        .map(store.byId)
        .whereType<Track>()
        .take(10)
        .toList();
    final summary = summarize(store.events, StatsRange.month);
    return Scaffold(
      appBar: AppBar(title: const Text('SabiPlay Music'), actions: [
        IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Rescan library',
            onPressed: store.scan),
      ]),
      body: RefreshIndicator(
        onRefresh: store.scan,
        child: ListView(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(greeting,
                      style: const TextStyle(
                          fontSize: 28, fontWeight: FontWeight.w900)),
                  Text(
                      '${store.tracks.length} songs • ${store.lyricsReadyCount} with lyrics • works offline',
                      style: TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant)),
                ]),
          ),
          if (store.scanning)
            const Padding(
                padding: EdgeInsets.all(16),
                child: LinearProgressIndicator()),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(children: [
              Expanded(
                  child: FilledButton.icon(
                      onPressed: () => player.playShuffled(store.tracks),
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Shuffle all'))),
              const SizedBox(width: 10),
              Expanded(
                  child: OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => StatsScreen(store, player))),
                      icon: const Icon(Icons.bar_chart_rounded),
                      label: const Text('Most Played'))),
            ]),
          ),
          if (online != null) OnlineShelves(online!, store, player),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Card(
              child: ListTile(
                leading: Icon(Icons.lyrics_rounded,
                    color: Theme.of(context).colorScheme.primary),
                title: const Text('Tap a lyric, jump to it',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(
                    '${store.lyricsReadyCount} of ${store.tracks.length} songs have synced lyrics • tap the cover while playing'),
                trailing: IconButton(
                    icon: const Icon(Icons.download_rounded),
                    tooltip: 'Find lyrics for my library',
                    onPressed: () {
                      store.clearLyricsMissing();
                      store.fetchMissingLyrics();
                      toast(context, 'Finding lyrics for your library…');
                    }),
              ),
            ),
          ),
          if (!summary.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Card(
                child: ListTile(
                  leading: Icon(Icons.auto_awesome_rounded,
                      color: Theme.of(context).colorScheme.primary),
                  title: const Text('Your listening, rewound',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                      '${summary.totalMinutes} minutes this month • top: ${summary.topArtists.isEmpty ? '—' : summary.topArtists.first.title}'),
                  trailing: IconButton(
                      icon: const Icon(Icons.play_circle_fill_rounded),
                      tooltip: 'Listen to my Rewind playlist',
                      onPressed: () {
                        final queue = summary.topSongs
                            .map((e) => store.byId(e.key))
                            .whereType<Track>()
                            .toList();
                        if (queue.isNotEmpty) player.playQueue(queue, 0);
                      }),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              WrappedScreen(store, StatsRange.month))),
                ),
              ),
            ),
          if (historyTracks.isNotEmpty) ...[
            const SectionTitle('Continue listening'),
            SizedBox(
              height: 196,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: historyTracks.length,
                itemBuilder: (context, i) =>
                    _albumCard(context, historyTracks[i], historyTracks, i),
              ),
            ),
          ],
          ..._madeForYou(context, counts, recent),
          if (mostPlayed.isNotEmpty) ...[
            SectionTitle('Your Top 50',
                onMore: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => CollectionScreen(
                            'Your Top 50',
                            mostPlayed.take(50).toList(),
                            store,
                            player,
                            subtitle:
                                'Your most played songs, ranked by you.')))),
            for (var i = 0; i < mostPlayed.take(5).length; i++)
              TrackTile(mostPlayed[i], store, player,
                  queueContext: mostPlayed.take(50).toList(),
                  indexInQueue: i,
                  trailingText:
                      '${counts[mostPlayed[i].id] ?? 0} plays • ${mostPlayed[i].artist}'),
          ],
          const SectionTitle('Recently added'),
          for (var i = 0; i < recent.take(8).length; i++)
            TrackTile(recent[i], store, player,
                queueContext: recent.take(30).toList(), indexInQueue: i),
          const CreditStrip(),
          const SizedBox(height: 90),
        ]),
      ),
    );
  }

  /// Local mixes from library + history (Freefy "Made for you" pattern,
  /// generated on-device from the user's own files).
  List<Widget> _madeForYou(
      BuildContext context, Map<String, int> counts, List<Track> recent) {
    final mixes = <(String, String, List<Track>)>[];
    final forgotten = store.tracks
        .where((t) =>
            store.liked.contains(t.id) && !store.history.take(20).contains(t.id))
        .toList();
    if (forgotten.length >= 3) {
      mixes.add(('Forgotten favourites', 'Liked songs you have not played lately',
          forgotten.take(30).toList()));
    }
    final genres = groupBy(
        store.tracks.where((t) => t.genre.isNotEmpty).toList(),
        (t) => t.genre);
    if (genres.isNotEmpty) {
      final topGenre = genres.entries.reduce(
          (a, b) => a.value.length >= b.value.length ? a : b);
      if (topGenre.value.length >= 4) {
        final seedArtists =
            topGenre.value.map((t) => t.artist).toSet().take(3).join(', ');
        mixes.add(('${topGenre.key} mix', seedArtists,
            topGenre.value.take(30).toList()));
      }
    }
    if (recent.length >= 4) {
      mixes.add(('New in your library', 'Recently added songs',
          recent.take(30).toList()));
    }
    final never = store.tracks.where((t) => (counts[t.id] ?? 0) == 0).toList();
    if (never.length >= 4) {
      mixes.add(('Never played gems', 'Songs waiting for a first play',
          never.take(30).toList()));
    }
    if (mixes.isEmpty) return const [];
    return [
      const SectionTitle('Made for you'),
      SizedBox(
        height: 196,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: mixes.length,
          itemBuilder: (context, i) {
            final (name, sub, tracks) = mixes[i];
            return InkWell(
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          CollectionScreen(name, tracks, store, player,
                              subtitle: sub))),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                width: 150,
                padding: const EdgeInsets.all(6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 120,
                        height: 120,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: GridView.count(
                            crossAxisCount: 2,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              for (var k = 0; k < 4; k++)
                                Artwork(tracks[k % tracks.length], store,
                                    size: 60, radius: 0),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(sub,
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
    ];
  }

  Widget _albumCard(
      BuildContext context, Track t, List<Track> queue, int i) {
    return InkWell(
      onTap: () => player.playQueue(queue, i),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 132,
        padding: const EdgeInsets.all(6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Artwork(t, store, size: 120, radius: 18),
          const SizedBox(height: 8),
          Text(t.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(t.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12)),
        ]),
      ),
    );
  }
}

class LibraryScreen extends StatefulWidget {
  final AppStore store;
  final PlayerController player;
  final OnlinePlayer? online;
  const LibraryScreen(this.store, this.player, {super.key, this.online});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _q = '';
  AppStore get store => widget.store;
  PlayerController get player => widget.player;
  @override
  Widget build(BuildContext context) {
    final albums = groupBy(store.tracks, (t) => '${t.album}|${t.albumArtist.isEmpty ? t.artist : t.albumArtist}');
    final artists = groupBy(store.tracks, (t) => t.artist);
    final genres = groupBy(store.tracks.where((t) => t.genre.isNotEmpty).toList(), (t) => t.genre);
    final folders = groupBy(store.tracks, (t) => t.folder);
    Widget door(IconData icon, String title, String sub, Widget page) =>
        Card(
          child: ListTile(
            leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Library'), actions: [
        IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Rescan',
            onPressed: store.scan),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Your library, organized',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text('Everything you love, one tap away.',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 14),
        SearchBar(
          hintText: 'Search in your library…',
          leading: const Icon(Icons.search_rounded),
          onChanged: (v) => setState(() => _q = v),
        ),
        if (_q.trim().isNotEmpty) ..._libraryResults(context),
        if (store.pinnedPlaylists.isNotEmpty) ...[
          const SectionTitle('Pinned'),
          for (final pl in store.playlists
              .where((pl) => store.pinnedPlaylists.contains(pl.id)))
            ListTile(
              leading: Icon(Icons.push_pin_rounded,
                  color: Theme.of(context).colorScheme.primary),
              title: Text(pl.name),
              subtitle: Text('${pl.trackIds.length} songs'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => CollectionScreen(
                          pl.name,
                          pl.trackIds
                              .map(store.byId)
                              .whereType<Track>()
                              .toList(),
                          store, player, playlist: pl))),
            ),
        ],
        const SizedBox(height: 10),
        door(Icons.favorite_rounded, 'Liked songs',
            '${store.liked.length} songs',
            CollectionScreen('Liked songs',
                store.tracks.where((t) => store.liked.contains(t.id)).toList(),
                store, player)),
        if (widget.online != null) ...[
          const SizedBox(height: 10),
          door(Icons.cloud_rounded, 'Liked online songs',
              '${widget.online!.likedTracks.length} songs',
              OnlineCollectionScreen('Liked online songs',
                  widget.online!.likedTracks, widget.online!, store, player,
                  subtitle: 'Full songs you liked online')),
        ],
        const SizedBox(height: 10),
        door(Icons.playlist_play_rounded, 'Playlists',
            '${store.playlists.length} playlists',
            PlaylistsScreen(store, player)),
        const SizedBox(height: 10),
        door(Icons.album_rounded, 'Albums', '${albums.length} albums',
            GroupListScreen('Albums', albums, store, player,
                icon: Icons.album_rounded)),
        const SizedBox(height: 10),
        door(Icons.person_rounded, 'Artists', '${artists.length} artists',
            ArtistListScreen(artists, store, player)),
        const SizedBox(height: 10),
        door(Icons.music_note_rounded, 'Songs',
            '${store.tracks.length} songs',
            CollectionScreen('Songs', store.tracks, store, player,
                sortable: true)),
        const SizedBox(height: 10),
        door(Icons.category_rounded, 'Genres', '${genres.length} genres',
            GroupListScreen('Genres', genres, store, player,
                icon: Icons.category_rounded)),
        const SizedBox(height: 10),
        door(Icons.folder_rounded, 'Folders', '${folders.length} folders',
            GroupListScreen('Folders', folders, store, player,
                icon: Icons.folder_rounded, folderNames: true)),
        const SizedBox(height: 10),
        door(Icons.history_rounded, 'History', 'Recently played',
            CollectionScreen(
                'History',
                store.history.map(store.byId).whereType<Track>().toList(),
                store, player)),
        const SizedBox(height: 10),
        door(Icons.bar_chart_rounded, 'Your listening, rewound',
            'Most played, Top 50, Wrapped',
            StatsScreen(store, player)),
        const SizedBox(height: 90),
      ]),
    );
  }
}

extension on _LibraryScreenState {
  List<Widget> _libraryResults(BuildContext context) {
    final tokens =
        cleanName(_q).split(' ').where((w) => w.isNotEmpty).toList();
    bool matches(String hay) => tokens.every(cleanName(hay).contains);
    final songs = store.tracks
        .where((t) => matches('${t.title} ${t.artist} ${t.album}'))
        .take(20)
        .toList();
    final playlists =
        store.playlists.where((pl) => matches(pl.name)).toList();
    if (songs.isEmpty && playlists.isEmpty) {
      return const [
        Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('No matches in your library.')),
      ];
    }
    return [
      const SectionTitle('Results'),
      for (final pl in playlists)
        ListTile(
          leading: const Icon(Icons.playlist_play_rounded),
          title: Text(pl.name),
          subtitle: Text('Playlist • ${pl.trackIds.length} songs'),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => CollectionScreen(
                      pl.name,
                      pl.trackIds.map(store.byId).whereType<Track>().toList(),
                      store, player, playlist: pl))),
        ),
      for (var i = 0; i < songs.length; i++)
        TrackTile(songs[i], store, player,
            queueContext: songs, indexInQueue: i),
    ];
  }
}

class CollectionScreen extends StatefulWidget {
  final String title;
  final List<Track> tracks;
  final AppStore store;
  final PlayerController player;
  final bool sortable;
  final String? subtitle;
  final Playlist? playlist;
  const CollectionScreen(this.title, this.tracks, this.store, this.player,
      {super.key, this.sortable = false, this.subtitle, this.playlist});
  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  String _sort = 'Original order';
  @override
  Widget build(BuildContext context) {
    var tracks = [...widget.tracks];
    switch (_sort) {
      case 'Artist':
        tracks.sort((a, b) => a.artist.compareTo(b.artist));
        break;
      case 'Album':
        tracks.sort((a, b) => a.album.compareTo(b.album));
        break;
      case 'Recently added':
        tracks.sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
        break;
      case 'Duration':
        tracks.sort((a, b) => b.durationMs.compareTo(a.durationMs));
        break;
      case 'Title':
        tracks.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      default:
        break; // Original order: album/playlist/Top-50 order is meaningful.
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), actions: [
        if (widget.sortable)
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort_rounded),
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [
              for (final s in ['Original order', 'Title', 'Artist', 'Album', 'Recently added', 'Duration'])
                PopupMenuItem(value: s, child: Text(s))
            ],
          ),
        if (tracks.isNotEmpty)
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'batch') {
                await Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => TagEditorScreen(tracks.first,
                            widget.store, batch: tracks)));
                setState(() {});
              } else if (v == 'm3u') {
                await _exportM3u(context, tracks);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'batch', child: Text('Batch edit tags')),
              PopupMenuItem(value: 'm3u', child: Text('Export M3U')),
            ],
          ),
      ]),
      body: tracks.isEmpty
          ? const EmptyState(Icons.music_off_rounded, 'Nothing here yet',
              'Songs will appear here as your library grows.')
          : ListView.builder(
              itemCount: tracks.length + 2,
              itemBuilder: (context, i) {
                if (i == 0) {
                  final hue =
                      (tracks.first.album.hashCode % 360).abs().toDouble();
                  return Container(
                    margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          HSLColor.fromAHSL(1, hue, .5, .30).toColor(),
                          HSLColor.fromAHSL(1, (hue + 40) % 360, .55, .16)
                              .toColor(),
                        ],
                      ),
                    ),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Artwork(tracks.first, widget.store,
                              size: 132, radius: 18),
                          const SizedBox(height: 16),
                          Text(widget.title,
                              style: const TextStyle(
                                  fontSize: 30,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.5,
                                  color: Colors.white)),
                          Text(
                              widget.subtitle ??
                                  '${tracks.length} songs',
                              style: const TextStyle(color: Colors.white70)),
                          const SizedBox(height: 16),
                          Row(children: [
                            FilledButton.icon(
                                onPressed: () =>
                                    widget.player.playQueue(tracks, 0),
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: const Text('Play')),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                                onPressed: () =>
                                    widget.player.playShuffled(tracks),
                                icon: const Icon(Icons.shuffle_rounded),
                                label: const Text('Shuffle')),
                          ]),
                        ]),
                  );
                }
                if (i == tracks.length + 1) {
                  return const SizedBox(height: 90);
                }
                final ti = i - 1;
                return TrackTile(tracks[ti], widget.store, widget.player,
                    queueContext: tracks,
                    indexInQueue: ti,
                    onRemove: widget.playlist == null
                        ? null
                        : () {
                            widget.playlist!.trackIds.remove(tracks[ti].id);
                            widget.store.saveUserData();
                            setState(() => widget.tracks.remove(tracks[ti]));
                          });
              },
            ),
    );
  }

  Future<void> _exportM3u(BuildContext context, List<Track> tracks) async {
    final content = StringBuffer('#EXTM3U\n');
    for (final t in tracks) {
      content.writeln(
          '#EXTINF:${t.durationMs ~/ 1000},${t.artist} - ${t.title}');
      content.writeln(t.path ?? t.id);
    }
    final path = await FilePicker.saveFile(
        dialogTitle: 'Export playlist',
        fileName: '${widget.title}.m3u',
        bytes: utf8.encode(content.toString()));
    if (path != null && context.mounted) toast(context, 'Playlist exported');
  }
}

class GroupListScreen extends StatelessWidget {
  final String title;
  final Map<String, List<Track>> groups;
  final AppStore store;
  final PlayerController player;
  final IconData icon;
  final bool folderNames;
  const GroupListScreen(this.title, this.groups, this.store, this.player,
      {super.key, required this.icon, this.folderNames = false});
  @override
  Widget build(BuildContext context) {
    final keys = groups.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: keys.isEmpty
          ? EmptyState(icon, 'Nothing here yet',
              'Add songs with this information and they will be grouped here.')
          : ListView.builder(
              itemCount: keys.length,
              itemBuilder: (context, i) {
                final k = keys[i];
                final tracks = groups[k]!;
                final name = folderNames
                    ? k.replaceAll('\\', '/').split('/').last
                    : k.split('|').first;
                final sub = k.contains('|')
                    ? '${k.split('|').last} • ${tracks.length} songs'
                    : '${tracks.length} songs';
                return ListTile(
                  leading: Artwork(tracks.first, store),
                  title: Text(name.isEmpty ? k : name,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => CollectionScreen(
                              name.isEmpty ? k : name, tracks, store, player,
                              subtitle: sub))),
                );
              },
            ),
    );
  }
}

class ArtistListScreen extends StatelessWidget {
  final Map<String, List<Track>> artists;
  final AppStore store;
  final PlayerController player;
  const ArtistListScreen(this.artists, this.store, this.player, {super.key});
  @override
  Widget build(BuildContext context) {
    final keys = artists.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Artists')),
      body: ListView.builder(
        itemCount: keys.length,
        itemBuilder: (context, i) {
          final name = keys[i];
          final tracks = artists[name]!;
          final albumCount = tracks.map((t) => t.album).toSet().length;
          return ListTile(
            leading: CircleAvatar(
                child: Text(name.isEmpty ? '?' : name[0].toUpperCase())),
            title: Text(name),
            subtitle: Text('$albumCount albums • ${tracks.length} songs'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        ArtistScreen(name, tracks, store, player))),
          );
        },
      ),
    );
  }
}

/// Artist page — Albums FIRST (user requirement), then top songs.
class ArtistScreen extends StatelessWidget {
  final String name;
  final List<Track> tracks;
  final AppStore store;
  final PlayerController player;
  const ArtistScreen(this.name, this.tracks, this.store, this.player,
      {super.key});
  @override
  Widget build(BuildContext context) {
    final albums = groupBy(tracks, (t) => t.album);
    final counts = store.playCounts();
    final top = [...tracks]
      ..sort((a, b) => (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0));
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            if (tracks.isNotEmpty)
              Artwork(tracks.first, store, size: 72, radius: 36),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w900)),
                    Text('${albums.length} albums • ${tracks.length} songs'),
                  ]),
            ),
            FilledButton.icon(
                onPressed: () => player.playQueue(tracks, 0),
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
            itemCount: albums.length,
            itemBuilder: (context, i) {
              final album = albums.keys.elementAt(i);
              final albumTracks = albums[album]!
                ..sort((a, b) => a.trackNo.compareTo(b.trackNo));
              return InkWell(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => CollectionScreen(
                            album, albumTracks, store, player,
                            subtitle: name))),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  width: 142,
                  padding: const EdgeInsets.all(6),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Artwork(albumTracks.first, store,
                            size: 130, radius: 18),
                        const SizedBox(height: 8),
                        Text(album,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        Text('${albumTracks.length} songs',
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
        for (var i = 0; i < top.take(5).length; i++)
          TrackTile(top[i], store, player,
              queueContext: top,
              indexInQueue: i,
              trailingText:
                  '${i + 1} • ${counts[top[i].id] ?? 0} plays • ${fmtDur(top[i].duration)}'),
        ..._artistExtras(context, counts),
        const SectionTitle('All songs'),
        for (var i = 0; i < tracks.length; i++)
          TrackTile(tracks[i], store, player,
              queueContext: tracks, indexInQueue: i),
        const SizedBox(height: 90),
      ]),
    );
  }
}

extension on ArtistScreen {
  List<Widget> _artistExtras(BuildContext context, Map<String, int> counts) {
    final genres = tracks.map((t) => t.genre).where((g) => g.isNotEmpty).toSet();
    final years = tracks.map((t) => t.year).where((y) => y > 0).toList()
      ..sort();
    final latest = [...tracks]
      ..sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
    final similar = <String, List<Track>>{};
    for (final t in store.tracks) {
      if (t.artist != name && genres.contains(t.genre)) {
        similar.putIfAbsent(t.artist, () => []).add(t);
      }
    }
    final similarNames = similar.keys.take(8).toList();
    return [
      if (latest.isNotEmpty) ...[
        const SectionTitle('Latest added'),
        TrackTile(latest.first, store, player,
            queueContext: latest, indexInQueue: 0),
      ],
      if (similarNames.isNotEmpty) ...[
        const SectionTitle('More like this in your library'),
        SizedBox(
          height: 150,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: similarNames.length,
            itemBuilder: (context, i) {
              final a = similarNames[i];
              final aTracks = similar[a]!;
              return InkWell(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            ArtistScreen(a, aTracks, store, player))),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  width: 110,
                  padding: const EdgeInsets.all(6),
                  child: Column(children: [
                    Artwork(aTracks.first, store, size: 88, radius: 44),
                    const SizedBox(height: 8),
                    Text(a,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                ),
              );
            },
          ),
        ),
      ],
      const SectionTitle('About'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
            '${tracks.length} songs in your library'
            '${genres.isEmpty ? '' : ' • ${genres.join(', ')}'}'
            '${years.isEmpty ? '' : ' • ${years.first}–${years.last}'}'
            ' • ${tracks.fold(0, (a, t) => a + (counts[t.id] ?? 0))} plays by you.',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ),
    ];
  }
}

class PlaylistsScreen extends StatelessWidget {
  final AppStore store;
  final PlayerController player;
  const PlaylistsScreen(this.store, this.player, {super.key});
  @override
  Widget build(BuildContext context) {
    final counts = store.playCounts();
    final smart = <(String, IconData, List<Track>)>[
      ('Most played', Icons.bar_chart_rounded,
          ([...store.tracks]
                ..sort((a, b) =>
                    (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0)))
              .where((t) => (counts[t.id] ?? 0) > 0)
              .take(50)
              .toList()),
      ('Recently added', Icons.new_releases_rounded,
          ([...store.tracks]
                ..sort((a, b) => b.dateAdded.compareTo(a.dateAdded)))
              .take(50)
              .toList()),
      ('Never played', Icons.visibility_off_rounded,
          store.tracks.where((t) => (counts[t.id] ?? 0) == 0).toList()),
      ('Favourites', Icons.favorite_rounded,
          store.tracks.where((t) => store.liked.contains(t.id)).toList()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Playlists'), actions: [
        IconButton(
            icon: const Icon(Icons.file_upload_rounded),
            tooltip: 'Import M3U',
            onPressed: () => _importM3u(context)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final name = await promptText(context, 'New playlist', 'Name');
          if (name != null && name.trim().isNotEmpty) {
            store.createPlaylist(name.trim());
          }
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New'),
      ),
      body: ListView(children: [
        const SectionTitle('Smart playlists'),
        for (final (name, icon, tracks) in smart)
          ListTile(
            leading: Icon(icon,
                color: Theme.of(context).colorScheme.primary),
            title: Text(name),
            subtitle: Text('${tracks.length} songs'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        CollectionScreen(name, tracks, store, player))),
          ),
        const SectionTitle('Your playlists'),
        if (store.playlists.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('No playlists yet. Tap New to create one.'),
          ),
        for (final pl in ([...store.playlists]..sort((a, b) {
          final pa = store.pinnedPlaylists.contains(a.id) ? 0 : 1;
          final pb = store.pinnedPlaylists.contains(b.id) ? 0 : 1;
          return pa != pb ? pa.compareTo(pb) : a.name.compareTo(b.name);
        })))
          ListTile(
            leading: Icon(
                store.pinnedPlaylists.contains(pl.id)
                    ? Icons.push_pin_rounded
                    : Icons.playlist_play_rounded,
                color: store.pinnedPlaylists.contains(pl.id)
                    ? Theme.of(context).colorScheme.primary
                    : null),
            title: Text(pl.name),
            subtitle: Text(
                '${pl.trackIds.length} songs${pl.folder.isEmpty ? '' : ' • ${pl.folder}'}'),
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'rename') {
                  final name = await promptText(context, 'Rename playlist',
                      'Name', initial: pl.name);
                  if (name != null && name.trim().isNotEmpty) {
                    pl.name = name.trim();
                    store.saveUserData();
                  }
                } else if (v == 'folder') {
                  final folder = await showModalBottomSheet<String>(
                    context: context,
                    showDragHandle: true,
                    builder: (ctx) => SafeArea(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const ListTile(
                            title: Text('Move to folder',
                                style: TextStyle(fontWeight: FontWeight.w800))),
                        ListTile(
                            title: const Text('No folder'),
                            onTap: () => Navigator.pop(ctx, '')),
                        for (final f in store.playlistFolders)
                          ListTile(
                              leading: const Icon(Icons.folder_rounded),
                              title: Text(f),
                              onTap: () => Navigator.pop(ctx, f)),
                      ]),
                    ),
                  );
                  if (folder != null) {
                    pl.folder = folder;
                    store.saveUserData();
                  }
                } else if (v == 'pin') {
                  store.pinnedPlaylists.contains(pl.id)
                      ? store.pinnedPlaylists.remove(pl.id)
                      : store.pinnedPlaylists.add(pl.id);
                  store.saveUserData();
                } else if (v == 'delete') {
                  store.playlists.remove(pl);
                  store.pinnedPlaylists.remove(pl.id);
                  store.saveUserData();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'pin',
                    child: Text(store.pinnedPlaylists.contains(pl.id)
                        ? 'Unpin'
                        : 'Pin to top')),
                const PopupMenuItem(
                    value: 'folder', child: Text('Move to folder')),
                const PopupMenuItem(value: 'rename', child: Text('Rename')),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => CollectionScreen(
                        pl.name,
                        pl.trackIds
                            .map(store.byId)
                            .whereType<Track>()
                            .toList(),
                        store, player, playlist: pl))),
          ),
        const SizedBox(height: 90),
      ]),
    );
  }

  Future<void> _importM3u(BuildContext context) async {
    final res = await FilePicker.pickFiles(
        type: FileType.custom, allowedExtensions: ['m3u', 'm3u8']);
    final path = res.isEmpty ? null : res.single.path;
    if (path == null) return;
    try {
      final lines = await File(path).readAsLines();
      final ids = <String>[];
      for (final line in lines) {
        final p = line.trim();
        if (p.isEmpty || p.startsWith('#')) continue;
        final match = store.tracks.where((t) =>
            t.path == p || t.id == p || (t.path ?? '').endsWith(p));
        if (match.isNotEmpty) ids.add(match.first.id);
      }
      final name = path.replaceAll('\\', '/').split('/').last.split('.').first;
      final pl = store.createPlaylist(name);
      pl.trackIds.addAll(ids);
      store.saveUserData();
      if (context.mounted) {
        toast(context, 'Imported ${ids.length} songs into $name');
      }
    } catch (_) {
      if (context.mounted) toast(context, 'Could not read that playlist file');
    }
  }
}

class SearchScreen extends StatefulWidget {
  final AppStore store;
  final PlayerController player;
  final OnlinePlayer? online;
  const SearchScreen(this.store, this.player, {super.key, this.online});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _q = '';
  bool _onlineMode = true;
  @override
  Widget build(BuildContext context) {
    final q = cleanName(_q);
    final tokens = q.split(' ').where((w) => w.isNotEmpty).toList();
    bool matches(String hay) {
      final h = cleanName(hay);
      return tokens.every(h.contains);
    }

    final results = q.isEmpty
        ? <Track>[]
        : widget.store.tracks
            .where((t) => matches('${t.title} ${t.artist} ${t.album} ${t.genre}'))
            .toList();
    final artists = q.isEmpty
        ? <String>[]
        : groupBy(widget.store.tracks, (t) => t.artist)
            .keys
            .where(matches)
            .toList();
    final albums = q.isEmpty
        ? <String, List<Track>>{}
        : Map.fromEntries(
            groupBy(widget.store.tracks, (t) => t.album)
                .entries
                .where((e) => matches(e.key)));
    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SearchBar(
            hintText: 'Songs, artists, albums…',
            leading: const Icon(Icons.search_rounded),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        if (widget.online != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                    value: true,
                    icon: Icon(Icons.public_rounded),
                    label: Text('Online')),
                ButtonSegment(
                    value: false,
                    icon: Icon(Icons.library_music_rounded),
                    label: Text('On this device')),
              ],
              selected: {_onlineMode},
              onSelectionChanged: (v) =>
                  setState(() => _onlineMode = v.first),
            ),
          ),
        if (_onlineMode && widget.online != null)
          Expanded(
              child: _OnlineSearchResults(
                  _q, widget.online!, widget.store, widget.player))
        else
        Expanded(
          child: q.isEmpty
              ? const EmptyState(Icons.search_rounded, 'Search your library',
                  'Everything is on this device — instant, offline.')
              : ListView.builder(
                  itemCount: artists.length + albums.length + results.length + 1,
                  itemBuilder: (context, i) {
                    if (i < artists.length) {
                      final a = artists[i];
                      final aTracks = widget.store.tracks
                          .where((t) => t.artist == a)
                          .toList();
                      return ListTile(
                        leading: Artwork(aTracks.first, widget.store,
                            size: 48, radius: 24),
                        title: Text(a),
                        subtitle: Text('Artist • ${aTracks.length} songs'),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => ArtistScreen(
                                    a, aTracks, widget.store, widget.player))),
                      );
                    }
                    final ai = i - artists.length;
                    if (ai < albums.length) {
                      final album = albums.keys.elementAt(ai);
                      final aTracks = albums[album]!;
                      return ListTile(
                        leading: Artwork(aTracks.first, widget.store, size: 48),
                        title: Text(album),
                        subtitle: Text(
                            'Album • ${aTracks.first.artist} • ${aTracks.length} songs'),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => CollectionScreen(
                                    album, aTracks, widget.store, widget.player,
                                    subtitle: aTracks.first.artist))),
                      );
                    }
                    final ti = ai - albums.length;
                    if (ti < results.length) {
                      return TrackTile(results[ti], widget.store, widget.player,
                          queueContext: results, indexInQueue: ti);
                    }
                    if (results.isEmpty && artists.isEmpty && albums.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.only(top: 48),
                        child: EmptyState(Icons.search_off_rounded,
                            'No matches', 'Try another title or artist.'),
                      );
                    }
                    return const SizedBox(height: 90);
                  },
                ),
        ),
      ]),
    );
  }
}


/// Create destination (Freefy pattern): creation/import as a first-class
/// tab, not buried in menus.
class CreateScreen extends StatelessWidget {
  final AppStore store;
  final PlayerController player;
  final VoidCallback onAddFolder;
  final VoidCallback onOpenSettings;
  const CreateScreen(this.store, this.player, this.onAddFolder,
      this.onOpenSettings,
      {super.key});
  @override
  Widget build(BuildContext context) {
    final needsFix = store.tracks
        .where((t) =>
            t.artist == 'Unknown artist' || t.album == 'Unknown album')
        .toList();
    Widget action(IconData icon, String title, String sub, VoidCallback tap) =>
        Card(
          child: ListTile(
            leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
            title: Text(title,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: tap,
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Create')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Make it yours',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text('Playlists, folders, imports and fixes — all on this device.',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        action(Icons.playlist_add_rounded, 'New playlist',
            'Build a playlist from your songs', () async {
          final name = await promptText(context, 'New playlist', 'Name');
          if (name != null && name.trim().isNotEmpty) {
            store.createPlaylist(name.trim());
            if (context.mounted) toast(context, 'Playlist created');
          }
        }),
        const SizedBox(height: 10),
        action(Icons.create_new_folder_rounded, 'New playlist folder',
            'Group playlists your way', () async {
          final name = await promptText(context, 'New folder', 'Folder name');
          if (name != null &&
              name.trim().isNotEmpty &&
              !store.playlistFolders.contains(name.trim())) {
            store.playlistFolders.add(name.trim());
            store.saveUserData();
            if (context.mounted) toast(context, 'Folder created');
          }
        }),
        const SizedBox(height: 10),
        action(Icons.file_upload_rounded, 'Import playlist',
            'Import an M3U playlist file', () {
          Navigator.push(context,
              MaterialPageRoute(builder: (_) => PlaylistsScreen(store, player)));
        }),
        const SizedBox(height: 10),
        action(Icons.folder_open_rounded, 'Add music folder',
            'Watch a folder for songs', onAddFolder),
        const SizedBox(height: 10),
        action(Icons.refresh_rounded, 'Rescan library',
            store.scanMessage, store.scan),
        const SizedBox(height: 10),
        action(Icons.auto_fix_high_rounded, 'Fix tags',
            needsFix.isEmpty
                ? 'Every song has artist and album tags'
                : '${needsFix.length} songs need artist/album fixes', () {
          if (needsFix.isEmpty) {
            toast(context, 'Nothing to fix — tags look complete');
            return;
          }
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => CollectionScreen(
                      'Needs tag fixes', needsFix, store, player,
                      subtitle:
                          'Long-press a song → Edit tags, or use batch edit.')));
        }),
        const SizedBox(height: 10),
        action(Icons.lyrics_rounded, 'Find lyrics for my library',
            'Tap a lyric, jump to it — synced automatically', () {
          store.clearLyricsMissing();
          store.fetchMissingLyrics();
          toast(context, 'Finding lyrics for your library…');
        }),
        const SizedBox(height: 10),
        action(Icons.settings_rounded, 'Settings',
            'Themes, lyrics, backup and about', onOpenSettings),
        const SizedBox(height: 90),
      ]),
    );
  }
}


class _OnlineSearchResults extends StatefulWidget {
  final String query;
  final OnlinePlayer online;
  final AppStore store;
  final PlayerController player;
  const _OnlineSearchResults(this.query, this.online, this.store, this.player);
  @override
  State<_OnlineSearchResults> createState() => _OnlineSearchResultsState();
}

class _OnlineSearchResultsState extends State<_OnlineSearchResults> {
  String _loadedFor = '';
  bool _loading = false;
  String? _error;
  List<dynamic> _tracks = [], _artists = [], _albums = [];

  @override
  void didUpdateWidget(_OnlineSearchResults old) {
    super.didUpdateWidget(old);
    if (widget.query.trim() != _loadedFor &&
        widget.query.trim().length >= 2) {
      _load(widget.query.trim());
    }
  }

  Future<void> _load(String q) async {
    _loadedFor = q;
    setState(() {
      _loading = true;
      _error = null;
    });
    // Debounce typing.
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted || widget.query.trim() != q) return;
    try {
      final r = await Future.wait([
        widget.online.catalog.searchTracks(q),
        widget.online.catalog.searchArtists(q).catchError((_) => <OnlineArtist>[]),
        widget.online.catalog.searchAlbums(q).catchError((_) => <OnlineAlbum>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _tracks = r[0];
        _artists = r[1];
        _albums = r[2];
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Online search unavailable right now. '
              'Try "On this device" — local search always works.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.query.trim().length < 2) {
      return const EmptyState(Icons.public_rounded, 'Search online',
          'Songs, artists and albums — full songs, synced lyrics, no account needed to browse.');
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return EmptyState(Icons.cloud_off_rounded, 'Unavailable', _error!,
          actionLabel: 'Retry', onAction: () => _load(widget.query.trim()));
    }
    if (_tracks.isEmpty && _artists.isEmpty && _albums.isEmpty) {
      return const EmptyState(Icons.search_off_rounded, 'No matches',
          'Try another title or artist.');
    }
    return ListView(children: [
      if (_artists.isNotEmpty) const SectionTitle('Artists'),
      for (final a in _artists.take(5))
        ListTile(
          leading: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.network(a.pictureUrl,
                  width: 48, height: 48, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.person_rounded, size: 48))),
          title: Text(a.name),
          subtitle: const Text('Artist'),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => OnlineArtistScreen(
                      a, widget.online, widget.store, widget.player))),
        ),
      if (_albums.isNotEmpty) const SectionTitle('Albums'),
      for (final album in _albums.take(5))
        ListTile(
          leading: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(album.coverUrl,
                  width: 48, height: 48, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.album_rounded, size: 48))),
          title: Text(album.title),
          subtitle: Text('Album • ${album.artist}'),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => OnlineAlbumScreen(
                      album, widget.online, widget.store, widget.player))),
        ),
      const SectionTitle('Songs'),
      for (var i = 0; i < _tracks.length; i++)
        OnlineTrackTile(_tracks[i], _tracks.cast(), i, widget.online,
            widget.store, widget.player),
      const SizedBox(height: 90),
    ]);
  }
}
