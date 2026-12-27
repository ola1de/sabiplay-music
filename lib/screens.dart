import 'dart:async';
import 'dart:ui';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'models.dart';
import 'player.dart';
import 'services.dart';
import 'widgets.dart';

String fmtBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  if (b < 1024 * 1024 * 1024)
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

void pushArtist(
        BuildContext c, int id, String name, String? pic) =>
    Navigator.push(
        c,
        MaterialPageRoute(
            builder: (_) =>
                ArtistScreen(artistId: id, name: name, picture: pic)));
void pushAlbum(BuildContext c, Album a) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => AlbumScreen(album: a)));
void pushRemotePlaylist(BuildContext c, RemotePlaylist p) => Navigator.push(
    c, MaterialPageRoute(builder: (_) => RemotePlaylistScreen(playlist: p)));
void pushUserPlaylist(BuildContext c, Playlist p) => Navigator.push(
    c, MaterialPageRoute(builder: (_) => UserPlaylistScreen(playlist: p)));

/// Generic track-list page (daily mixes, liked, history, genre tracks...).
class TrackListScreen extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Track> tracks;
  final String? artworkUrl;
  const TrackListScreen(
      {super.key,
      required this.title,
      this.subtitle,
      required this.tracks,
      this.artworkUrl});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: tracks.isEmpty
          ? const EmptyState(
              icon: Icons.music_off,
              title: 'Nothing here yet',
              message: 'Songs will appear here.')
          : ListView(children: [
              if (artworkUrl != null)
                Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                        child:
                            Artwork(url: artworkUrl, size: 180, radius: 22))),
              if (subtitle != null)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(subtitle!,
                        style: TextStyle(color: Colors.grey.shade500))),
              Padding(
                padding: const EdgeInsets.all(20),
                child: FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Play all'),
                  onPressed: () => player.playTracks(tracks, 0),
                ),
              ),
              for (var i = 0; i < tracks.length; i++)
                TrackTile(
                    track: tracks[i], queueContext: tracks, indexInQueue: i),
              const SizedBox(height: 90),
            ]),
    );
  }
}

// ---------------------------------------------------------------- Home ----

class HomeScreen extends StatefulWidget {
  final VoidCallback onOpenMigration;
  final VoidCallback onOpenDownloads;
  const HomeScreen(
      {super.key,
      required this.onOpenMigration,
      required this.onOpenDownloads});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Track>> _chart;
  late Future<List<Album>> _releases;
  late Future<List<Artist>> _artists;
  late Future<List<Map<String, dynamic>>> _genres;
  late Future<List<Track>> _audius;
  String? _audiusGenre;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _chart = deezer.chartTracks();
    _releases = deezer.newReleases();
    _artists = deezer.chartArtists();
    _genres = deezer.genres();
    _audius = audius.trending(genre: _audiusGenre);
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Widget _hero(BuildContext context) {
    return FutureBuilder<List<Track>>(
      future: _chart,
      builder: (context, snap) {
        final tracks = snap.data ?? [];
        if (tracks.isEmpty) {
          if (snap.hasError) return const SizedBox.shrink();
          return const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Shimmer(width: double.infinity, height: 168, radius: 28),
          );
        }
        final t = tracks.first;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(children: [
              if (t.artworkUrl != null)
                Positioned.fill(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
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
                  child:
                      Container(color: Colors.black.withValues(alpha: 0.45))),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(children: [
                  Artwork(url: t.artworkUrl, size: 128, radius: 20),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('#1 TRENDING',
                              style: TextStyle(
                                  fontFamily: 'Roboto',
                                  color: kAccent,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.4,
                                  fontSize: 12)),
                          const SizedBox(height: 6),
                          Text(t.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontFamily: 'Roboto',
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w900,
                                  height: 1.1)),
                          Text(t.artist,
                              style: TextStyle(
                                  fontFamily: 'Roboto',
                                  color: Colors.white.withValues(alpha: 0.8))),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Play full song'),
                            onPressed: () =>
                                openPlayerQueue?.call(context, tracks, 0),
                          ),
                        ]),
                  ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = <String, Widget>{
      'continue': ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          if (store.history.isEmpty) return const SizedBox.shrink();
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'Continue listening'),
                HScroll(children: [
                  for (var i = 0; i < store.history.take(12).length; i++)
                    MediaCard(
                      artworkUrl: store.history[i].artworkUrl,
                      title: store.history[i].title,
                      subtitle: store.history[i].artist,
                      overlay: true,
                      onTap: () =>
                          openPlayerQueue?.call(context, store.history, i),
                    ),
                ]),
              ]);
        },
      ),
      'mixes': ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final mixes = store.dailyMixes();
          if (mixes.isEmpty) return const SizedBox.shrink();
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(
                    title: 'Your Daily Mixes',
                    subtitle: 'Made on your device from your taste'),
                HScroll(children: [
                  for (var i = 0; i < mixes.length; i++)
                    MediaCard(
                      artworkUrl: mixes[i].first.artworkUrl,
                      title: 'Daily Mix ${i + 1}',
                      subtitle:
                          mixes[i].take(3).map((t) => t.artist).join(', '),
                      icon: Icons.auto_awesome,
                      overlay: true,
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => TrackListScreen(
                                  title: 'Daily Mix ${i + 1}',
                                  subtitle:
                                      'Generated locally from your liked songs and history',
                                  tracks: mixes[i]))),
                    ),
                ]),
              ]);
        },
      ),
      'playlists': ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          if (store.playlists.isEmpty) return const SizedBox.shrink();
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'Your playlists'),
                HScroll(children: [
                  for (final p in store.playlists.take(10))
                    MediaCard(
                      artworkUrl: p.cover,
                      title: p.name,
                      subtitle: '${p.tracks.length} songs',
                      icon: Icons.queue_music,
                      overlay: true,
                      onTap: () => pushUserPlaylist(context, p),
                    ),
                ]),
              ]);
        },
      ),
      'trending':
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionHeader(
            title: 'Trending now',
            subtitle: 'Tap a song — full track plays in-app'),
        FutureBuilder<List<Track>>(
          future: _chart,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const SkeletonRow();
            }
            if (snap.hasError) {
              return ErrorRetry(
                  error: snap.error!, onRetry: () => setState(_load));
            }
            final tracks = snap.data ?? [];
            return Column(children: [
              HScroll(children: [
                for (var i = 0; i < tracks.take(15).length; i++)
                  MediaCard(
                    artworkUrl: tracks[i].artworkUrl,
                    title: tracks[i].title,
                    subtitle: tracks[i].artist,
                    overlay: true,
                    onTap: () => openPlayerQueue?.call(context, tracks, i),
                  ),
              ]),
              for (var i = 0; i < tracks.take(8).length; i++)
                TrackTile(
                    track: tracks[i], queueContext: tracks, indexInQueue: i),
            ]);
          },
        ),
      ]),
      'audius': Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionHeader(
            title: 'Free full songs • Audius',
            subtitle: 'Direct streams — background play, no YouTube needed'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Row(children: [
            for (final g in <String?>[
              null,
              'Afrobeats',
              'Hip-Hop/Rap',
              'R&B/Soul',
              'Electronic',
              'Pop',
              'Latin',
              'Reggae',
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(g ?? 'All'),
                  selected: _audiusGenre == g,
                  onSelected: (_) => setState(() {
                    _audiusGenre = g;
                    _audius = audius.trending(genre: g);
                  }),
                ),
              ),
          ]),
        ),
        FutureBuilder<List<Track>>(
          future: _audius,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const SkeletonRow();
            }
            if (snap.hasError) return const SizedBox.shrink();
            final tracks = snap.data ?? [];
            return HScroll(children: [
              for (var i = 0; i < tracks.take(15).length; i++)
                MediaCard(
                  artworkUrl: tracks[i].artworkUrl,
                  title: tracks[i].title,
                  subtitle:
                      '${tracks[i].verified ? '✓ ' : ''}${tracks[i].artist}',
                  overlay: true,
                  onTap: () => openPlayerQueue?.call(context, tracks, i),
                ),
            ]);
          },
        ),
      ]),
      'releases':
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionHeader(title: 'New releases'),
        FutureBuilder<List<Album>>(
          future: _releases,
          builder: (context, snap) {
            if (snap.hasError) {
              return ErrorRetry(
                  error: snap.error!, onRetry: () => setState(_load));
            }
            if (!snap.hasData) return const SkeletonRow();
            return HScroll(children: [
              for (final a in snap.data!)
                MediaCard(
                  artworkUrl: a.artworkUrl,
                  title: a.title,
                  subtitle: a.artist,
                  icon: Icons.album,
                  overlay: true,
                  onTap: () => pushAlbum(context, a),
                ),
            ]);
          },
        ),
      ]),
      'artists':
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionHeader(title: 'Popular artists'),
        FutureBuilder<List<Artist>>(
          future: _artists,
          builder: (context, snap) {
            if (snap.hasError) {
              return ErrorRetry(
                  error: snap.error!, onRetry: () => setState(_load));
            }
            if (!snap.hasData) return const SkeletonRow();
            return HScroll(children: [
              for (final a in snap.data!)
                MediaCard(
                  artworkUrl: a.pictureUrl,
                  title: a.name,
                  subtitle: 'Artist',
                  round: true,
                  icon: Icons.person,
                  onTap: () => pushArtist(context, a.id, a.name, a.pictureUrl),
                ),
            ]);
          },
        ),
      ]),
      'genres': Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionHeader(title: 'Browse by genre'),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _genres,
          builder: (context, snap) {
            if (!snap.hasData) return const SizedBox(height: 60);
            final genres =
                snap.data!.where((g) => (g['id'] as num) != 0).toList();
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(children: [
                for (final g in genres.take(10))
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: ActionChip(
                      label: Text('${g['name']}'),
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => GenreScreen(
                                  genreId: (g['id'] as num).toInt(),
                                  name: '${g['name']}'))),
                    ),
                  ),
              ]),
            );
          },
        ),
      ]),
    };
    return RefreshIndicator(
      onRefresh: () async => setState(_load),
      child: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_greeting,
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w900)),
            Text(
              store.googleName != null
                  ? '${store.googleName} • Free • No ads from SabiPlay'
                  : 'Free forever • No ads inserted by SabiPlay',
              style: TextStyle(color: Colors.grey.shade500),
            ),
          ]),
        ),
        _hero(context),
        for (final id in store.homeSections)
          if (!store.hiddenHomeSections.contains(id) && sections[id] != null)
            sections[id]!,
        const SizedBox(height: 24),
        const SlimCreditStrip(),
        const SizedBox(height: 110),
      ]),
    );
  }
}

class GenreScreen extends StatefulWidget {
  final int genreId;
  final String name;
  const GenreScreen({super.key, required this.genreId, required this.name});
  @override
  State<GenreScreen> createState() => _GenreScreenState();
}

class _GenreScreenState extends State<GenreScreen> {
  late Future<List<Track>> _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = deezer.chartTracks(genreId: widget.genreId);
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: FutureBuilder<List<Track>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const SkeletonRow();
          }
          if (snap.hasError) {
            return ErrorRetry(
                error: snap.error!, onRetry: () => setState(_load));
          }
          final tracks = snap.data ?? [];
          return RefreshIndicator(
            onRefresh: () async => setState(_load),
            child: ListView(children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: Text('Play ${widget.name} chart'),
                  onPressed: tracks.isEmpty
                      ? null
                      : () => openPlayerQueue?.call(context, tracks, 0),
                ),
              ),
              for (var i = 0; i < tracks.length; i++)
                TrackTile(
                    track: tracks[i], queueContext: tracks, indexInQueue: i),
              const SizedBox(height: 90),
            ]),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------- Explore ----
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  late List<Future<List<Track>>> _moodArt;
  late Future<List<RemotePlaylist>> _playlists;
  late Future<List<Album>> _albums;
  late Future<List<AudiusPlaylist>> _audiusPlaylists;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _moodArt = [for (final m in moods) deezer.searchTracks(m.$2)];
    _playlists = deezer.searchPlaylists('afrobeats');
    _albums = deezer.chartAlbums();
    _audiusPlaylists = audius.trendingPlaylists();
  }

  static const moods = [
    ('Afrobeats Heat', 'afrobeats'),
    ('Amapiano Wave', 'amapiano'),
    ('Chill Vibes', 'chill'),
    ('Workout Energy', 'workout'),
    ('Gospel & Praise', 'gospel'),
    ('Party Starter', 'party'),
    ('Focus Flow', 'focus'),
    ('Throwback Classics', 'throwback'),
  ];
  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async => setState(_load),
      child: ListView(children: [
        const SectionHeader(
            title: 'Explore', subtitle: 'Moods, genres and discovery'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 2.1,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: moods.length,
            itemBuilder: (context, i) {
              final icons = [
                Icons.local_fire_department,
                Icons.waves,
                Icons.spa,
                Icons.fitness_center,
                Icons.church,
                Icons.celebration,
                Icons.center_focus_strong,
                Icons.history,
              ];
              return FutureBuilder<List<Track>>(
                future: _moodArt[i],
                builder: (context, snap) {
                  final art = (snap.data != null && snap.data!.isNotEmpty)
                      ? snap.data!.first.artworkUrl
                      : null;
                  return InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => MoodScreen(
                                title: moods[i].$1, query: moods[i].$2))),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Stack(children: [
                        Positioned.fill(
                          child: art == null
                              ? Container(color: const Color(0xFF241B16))
                              : art.startsWith('http')
                                  ? Image.network(art,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF241B16)))
                                  : Image.file(File(art),
                                      fit: BoxFit.cover,
                                      cacheWidth: 720,
                                      errorBuilder: (_, __, ___) => Container(
                                          color: const Color(0xFF241B16))),
                        ),
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.12),
                                  Colors.black.withValues(alpha: 0.82),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(icons[i % icons.length],
                                      color: Colors.white, size: 26),
                                  const Spacer(),
                                  Text(moods[i].$1,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontFamily: 'Roboto',
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 17)),
                                ]),
                          ),
                        ),
                      ]),
                    ),
                  );
                },
              );
            },
          ),
        ),
        const SectionHeader(title: 'Trending playlists'),
        FutureBuilder<List<RemotePlaylist>>(
          future: _playlists,
          builder: (context, snap) {
            if (snap.hasError) {
              return ErrorRetry(
                  error: snap.error!, onRetry: () => setState(_load));
            }
            if (!snap.hasData) return const SkeletonRow();
            return HScroll(children: [
              for (final p in snap.data!.take(12))
                MediaCard(
                  artworkUrl: p.artworkUrl,
                  title: p.title,
                  subtitle: '${p.trackCount} songs',
                  icon: Icons.queue_music,
                  overlay: true,
                  onTap: () => pushRemotePlaylist(context, p),
                ),
            ]);
          },
        ),
        const SectionHeader(
            title: 'Audius playlists',
            subtitle: 'Free full songs — direct streams, ad-free'),
        FutureBuilder<List<AudiusPlaylist>>(
          future: _audiusPlaylists,
          builder: (context, snap) {
            if (snap.hasError) return const SizedBox.shrink();
            if (!snap.hasData) return const SkeletonRow();
            return HScroll(children: [
              for (final p in snap.data!.take(12))
                MediaCard(
                  artworkUrl: p.artworkUrl,
                  title: p.title,
                  subtitle: p.creator.isEmpty
                      ? 'Audius • ad-free'
                      : '${p.creator} • Audius',
                  icon: Icons.queue_music,
                  overlay: true,
                  onTap: () async {
                    final tracks = await audius.playlistTracks(p.id);
                    if (!context.mounted || tracks.isEmpty) return;
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => TrackListScreen(
                                title: p.title,
                                subtitle:
                                    'Audius playlist • ad-free direct streams',
                                tracks: tracks,
                                artworkUrl: p.artworkUrl)));
                  },
                ),
            ]);
          },
        ),
        const SectionHeader(
            title: 'Audius genres', subtitle: 'Verified + trending, ad-free'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            for (final g in AudiusCatalog.genres)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: ActionChip(
                  label: Text(g),
                  onPressed: () async {
                    final tracks = await audius.trending(genre: g);
                    if (!context.mounted) return;
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => TrackListScreen(
                                title: '$g • Audius',
                                subtitle:
                                    'Trending $g on Audius — ad-free direct streams',
                                tracks: tracks)));
                  },
                ),
              ),
          ]),
        ),
        const SectionHeader(title: 'Top albums'),
        FutureBuilder<List<Album>>(
          future: _albums,
          builder: (context, snap) {
            if (snap.hasError) {
              return ErrorRetry(
                  error: snap.error!, onRetry: () => setState(_load));
            }
            if (!snap.hasData) return const SkeletonRow();
            return HScroll(children: [
              for (final a in snap.data!)
                MediaCard(
                  artworkUrl: a.artworkUrl,
                  title: a.title,
                  subtitle: a.artist,
                  icon: Icons.album,
                  onTap: () => pushAlbum(context, a),
                ),
            ]);
          },
        ),
        const SizedBox(height: 110),
      ]),
    );
  }
}

class MoodScreen extends StatefulWidget {
  final String title;
  final String query;
  const MoodScreen({super.key, required this.title, required this.query});
  @override
  State<MoodScreen> createState() => _MoodScreenState();
}

class _MoodScreenState extends State<MoodScreen> {
  late Future<List<RemotePlaylist>> _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = deezer.searchPlaylists(widget.query);
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: FutureBuilder<List<RemotePlaylist>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const SkeletonRow();
          }
          if (snap.hasError) {
            return ErrorRetry(
                error: snap.error!, onRetry: () => setState(_load));
          }
          final items = snap.data ?? [];
          return RefreshIndicator(
            onRefresh: () async => setState(_load),
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 190,
                  childAspectRatio: 0.72,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12),
              itemCount: items.length,
              itemBuilder: (context, i) => MediaCard(
                artworkUrl: items[i].artworkUrl,
                title: items[i].title,
                subtitle: '${items[i].trackCount} songs',
                icon: Icons.queue_music,
                onTap: () => pushRemotePlaylist(context, items[i]),
              ),
            ),
          );
        },
      ),
    );
  }
}

// -------------------------------------------------------------- Search ----
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  String _filter = 'All';
  String _query = '';
  Future<List<dynamic>>? _results;

  static const _trending = [
    'Afrobeats',
    'Amapiano',
    'Burna Boy',
    'Wizkid',
    'Davido',
    'Tems',
    'Gospel',
    'Highlife'
  ];

  void _search(String q) {
    _query = q.trim();
    if (_query.isEmpty) {
      setState(() => _results = null);
      return;
    }
    store.addSearch(_query);
    setState(() {
      _results = () async {
        switch (_filter) {
          case 'Songs':
            return await deezer.searchTracks(_query);
          case 'Artists':
            return await deezer.searchArtists(_query);
          case 'Albums':
            return await deezer.searchAlbums(_query);
          case 'Playlists':
            return await deezer.searchPlaylists(_query);
          case 'Local':
            final ql = _query.toLowerCase();
            return store.localTracks
                .where((t) =>
                    t.title.toLowerCase().contains(ql) ||
                    t.artist.toLowerCase().contains(ql))
                .toList();
          case 'Audius':
            return await audius.searchTracks(_query);
          case 'Archive':
            return await archiveCatalog.searchTracks(_query);
          case 'Jamendo':
            final jam = jamendoCatalog;
            return jam == null ? <Track>[] : await jam.searchTracks(_query);
          case 'YouTube':
            final yt = youtubeCatalog;
            if (yt == null) {
              throw Exception(
                  'Sign in with Google (Profile) to search YouTube — no API key needed. Guest search works fully without an account.');
            }
            return await yt.searchTracks(_query);
          default:
            final r = await Future.wait([
              deezer.searchTracks(_query),
              deezer.searchArtists(_query),
              deezer.searchAlbums(_query),
              deezer.searchPlaylists(_query),
            ]);
            return [...r[0], ...r[1], ...r[2], ...r[3]];
        }
      }();
    });
  }

  @override
  Widget build(BuildContext context) {
    final filters = [
      'All',
      'Songs',
      'Artists',
      'Albums',
      'Playlists',
      'Local',
      'Audius',
      'Archive',
      if (store.jamendoClientId.isNotEmpty) 'Jamendo',
      'YouTube'
    ];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: TextField(
          controller: _controller,
          decoration: InputDecoration(
            hintText: 'Search songs, artists, albums…',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _controller.clear();
                      _search('');
                    }),
            filled: true,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: BorderSide.none),
          ),
          onChanged: (v) {
            _debounce?.cancel();
            _debounce =
                Timer(const Duration(milliseconds: 450), () => _search(v));
          },
          textInputAction: TextInputAction.search,
          onSubmitted: _search,
        ),
      ),
      SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            for (final f in filters)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(f),
                  selected: _filter == f,
                  onSelected: (_) {
                    setState(() => _filter = f);
                    if (_query.isNotEmpty) _search(_query);
                  },
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: _results == null
            ? ListView(padding: const EdgeInsets.all(20), children: [
                if (store.searchHistory.isNotEmpty) ...[
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Recent searches',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16)),
                        TextButton(
                          onPressed: () async {
                            store.searchHistory = [];
                            await store.saveSettings();
                            setState(() {});
                          },
                          child: const Text('Clear'),
                        ),
                      ]),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final s in store.searchHistory)
                      ActionChip(
                          label: Text(s),
                          onPressed: () {
                            _controller.text = s;
                            _search(s);
                          }),
                  ]),
                  const SizedBox(height: 24),
                ],
                const Text('Trending searches',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in _trending)
                    ActionChip(
                      avatar: Icon(Icons.trending_up, size: 16, color: kAccent),
                      label: Text(s),
                      onPressed: () {
                        _controller.text = s;
                        _search(s);
                      },
                    ),
                ]),
              ])
            : FutureBuilder<List<dynamic>>(
                future: _results,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return ListView(children: [
                      for (var i = 0; i < 8; i++)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
                          child: Row(children: [
                            Shimmer(width: 52, height: 52, radius: 12),
                            SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Shimmer(width: 180, height: 14, radius: 7),
                                    SizedBox(height: 8),
                                    Shimmer(width: 110, height: 12, radius: 6),
                                  ]),
                            ),
                          ]),
                        ),
                    ]);
                  }
                  if (snap.hasError) {
                    return ErrorRetry(
                        error: snap.error!, onRetry: () => _search(_query));
                  }
                  final items = snap.data ?? [];
                  if (items.isEmpty) {
                    return EmptyState(
                        icon: Icons.search_off,
                        title: 'No results for "$_query"',
                        message: 'Try another spelling or a different filter.');
                  }
                  final tracks = items.whereType<Track>().toList();
                  return ListView(children: [
                    for (final item in items)
                      if (item is Track)
                        TrackTile(
                            track: item,
                            queueContext: tracks,
                            indexInQueue: tracks.indexOf(item))
                      else if (item is Artist)
                        ListTile(
                          leading: Artwork(
                              url: item.pictureUrl,
                              size: 52,
                              radius: 26,
                              icon: Icons.person),
                          title: Text(item.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: const Text('Artist'),
                          onTap: () => pushArtist(
                              context, item.id, item.name, item.pictureUrl),
                        )
                      else if (item is Album)
                        ListTile(
                          leading: Artwork(
                              url: item.artworkUrl,
                              size: 52,
                              icon: Icons.album),
                          title: Text(item.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('Album • ${item.artist}'),
                          onTap: () => pushAlbum(context, item),
                        )
                      else if (item is RemotePlaylist)
                        ListTile(
                          leading: Artwork(
                              url: item.artworkUrl,
                              size: 52,
                              icon: Icons.queue_music),
                          title: Text(item.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('Playlist • ${item.trackCount} songs'),
                          onTap: () => pushRemotePlaylist(context, item),
                        ),
                    const SizedBox(height: 90),
                  ]);
                },
              ),
      ),
    ]);
  }
}

// ------------------------------------------------------ Artist / Album ----
class ArtistScreen extends StatefulWidget {
  final int artistId;
  final String name;
  final String? picture;
  const ArtistScreen(
      {super.key, required this.artistId, required this.name, this.picture});
  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  late Future<List<Track>> _top;
  late Future<List<Album>> _albums;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _top = deezer.artistTop(widget.artistId);
    _albums = deezer.artistAlbums(widget.artistId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async => setState(_load),
        child: CustomScrollView(slivers: [
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(widget.name,
                  style: const TextStyle(fontWeight: FontWeight.w900)),
              background: Stack(fit: StackFit.expand, children: [
                if (widget.picture != null)
                  Image.network(widget.picture!,
                      fit: BoxFit.cover,
                      cacheWidth: 1080,
                      errorBuilder: (_, __, ___) => Container(color: kSurface))
                else
                  Container(color: kSurface),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                      stops: [0.45, 1.0],
                    ),
                  ),
                ),
              ]),
            ),
          ),
          // Albums FIRST (user request), then top songs.
          const SliverToBoxAdapter(child: SectionHeader(title: 'Albums')),
          SliverToBoxAdapter(
            child: FutureBuilder<List<Album>>(
              future: _albums,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorRetry(
                      error: snap.error!, onRetry: () => setState(_load));
                }
                if (!snap.hasData) return const SkeletonRow();
                final albums = snap.data!;
                if (albums.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Text('No albums found for this artist.'),
                  );
                }
                return HScroll(children: [
                  for (final a in albums)
                    MediaCard(
                      artworkUrl: a.artworkUrl,
                      title: a.title,
                      subtitle: a.releaseDate,
                      icon: Icons.album,
                      overlay: true,
                      onTap: () => pushAlbum(context, a),
                    ),
                ]);
              },
            ),
          ),
          const SliverToBoxAdapter(child: SectionHeader(title: 'Top songs')),
          FutureBuilder<List<Track>>(
            future: _top,
            builder: (context, snap) {
              if (snap.hasError) {
                return SliverToBoxAdapter(
                    child: ErrorRetry(
                        error: snap.error!, onRetry: () => setState(_load)));
              }
              if (!snap.hasData) {
                return const SliverToBoxAdapter(child: SkeletonRow());
              }
              final tracks = snap.data!;
              return SliverList.builder(
                itemCount: tracks.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: Row(children: [
                        FilledButton.icon(
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Play top songs'),
                          onPressed: tracks.isEmpty
                              ? null
                              : () {
                                  HapticFeedback.mediumImpact();
                                  openPlayerQueue?.call(context, tracks, 0);
                                },
                        ),
                        const SizedBox(width: 10),
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.radio),
                          label: const Text('Artist radio'),
                          onPressed: tracks.isEmpty
                              ? null
                              : () {
                                  player.shuffle = true;
                                  player.playTracks(tracks, 0);
                                  toast(context, 'Artist radio (shuffle on)');
                                },
                        ),
                      ]),
                    );
                  }
                  return TrackTile(
                      track: tracks[i - 1],
                      queueContext: tracks,
                      indexInQueue: i - 1);
                },
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 90)),
        ]),
      ),
    );
  }
}

class AlbumScreen extends StatefulWidget {
  final Album album;
  const AlbumScreen({super.key, required this.album});
  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  Album get album => widget.album;
  late Future<List<Track>> _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = deezer.albumTracks(album.id);
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Album')),
      body: FutureBuilder<List<Track>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const SkeletonRow();
          }
          if (snap.hasError) {
            return ErrorRetry(
                error: snap.error!, onRetry: () => setState(_load));
          }
          final tracks = snap.data ?? [];
          return ListView(children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                Artwork(
                    url: album.artworkUrl,
                    size: 200,
                    radius: 22,
                    icon: Icons.album),
                const SizedBox(height: 16),
                Text(album.title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w900)),
                Text(
                    '${album.artist}${album.releaseDate.isNotEmpty ? ' • ${album.releaseDate}' : ''} • ${tracks.length} songs',
                    style: TextStyle(color: Colors.grey.shade500)),
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Play album'),
                    onPressed: tracks.isEmpty
                        ? null
                        : () => openPlayerQueue?.call(context, tracks, 0),
                  ),
                  const SizedBox(width: 10),
                  ListenableBuilder(
                    listenable: store,
                    builder: (context, _) {
                      final saved =
                          store.savedAlbums.any((a) => a.id == album.id);
                      return FilledButton.tonalIcon(
                        icon: Icon(
                            saved ? Icons.bookmark : Icons.bookmark_border),
                        label: Text(saved ? 'Saved' : 'Save album'),
                        onPressed: () async {
                          if (saved) {
                            store.savedAlbums
                                .removeWhere((a) => a.id == album.id);
                          } else {
                            store.savedAlbums.insert(0, album);
                          }
                          await store.save();
                        },
                      );
                    },
                  ),
                ]),
              ]),
            ),
            for (var i = 0; i < tracks.length; i++)
              TrackTile(
                  track: tracks[i], queueContext: tracks, indexInQueue: i),
            const SizedBox(height: 90),
          ]);
        },
      ),
    );
  }
}

class RemotePlaylistScreen extends StatefulWidget {
  final RemotePlaylist playlist;
  const RemotePlaylistScreen({super.key, required this.playlist});
  @override
  State<RemotePlaylistScreen> createState() => _RemotePlaylistScreenState();
}

class _RemotePlaylistScreenState extends State<RemotePlaylistScreen> {
  RemotePlaylist get playlist => widget.playlist;
  late Future<List<Track>> _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = deezer.playlistTracks(playlist.id);
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Playlist')),
      body: FutureBuilder<List<Track>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const SkeletonRow();
          }
          if (snap.hasError) {
            return ErrorRetry(
                error: snap.error!, onRetry: () => setState(_load));
          }
          final tracks = snap.data ?? [];
          return ListView(children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                Artwork(
                    url: playlist.artworkUrl,
                    size: 190,
                    radius: 22,
                    icon: Icons.queue_music),
                const SizedBox(height: 16),
                Text(playlist.title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w900)),
                Text('${tracks.length} songs • Deezer playlist',
                    style: TextStyle(color: Colors.grey.shade500)),
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Play'),
                    onPressed: tracks.isEmpty
                        ? null
                        : () => openPlayerQueue?.call(context, tracks, 0),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.library_add),
                    label: const Text('Save to library'),
                    onPressed: () async {
                      await store.createPlaylist(playlist.title,
                          tracks: List.of(tracks),
                          artworkUrl: playlist.artworkUrl);
                      if (context.mounted)
                        toast(context, 'Saved to your library');
                    },
                  ),
                ]),
              ]),
            ),
            for (var i = 0; i < tracks.length; i++)
              TrackTile(
                  track: tracks[i], queueContext: tracks, indexInQueue: i),
            const SizedBox(height: 90),
          ]);
        },
      ),
    );
  }
}

// ------------------------------------------------- User playlist page ----
class UserPlaylistScreen extends StatefulWidget {
  final Playlist playlist;
  const UserPlaylistScreen({super.key, required this.playlist});
  @override
  State<UserPlaylistScreen> createState() => _UserPlaylistScreenState();
}

class _UserPlaylistScreenState extends State<UserPlaylistScreen> {
  Playlist get p => widget.playlist;

  Future<void> _export(bool json) async {
    final dir = await Directory.systemTemp.createTemp();
    final safe = p.name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '');
    final file = File('${dir.path}/$safe.${json ? 'json' : 'csv'}');
    await file.writeAsString(json ? p.exportJson() : p.exportCsv());
    await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)], text: 'SabiPlay playlist: ${p.name}'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Playlist'), actions: [
        PopupMenuButton<String>(
          onSelected: (v) async {
            switch (v) {
              case 'rename':
                final name = await promptText(
                    context, 'Rename playlist', 'Name',
                    initial: p.name);
                if (name != null && name.trim().isNotEmpty) {
                  p.name = name.trim();
                  await store.save();
                  setState(() {});
                }
                break;
              case 'describe':
                final d = await promptText(
                    context, 'Description', 'About this playlist',
                    initial: p.description);
                if (d != null) {
                  p.description = d.trim();
                  await store.save();
                  setState(() {});
                }
                break;
              case 'artwork':
                final picked = await FilePicker.pickFile(type: FileType.image);
                final path = picked?.path;
                if (path != null) {
                  final dir = await store.offlineDir();
                  final dest =
                      '${dir.path}/cover_${p.id}${path.substring(path.lastIndexOf('.'))}';
                  await File(path).copy(dest);
                  p.artworkUrl = dest;
                  await store.save();
                  setState(() {});
                }
                break;
              case 'duplicate':
                store.playlists
                    .insert(0, PlaylistOps.duplicate(p, store.newId()));
                await store.save();
                if (context.mounted) toast(context, 'Playlist duplicated');
                break;
              case 'merge':
                if (!context.mounted) break;
                final others =
                    store.playlists.where((e) => e.id != p.id).toList();
                if (others.isEmpty) {
                  toast(context, 'No other playlist to merge');
                  break;
                }
                final target = await showDialog<Playlist>(
                  context: context,
                  builder: (ctx) => SimpleDialog(
                    title: const Text('Merge which playlist into this one?'),
                    children: [
                      for (final o in others)
                        SimpleDialogOption(
                            onPressed: () => Navigator.pop(ctx, o),
                            child: Text(o.name)),
                    ],
                  ),
                );
                if (target != null) {
                  final added = PlaylistOps.mergeInto(p, target);
                  await store.save();
                  setState(() {});
                  if (context.mounted)
                    toast(context, 'Merged: $added new songs added');
                }
                break;
              case 'sortTitle':
              case 'sortArtist':
              case 'sortDuration':
                PlaylistOps.sortBy(
                    p,
                    v == 'sortTitle'
                        ? 'title'
                        : v == 'sortArtist'
                            ? 'artist'
                            : 'duration');
                await store.save();
                setState(() {});
                break;
              case 'dedupe':
                final removed = PlaylistOps.dedupe(p);
                await store.save();
                setState(() {});
                if (context.mounted)
                  toast(context, 'Removed $removed duplicates');
                break;
              case 'public':
                p.isPublic = !p.isPublic;
                await store.save();
                setState(() {});
                break;
              case 'exportJson':
                await _export(true);
                break;
              case 'exportCsv':
                await _export(false);
                break;
              case 'share':
                await SharePlus.instance.share(ShareParams(
                    text:
                        '🎵 ${p.name} (${p.tracks.length} songs) on SabiPlay Music\n${p.tracks.take(10).map((t) => '• ${t.title} — ${t.artist}').join('\n')}'));
                break;
              case 'delete':
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Delete "${p.name}"?'),
                    content: const Text('This cannot be undone.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Delete')),
                    ],
                  ),
                );
                if (ok == true) {
                  await store.deletePlaylist(p);
                  if (context.mounted) Navigator.pop(context);
                }
                break;
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'rename', child: Text('Rename')),
            const PopupMenuItem(
                value: 'describe', child: Text('Edit description')),
            const PopupMenuItem(
                value: 'artwork', child: Text('Change artwork')),
            const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
            const PopupMenuItem(
                value: 'merge', child: Text('Merge another playlist in')),
            const PopupMenuItem(
                value: 'sortTitle', child: Text('Sort by title')),
            const PopupMenuItem(
                value: 'sortArtist', child: Text('Sort by artist')),
            const PopupMenuItem(
                value: 'sortDuration', child: Text('Sort by duration')),
            const PopupMenuItem(
                value: 'dedupe', child: Text('Remove duplicates')),
            PopupMenuItem(
                value: 'public',
                child: Text(
                    p.isPublic ? 'Make private' : 'Make public (shareable)')),
            const PopupMenuItem(
                value: 'exportJson', child: Text('Export JSON')),
            const PopupMenuItem(value: 'exportCsv', child: Text('Export CSV')),
            const PopupMenuItem(value: 'share', child: Text('Share playlist')),
            const PopupMenuItem(
                value: 'delete', child: Text('Delete playlist')),
          ],
        ),
      ]),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            Artwork(
                url: p.cover, size: 190, radius: 22, icon: Icons.queue_music),
            const SizedBox(height: 16),
            Text(p.name,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w900)),
            if (p.description.isNotEmpty)
              Text(p.description,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade500)),
            Text(
                '${p.tracks.length} songs • ${p.isPublic ? 'Public' : 'Private'}',
                style: TextStyle(color: Colors.grey.shade500)),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              FilledButton.icon(
                icon: const Icon(Icons.play_arrow),
                label: const Text('Play'),
                onPressed: p.tracks.isEmpty
                    ? null
                    : () => player.playTracks(p.tracks, 0),
              ),
              const SizedBox(width: 10),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.shuffle),
                label: const Text('Shuffle'),
                onPressed: p.tracks.isEmpty
                    ? null
                    : () {
                        player.shuffle = true;
                        player.playTracks(p.tracks, 0);
                      },
              ),
            ]),
          ]),
        ),
        if (p.tracks.isEmpty)
          const EmptyState(
              icon: Icons.queue_music,
              title: 'No songs yet',
              message:
                  'Use "Add to playlist" on any song to fill this playlist.')
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: p.tracks.length,
            onReorder: (oldI, newI) async {
              if (newI > oldI) newI--;
              final item = p.tracks.removeAt(oldI);
              p.tracks.insert(newI, item);
              p.updatedAt = DateTime.now();
              await store.save();
              setState(() {});
            },
            itemBuilder: (context, i) => TrackTile(
              key: ValueKey('pl-${p.tracks[i].id}-$i'),
              track: p.tracks[i],
              queueContext: p.tracks,
              indexInQueue: i,
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () async {
                    p.tracks.removeAt(i);
                    await store.save();
                    setState(() {});
                  },
                ),
                const Icon(Icons.drag_handle, color: Colors.grey),
              ]),
            ),
          ),
        const SizedBox(height: 90),
      ]),
    );
  }
}

// ------------------------------------------------------------- Library ----
class LibraryScreen extends StatelessWidget {
  final VoidCallback onOpenMigration;
  final VoidCallback onOpenDownloads;
  const LibraryScreen(
      {super.key,
      required this.onOpenMigration,
      required this.onOpenDownloads});

  Future<void> _createPlaylist(BuildContext context) async {
    final name = await promptText(context, 'New playlist', 'Playlist name');
    if (name != null && name.trim().isNotEmpty) {
      final p = await store.createPlaylist(name.trim());
      if (context.mounted) pushUserPlaylist(context, p);
    }
  }

  Future<void> _importPlaylistFile(BuildContext context) async {
    final picked = await FilePicker.pickFile(
        type: FileType.custom, allowedExtensions: ['json', 'csv', 'txt']);
    final path = picked?.path;
    if (path == null) return;
    try {
      final text = await File(path).readAsString();
      final j = jsonDecode(text);
      if (j is Map && j['tracks'] is List) {
        final p = Playlist.fromJson(j.cast<String, dynamic>());
        p.id = store.newId();
        store.playlists.insert(0, p);
        await store.save();
        if (context.mounted) toast(context, 'Imported "${p.name}"');
        return;
      }
      throw Exception('not a playlist json');
    } catch (_) {
      if (context.mounted) {
        toast(context, 'Use Import / Migration for CSV & Takeout files');
        onOpenMigration();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListView(children: [
        const SectionHeader(title: 'Your Library'),
        ListTile(
          leading: store.googlePhotoUrl != null
              ? CircleAvatar(
                  radius: 26,
                  backgroundImage: NetworkImage(store.googlePhotoUrl!))
              : CircleAvatar(
                  radius: 26,
                  backgroundColor: kAccent,
                  child: Text(
                    (store.googleName ?? 'S').characters.first.toUpperCase(),
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 20),
                  ),
                ),
          title: Text(store.googleName ?? 'Not signed in',
              style: const TextStyle(
                  fontFamily: 'Roboto', fontWeight: FontWeight.w800)),
          subtitle: Text(store.googleEmail ??
              'Sign in with Google in Settings to see your profile'),
        ),
        const Divider(height: 24),
        SizedBox(
          height: 86,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _LibraryDoor(
                  icon: Icons.queue_music,
                  label: 'Playlists',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const LibraryPlaylistsScreen()))),
              _LibraryDoor(
                  icon: Icons.album,
                  label: 'Albums',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const LibraryAlbumsScreen()))),
              _LibraryDoor(
                  icon: Icons.person,
                  label: 'Artists',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const LibraryArtistsScreen()))),
              _LibraryDoor(
                  icon: Icons.music_note,
                  label: 'Songs',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => TrackListScreen(
                              title: 'Songs', tracks: _librarySongs())))),
              _LibraryDoor(
                  icon: Icons.download_done,
                  label: 'Downloads',
                  onTap: onOpenDownloads),
              _LibraryDoor(
                  icon: Icons.history,
                  label: 'History',
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => TrackListScreen(
                              title: 'History', tracks: store.history)))),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ListTile(
          leading: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14), color: kAccent),
            child: const Icon(Icons.favorite, color: Colors.white),
          ),
          title: const Text('Liked Songs',
              style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${store.liked.length} songs'),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => TrackListScreen(
                      title: 'Liked Songs', tracks: store.liked))),
        ),
        ListTile(
          leading: const Artwork(size: 52, icon: Icons.download_done),
          title: const Text('Downloads / Offline',
              style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
              '${store.localTracks.length} local songs • plays without internet'),
          onTap: onOpenDownloads,
        ),
        ListTile(
          leading: const Artwork(size: 52, icon: Icons.history),
          title: const Text('Listening history',
              style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${store.history.length} recent songs'),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => TrackListScreen(
                      title: 'Listening history', tracks: store.history))),
        ),
        ListTile(
          leading: const Artwork(size: 52, icon: Icons.swap_horiz),
          title: const Text('Import / migrate library',
              style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text(
              'YouTube playlist, Deezer playlist, Takeout, CSV/JSON'),
          onTap: onOpenMigration,
        ),
        if (store.savedAlbums.isNotEmpty) ...[
          const SectionHeader(title: 'Saved albums'),
          HScroll(children: [
            for (final a in store.savedAlbums)
              MediaCard(
                artworkUrl: a.artworkUrl,
                title: a.title,
                subtitle: a.artist,
                icon: Icons.album,
                onTap: () => pushAlbum(context, a),
              ),
          ]),
        ],
        SectionHeader(
          title: 'Playlists',
          onSeeAll: null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('New playlist'),
              onPressed: () => _createPlaylist(context),
            ),
            const SizedBox(width: 10),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.file_upload),
              label: const Text('Import file'),
              onPressed: () => _importPlaylistFile(context),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        if (store.playlists.isEmpty)
          const EmptyState(
              icon: Icons.queue_music,
              title: 'No playlists yet',
              message:
                  'Create one, or import your library from YouTube Music / Deezer.')
        else
          for (final p in store.playlists)
            ListTile(
              leading: Artwork(url: p.cover, size: 52, icon: Icons.queue_music),
              title: Text(p.name,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                  '${p.tracks.length} songs${p.isPublic ? ' • Public' : ''}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => pushUserPlaylist(context, p),
            ),
        const SizedBox(height: 110),
      ]),
    );
  }
}

List<Track> _librarySongs() {
  final byId = <String, Track>{};
  for (final t in [
    ...store.localTracks,
    ...store.liked,
    ...store.history,
    for (final p in store.playlists) ...p.tracks
  ]) {
    byId[t.id] = t;
  }
  return byId.values.toList()
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
}

class _LibraryDoor extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _LibraryDoor(
      {required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: 82,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(20),
            ),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: kAccent),
              const SizedBox(height: 7),
              Text(label,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 12)),
            ]),
          ),
        ),
      );
}

class LibraryPlaylistsScreen extends StatelessWidget {
  const LibraryPlaylistsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Playlists')),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) => store.playlists.isEmpty
              ? const EmptyState(
                  icon: Icons.queue_music,
                  title: 'No playlists yet',
                  message: 'Create one from your Library.')
              : ListView(children: [
                  for (final p in store.playlists)
                    ListTile(
                      leading: Artwork(
                          url: p.cover, size: 52, icon: Icons.queue_music),
                      title: Text(p.name,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${p.tracks.length} songs'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => pushUserPlaylist(context, p),
                    ),
                ]),
        ),
      );
}

class LibraryAlbumsScreen extends StatelessWidget {
  const LibraryAlbumsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final albums = [...store.savedAlbums]
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: const Text('Albums')),
      body: albums.isEmpty
          ? const EmptyState(
              icon: Icons.album,
              title: 'No saved albums',
              message: 'Save an album and it will live here.')
          : ListView(children: [
              for (final a in albums)
                ListTile(
                  leading:
                      Artwork(url: a.artworkUrl, size: 52, icon: Icons.album),
                  title: Text(a.title,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(a.artist),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => pushAlbum(context, a),
                ),
            ]),
    );
  }
}

class LibraryArtistsScreen extends StatelessWidget {
  const LibraryArtistsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final t in _librarySongs()) {
      if (t.artist.isNotEmpty) counts[t.artist] = (counts[t.artist] ?? 0) + 1;
    }
    final artists = counts.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Artists')),
      body: artists.isEmpty
          ? const EmptyState(
              icon: Icons.person,
              title: 'No artists yet',
              message: 'Play or save songs and artists will appear here.')
          : ListView(children: [
              for (final name in artists)
                ListTile(
                  leading: CircleAvatar(
                      backgroundColor: kAccent,
                      child: Text(name.characters.first.toUpperCase(),
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900))),
                  title: Text(name,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${counts[name]} song(s) in your library'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => TrackListScreen(
                              title: name,
                              tracks: _librarySongs()
                                  .where((t) => t.artist == name)
                                  .toList()))),
                ),
            ]),
    );
  }
}

// ----------------------------------------------------------- Downloads ----
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  bool _busy = false;

  final _urlCtrl = TextEditingController();

  Future<void> _importFolder() async {
    final dir = await FilePicker.getDirectoryPath();
    if (dir == null) return;
    setState(() => _busy = true);
    final count = await store.importFolder(dir);
    setState(() => _busy = false);
    if (mounted) toast(context, 'Imported $count song(s) from folder');
  }

  Future<void> _import() async {
    final picked = await FilePicker.pickFiles(type: FileType.audio);
    if (picked.isEmpty) return;
    setState(() => _busy = true);
    var count = 0;
    for (final f in picked) {
      if (f.path != null) {
        await store.importLocalFile(f.path!);
        count++;
      }
    }
    setState(() => _busy = false);
    if (mounted) toast(context, 'Imported $count song(s) for offline playback');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Downloads / Offline')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Your offline library',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(
                'Downloaded = truly offline, no internet needed. Catalog songs play in full in-app but need internet. YouTube/Deezer streams cannot be downloaded — SabiPlay follows their rules. Import files you own, or download from a direct link to your own/authorized audio.',
                style: TextStyle(color: Colors.grey.shade500),
              ),
              const SizedBox(height: 16),
              FutureBuilder<int>(
                future: store.offlineBytes(),
                builder: (context, snap) => Row(children: [
                  Icon(Icons.storage, color: kAccent2),
                  const SizedBox(width: 8),
                  Text(
                      'Storage used: ${fmtBytes(snap.data ?? 0)} • ${store.localTracks.length} songs'),
                ]),
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                  icon: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.add),
                  label: const Text('Import audio files'),
                  onPressed: _busy ? null : _import,
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Import folder'),
                  onPressed: _busy ? null : _importFolder,
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Play all offline'),
                  onPressed: store.localTracks.isEmpty
                      ? null
                      : () =>
                          openPlayerQueue?.call(context, store.localTracks, 0),
                ),
              ]),
              const SizedBox(height: 20),
              Text('Download from a link',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                'Paste a direct link to an audio file you own or are authorized to download (MP3/M4A/FLAC…).',
                style: TextStyle(color: Colors.grey.shade500),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _urlCtrl,
                    decoration: const InputDecoration(
                      hintText: 'https://example.com/my-song.mp3',
                      prefixIcon: Icon(Icons.link),
                    ),
                    keyboardType: TextInputType.url,
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  icon: const Icon(Icons.download),
                  label: const Text('Download'),
                  onPressed: () {
                    final url = _urlCtrl.text.trim();
                    if (!url.startsWith('http')) {
                      toast(context, 'Paste a direct http(s) audio link');
                      return;
                    }
                    downloadManager.add(url);
                    _urlCtrl.clear();
                    toast(context, 'Download started');
                  },
                ),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Wi-Fi only downloads'),
                value: store.wifiOnlyDownloads,
                onChanged: (v) async {
                  store.wifiOnlyDownloads = v;
                  await store.saveSettings();
                  store.refresh();
                },
              ),
            ]),
          ),
          ListenableBuilder(
            listenable: downloadManager,
            builder: (context, _) => Column(children: [
              for (final task in downloadManager.tasks)
                ListTile(
                  leading: Icon(switch (task.state) {
                    DownloadState.done => Icons.download_done,
                    DownloadState.failed => Icons.error_outline,
                    DownloadState.paused => Icons.pause_circle_outline,
                    DownloadState.cancelled => Icons.cancel_outlined,
                    _ => Icons.downloading,
                  }),
                  title: Text(task.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(task.error ??
                            '${task.state.name} • ${fmtBytes(task.received)}${task.total > 0 ? ' / ${fmtBytes(task.total)}' : ''}'),
                        if (task.state == DownloadState.downloading ||
                            task.state == DownloadState.paused)
                          LinearProgressIndicator(value: task.progress),
                      ]),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (task.state == DownloadState.downloading)
                      IconButton(
                          icon: const Icon(Icons.pause),
                          onPressed: () => downloadManager.pause(task)),
                    if (task.state == DownloadState.paused)
                      IconButton(
                          icon: const Icon(Icons.play_arrow),
                          onPressed: () => downloadManager.resume(task)),
                    if (task.state == DownloadState.failed ||
                        task.state == DownloadState.cancelled)
                      IconButton(
                          icon: const Icon(Icons.refresh),
                          onPressed: () => downloadManager.retry(task)),
                    if (task.state == DownloadState.downloading ||
                        task.state == DownloadState.paused)
                      IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => downloadManager.cancel(task)),
                  ]),
                ),
            ]),
          ),
          if (store.localTracks.isEmpty)
            const EmptyState(
                icon: Icons.download_done,
                title: 'No offline songs yet',
                message:
                    'Import music files from your phone or computer to listen without internet.')
          else
            for (var i = 0; i < store.localTracks.length; i++)
              TrackTile(
                track: store.localTracks[i],
                queueContext: store.localTracks,
                indexInQueue: i,
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await store.deleteLocal(store.localTracks[i]);
                    if (context.mounted)
                      toast(context, 'Removed from offline library');
                  },
                ),
              ),
          const SizedBox(height: 90),
        ]),
      ),
    );
  }
}
