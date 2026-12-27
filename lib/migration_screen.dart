import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'matcher.dart';
import 'models.dart';
import 'services.dart';
import 'settings_screen.dart' show googleSignIn;
import 'widgets.dart';

/// Library migration wizard: bring playlists in from YouTube (Data API with
/// the user's own key), Deezer, Google Takeout, or CSV/JSON exports.
/// Imported songs are matched against the Deezer catalog; the user reviews
/// matched / unmatched / duplicates before anything is saved.
class MigrationScreen extends StatefulWidget {
  const MigrationScreen({super.key});
  @override
  State<MigrationScreen> createState() => _MigrationScreenState();
}

class _MigrationScreenState extends State<MigrationScreen> {
  int _step = 0; // 0 source, 1 matching, 2 review, 3 done
  String _status = '';
  double _progress = 0;
  List<MatchResult> _results = [];
  final Set<int> _selected = {};
  String _playlistName = 'Imported Playlist';
  final _urlController = TextEditingController();

  Future<void> _runMatching(List<ImportedItem> items, String name) async {
    if (items.isEmpty) {
      toast(context, 'No songs found in that source.');
      return;
    }
    // Dedupe imported items first.
    final seen = <String>{};
    final unique = <ImportedItem>[];
    var dupes = 0;
    for (final it in items) {
      final key =
          '${normalizeForMatch(it.title)}|${normalizeForMatch(it.artist)}';
      if (seen.add(key)) {
        unique.add(it);
      } else {
        dupes++;
      }
    }
    setState(() {
      _step = 1;
      _playlistName = name;
      _progress = 0;
      _status = 'Matching ${unique.length} songs against the catalog…';
    });
    final results = <MatchResult>[];
    for (var i = 0; i < unique.length; i++) {
      final item = unique[i];
      try {
        final candidates =
            await deezer.searchTracks('${item.artist} ${item.title}'.trim());
        results.add(bestMatch(item, candidates));
      } catch (_) {
        results.add(MatchResult(item, null, 0));
      }
      if (mounted) {
        setState(() {
          _progress = (i + 1) / unique.length;
          _status =
              'Matched ${results.where((r) => r.matched).length} of ${i + 1} checked ($dupes duplicates skipped)…';
        });
      }
    }
    _results = results;
    _selected
      ..clear()
      ..addAll([
        for (var i = 0; i < results.length; i++)
          if (results[i].matched) i
      ]);
    setState(() => _step = 2);
  }

  Future<void> _importFile() async {
    final picked = await FilePicker.pickFile(
        type: FileType.custom, allowedExtensions: ['json', 'csv', 'txt']);
    final path = picked?.path;
    if (path == null) return;
    final text = await File(path).readAsString();
    final items = parseImportText(text);
    final base = path
        .split(Platform.pathSeparator)
        .last
        .replaceAll(RegExp(r'\.[^.]+$'), '');
    await _runMatching(items, 'Imported: $base');
  }

  Future<void> _importUrl() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;
    // Deezer playlist URL / ID
    final deezerMatch =
        RegExp(r'deezer\.com/(?:\w+/)?playlist/(\d+)').firstMatch(url);
    final bareId = RegExp(r'^\d+$').firstMatch(url);
    if (deezerMatch != null || bareId != null) {
      final id = int.parse(deezerMatch?.group(1) ?? url);
      setState(() {
        _step = 1;
        _status = 'Fetching Deezer playlist…';
      });
      try {
        final meta = await deezer.playlist(id);
        final tracks = await deezer.playlistTracks(id);
        await store.createPlaylist(meta.title,
            tracks: tracks,
            artworkUrl: meta.artworkUrl,
            description: 'Imported from Deezer');
        setState(() {
          _step = 3;
          _status = 'Imported "${meta.title}" with ${tracks.length} songs.';
        });
      } catch (e) {
        setState(() => _step = 0);
        if (mounted) toast(context, 'Deezer import failed: $e');
      }
      return;
    }
    // YouTube playlist URL / ID (Google login token, or optional API key)
    final ytMatch = RegExp(r'[?&]list=([\w-]+)').firstMatch(url);
    final ytId = ytMatch?.group(1) ??
        (RegExp(r'^(PL|UU|OL|RD)[\w-]+$').hasMatch(url) ? url : null);
    if (ytId != null) {
      final yt = youtubeCatalog;
      if (yt == null) {
        toast(context,
            'Sign in with Google first (Profile) — no API key needed.');
        return;
      }
      setState(() {
        _step = 1;
        _status = 'Fetching YouTube playlist…';
      });
      try {
        final items = await yt.playlistItems(ytId);
        await _runMatching(items, 'Imported from YouTube');
      } catch (e) {
        setState(() => _step = 0);
        if (mounted) toast(context, 'YouTube import failed: $e');
      }
      return;
    }
    toast(context,
        'Paste a YouTube playlist link, a Deezer playlist link, or a playlist ID.');
  }

  Future<void> _importLiked() async {
    final yt = youtubeCatalog;
    if (yt == null) return;
    setState(() {
      _step = 1;
      _status = 'Fetching your Liked Music…';
    });
    try {
      final items = await yt.likedMusic();
      await _runMatching(items, 'Liked Music (YouTube)');
    } catch (e) {
      setState(() => _step = 0);
      if (mounted) toast(context, 'Liked Music import failed: $e');
    }
  }

  Future<void> _importMyPlaylists() async {
    final yt = youtubeCatalog;
    if (yt == null) return;
    try {
      final playlists = await yt.myPlaylists();
      if (!mounted) return;
      if (playlists.isEmpty) {
        toast(context, 'No playlists found on your YouTube account.');
        return;
      }
      final chosen = await showModalBottomSheet<RemotePlaylist>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: ListView(shrinkWrap: true, children: [
            const ListTile(
                title: Text('Your YouTube playlists',
                    style: TextStyle(fontWeight: FontWeight.w800))),
            for (final p in playlists)
              ListTile(
                leading: Artwork(
                    url: p.artworkUrl, size: 48, icon: Icons.queue_music),
                title: Text(p.title),
                subtitle: Text('${p.trackCount} songs'),
                onTap: () => Navigator.pop(ctx, p),
              ),
          ]),
        ),
      );
      if (chosen?.youtubePlaylistId == null) return;
      setState(() {
        _step = 1;
        _status = 'Fetching "${chosen!.title}"…';
      });
      final items = await yt.playlistItems(chosen!.youtubePlaylistId!);
      await _runMatching(items, chosen.title);
    } catch (e) {
      setState(() => _step = 0);
      if (mounted) toast(context, 'Playlist import failed: $e');
    }
  }

  Future<void> _save() async {
    final tracks = <Track>[];
    final ids = <String>{};
    for (final i in _selected) {
      final t = _results[i].track;
      if (t != null && ids.add(t.id)) tracks.add(t);
    }
    final name = await promptText(
        context, 'Save imported playlist', 'Playlist name',
        initial: _playlistName);
    if (name == null) return;
    await store.createPlaylist(
        name.trim().isEmpty ? _playlistName : name.trim(),
        tracks: tracks,
        description: 'Imported with SabiPlay migration');
    setState(() {
      _step = 3;
      _status =
          'Saved "${name.trim()}" with ${tracks.length} songs to your library.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Import / Migrate Library')),
      body: switch (_step) {
        0 => _sourceStep(context),
        1 => _matchingStep(context),
        2 => _reviewStep(context),
        _ => _doneStep(context),
      },
    );
  }

  Widget _sourceStep(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Bring your music with you',
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      Text(
        'Google does not offer an official API for your private YouTube Music library, so SabiPlay imports through legitimate routes and matches every song against the catalog. You review everything before it is saved.',
        style: TextStyle(color: Colors.grey.shade500),
      ),
      const SizedBox(height: 24),
      Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('My YouTube library',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            Text(
              store.googleEmail == null
                  ? 'Sign in with Google to import your playlists and Liked Music directly — no API key to paste.'
                  : 'Signed in as ${store.googleEmail}. Import your playlists and Liked Music.',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              if (store.googleEmail == null)
                FilledButton.icon(
                    icon: const Icon(Icons.login),
                    label: const Text('Sign in with Google'),
                    onPressed: () async {
                      await googleSignIn(context);
                      if (mounted) setState(() {});
                    })
              else ...[
                FilledButton.icon(
                    icon: const Icon(Icons.favorite),
                    label: const Text('Import Liked Music'),
                    onPressed: _importLiked),
                FilledButton.tonalIcon(
                    icon: const Icon(Icons.queue_music),
                    label: const Text('Import my playlists'),
                    onPressed: _importMyPlaylists),
              ],
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Playlist link or ID',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            Text(
              'YouTube playlist (sign in with Google, no API key) or Deezer playlist (guest, no account).',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _urlController,
              decoration: InputDecoration(
                hintText:
                    'https://youtube.com/playlist?list=… or deezer.com/playlist/…',
                filled: true,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
                icon: const Icon(Icons.cloud_download),
                label: const Text('Import playlist'),
                onPressed: _importUrl),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Google Takeout / CSV / JSON file',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            Text(
              'Export from takeout.google.com (YouTube Music / YouTube history & playlists), or any CSV with title,artist columns, or a JSON song list. SabiPlay reads the file on your device only.',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
                icon: const Icon(Icons.folder_open),
                label: const Text('Choose file'),
                onPressed: _importFile),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: const Padding(
          padding: EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('What gets matched?',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            SizedBox(height: 6),
            Text(
              'Each imported song is matched to the catalog for artwork, metadata and lyrics. Full songs play through the official YouTube player. Unmatched songs are listed for you — nothing is silently dropped.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 90),
    ]);
  }

  Widget _matchingStep(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 24),
          LinearProgressIndicator(
              value: _progress > 0 ? _progress : null, color: kAccent),
          const SizedBox(height: 16),
          Text(_status, textAlign: TextAlign.center),
        ]),
      ),
    );
  }

  Widget _reviewStep(BuildContext context) {
    final matched = _results.where((r) => r.matched).length;
    final unmatched = _results.length - matched;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Review your import',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            Chip(
                avatar: Icon(Icons.check_circle, size: 16, color: kAccent2),
                label: Text('$matched matched')),
            Chip(
                avatar: Icon(Icons.help_outline, size: 16, color: kAccent),
                label: Text('$unmatched unmatched')),
            Chip(label: Text('${_selected.length} selected')),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            FilledButton.icon(
                icon: const Icon(Icons.save),
                label: const Text('Save as playlist'),
                onPressed: _selected.isEmpty ? null : _save),
            const SizedBox(width: 10),
            TextButton(
                onPressed: () => setState(() => _step = 0),
                child: const Text('Start over')),
          ]),
        ]),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: _results.length,
          itemBuilder: (context, i) {
            final r = _results[i];
            if (!r.matched) {
              return ListTile(
                leading: Icon(Icons.help_outline, color: kAccent),
                title: Text(r.item.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${r.item.artist} • No confident match found',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              );
            }
            return CheckboxListTile(
              value: _selected.contains(i),
              onChanged: (v) => setState(() {
                if (v == true) {
                  _selected.add(i);
                } else {
                  _selected.remove(i);
                }
              }),
              secondary: Artwork(url: r.track!.artworkUrl, size: 48),
              title: Text(r.track!.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                  '${r.track!.artist} • ${(r.score * 100).round()}% match',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            );
          },
        ),
      ),
    ]);
  }

  Widget _doneStep(BuildContext context) {
    return EmptyState(
      icon: Icons.check_circle,
      title: 'Import complete',
      message: _status,
      actionLabel: 'Back to library',
      onAction: () => Navigator.pop(context),
    );
  }
}
