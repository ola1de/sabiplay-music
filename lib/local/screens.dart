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
  const HomeScreen(this.store, this.player, this.onAddFolder, {super.key});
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
        body: EmptyState(
          Icons.library_music_rounded,
          'Your music, beautifully played',
          store.permissionDenied
              ? 'Allow music access so SabiPlay can find songs on this phone.'
              : 'No local songs found yet. Add a folder or grant music access.',
          actionLabel: store.permissionDenied ? 'Grant access' : 'Scan music',
          onAction: store.scan,
        ),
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
                      onPressed: () {
                        final shuffled = [...store.tracks]..shuffle();
                        player.playQueue(shuffled, 0);
                      },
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
          if (!summary.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Card(
                child: ListTile(
                  leading: Icon(Icons.auto_awesome_rounded,
                      color: Theme.of(context).colorScheme.primary),
                  title: const Text('Your month Wrapped is growing',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                      '${summary.totalMinutes} minutes • top: ${summary.topArtists.isEmpty ? '—' : summary.topArtists.first.title}'),
                  trailing: const Icon(Icons.chevron_right_rounded),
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
          if (mostPlayed.isNotEmpty) ...[
            SectionTitle('Most played',
                onMore: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => StatsScreen(store, player)))),
            for (var i = 0; i < mostPlayed.take(5).length; i++)
              TrackTile(mostPlayed[i], store, player,
                  queueContext: mostPlayed.take(20).toList(),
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

class LibraryScreen extends StatelessWidget {
  final AppStore store;
  final PlayerController player;
  const LibraryScreen(this.store, this.player, {super.key});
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
        door(Icons.favorite_rounded, 'Liked songs',
            '${store.liked.length} songs',
            CollectionScreen('Liked songs',
                store.tracks.where((t) => store.liked.contains(t.id)).toList(),
                store, player)),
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
        door(Icons.bar_chart_rounded, 'Most Played & Wrapped',
            'Stats, top songs, Wrapped',
            StatsScreen(store, player)),
        const SizedBox(height: 90),
      ]),
    );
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
  String _sort = 'Title';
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
      default:
        tracks.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), actions: [
        if (widget.sortable)
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort_rounded),
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [
              for (final s in ['Title', 'Artist', 'Album', 'Recently added', 'Duration'])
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
          : ListView(children: [
              if (widget.subtitle != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(widget.subtitle!,
                      style: TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant)),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Expanded(
                      child: FilledButton.icon(
                          onPressed: () =>
                              widget.player.playQueue(tracks, 0),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Play'))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: OutlinedButton.icon(
                          onPressed: () {
                            final s = [...tracks]..shuffle();
                            widget.player.playQueue(s, 0);
                          },
                          icon: const Icon(Icons.shuffle_rounded),
                          label: const Text('Shuffle'))),
                ]),
              ),
              for (var i = 0; i < tracks.length; i++)
                TrackTile(tracks[i], widget.store, widget.player,
                    queueContext: tracks,
                    indexInQueue: i,
                    onRemove: widget.playlist == null
                        ? null
                        : () {
                            widget.playlist!.trackIds.remove(tracks[i].id);
                            widget.store.saveUserData();
                            setState(() => widget.tracks.remove(tracks[i]));
                          }),
              const SizedBox(height: 90),
            ]),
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
            CircleAvatar(
                radius: 36,
                child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                    style: const TextStyle(fontSize: 28))),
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
        const SectionTitle('Top songs'),
        for (var i = 0; i < top.take(10).length; i++)
          TrackTile(top[i], store, player,
              queueContext: top, indexInQueue: i),
        const SectionTitle('All songs'),
        for (var i = 0; i < tracks.length; i++)
          TrackTile(tracks[i], store, player,
              queueContext: tracks, indexInQueue: i),
        const SizedBox(height: 90),
      ]),
    );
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
        for (final pl in store.playlists)
          ListTile(
            leading: const Icon(Icons.playlist_play_rounded),
            title: Text(pl.name),
            subtitle: Text('${pl.trackIds.length} songs'),
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'rename') {
                  final name = await promptText(context, 'Rename playlist',
                      'Name', initial: pl.name);
                  if (name != null && name.trim().isNotEmpty) {
                    pl.name = name.trim();
                    store.saveUserData();
                  }
                } else if (v == 'delete') {
                  store.playlists.remove(pl);
                  store.saveUserData();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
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
  const SearchScreen(this.store, this.player, {super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final q = cleanName(_q);
    final results = q.isEmpty
        ? <Track>[]
        : widget.store.tracks
            .where((t) =>
                cleanName('${t.title} ${t.artist} ${t.album} ${t.genre}')
                    .contains(q))
            .toList();
    final artists = q.isEmpty
        ? <String>[]
        : groupBy(widget.store.tracks, (t) => t.artist)
            .keys
            .where((a) => cleanName(a).contains(q))
            .toList();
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
        Expanded(
          child: q.isEmpty
              ? const EmptyState(Icons.search_rounded, 'Search your library',
                  'Everything is on this device — instant, offline.')
              : ListView(children: [
                  for (final a in artists)
                    ListTile(
                      leading: CircleAvatar(
                          child: Text(a.isEmpty ? '?' : a[0].toUpperCase())),
                      title: Text(a),
                      subtitle: const Text('Artist'),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ArtistScreen(
                                  a,
                                  widget.store.tracks
                                      .where((t) => t.artist == a)
                                      .toList(),
                                  widget.store, widget.player))),
                    ),
                  for (var i = 0; i < results.length; i++)
                    TrackTile(results[i], widget.store, widget.player,
                        queueContext: results, indexInQueue: i),
                  if (results.isEmpty && artists.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 48),
                      child: EmptyState(Icons.search_off_rounded,
                          'No matches', 'Try another title or artist.'),
                    ),
                  const SizedBox(height: 90),
                ]),
        ),
      ]),
    );
  }
}
