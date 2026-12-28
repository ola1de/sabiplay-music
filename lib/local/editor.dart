import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'models.dart';
import 'store.dart';
import 'tags.dart';
import 'ui.dart';

class TagEditorScreen extends StatefulWidget {
  final Track track;
  final AppStore store;
  final List<Track>? batch; // batch edit album/artist etc.
  final String? prefillTitle;
  final String? prefillArtist;
  const TagEditorScreen(this.track, this.store,
      {super.key, this.batch, this.prefillTitle, this.prefillArtist});
  @override
  State<TagEditorScreen> createState() => _TagEditorScreenState();
}

class _TagEditorScreenState extends State<TagEditorScreen> {
  late final _title = TextEditingController(
      text: widget.prefillTitle ?? widget.track.title);
  late final _artist = TextEditingController(
      text: widget.prefillArtist ?? widget.track.artist);
  late final _album = TextEditingController(text: widget.track.album);
  late final _albumArtist =
      TextEditingController(text: widget.track.albumArtist);
  late final _genre = TextEditingController(text: widget.track.genre);
  late final _composer = TextEditingController(text: widget.track.composer);
  late final _year = TextEditingController(
      text: widget.track.year > 0 ? '${widget.track.year}' : '');
  late final _trackNo = TextEditingController(
      text: widget.track.trackNo > 0 ? '${widget.track.trackNo}' : '');
  late final _discNo = TextEditingController(
      text: widget.track.discNo > 0 ? '${widget.track.discNo}' : '');
  final _lyrics = TextEditingController();
  Uint8List? _artwork;
  String _artworkMime = 'image/jpeg';
  bool _loading = true, _saving = false, _artworkChanged = false;
  String _format = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bytes =
        await widget.store.readTrackBytes(widget.track, headOnly: true);
    if (bytes != null) {
      final tags = readTags(bytes, widget.track.path ?? widget.track.id);
      _format = detectFormat(bytes, widget.track.path ?? widget.track.id);
      if (tags.lyrics.isNotEmpty) _lyrics.text = tags.lyrics;
      _artwork = tags.artwork ?? await widget.store.artwork(widget.track);
      _artworkMime = tags.artworkMime;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pickArtwork() async {
    final res = await FilePicker.pickFiles(type: FileType.image);
    final file = res.isEmpty ? null : res.single;
    if (file != null) {
      final bytes = await file.xFile.readAsBytes();
      if (!mounted) return;
      setState(() {
        _artwork = bytes;
        _artworkMime =
            (file.extension ?? 'jpg').toLowerCase() == 'png'
                ? 'image/png'
                : 'image/jpeg';
        _artworkChanged = true;
      });
    }
  }

  Future<void> _fetchSuggestions() async {
    toast(context, 'Looking up metadata…');
    try {
      final q = Uri.encodeQueryComponent('${_artist.text} ${_title.text}');
      final r = await http
          .get(Uri.parse('https://api.deezer.com/search?q=$q&limit=5'))
          .timeout(const Duration(seconds: 12));
      final data = (jsonDecode(r.body)['data'] as List?) ?? [];
      if (!mounted) return;
      if (data.isEmpty) {
        toast(context, 'No matches found online');
        return;
      }
      final pick = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const ListTile(
                title: Text('Choose the correct match',
                    style: TextStyle(fontWeight: FontWeight.w800))),
            for (final d in data.cast<Map<String, dynamic>>())
              ListTile(
                leading: Image.network(
                    (d['album'] as Map)['cover_medium'] as String,
                    width: 48, height: 48, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.music_note)),
                title: Text(d['title'] as String),
                subtitle: Text(
                    '${(d['artist'] as Map)['name']} • ${(d['album'] as Map)['title']}'),
                onTap: () => Navigator.pop(ctx, d),
              ),
            const SizedBox(height: 8),
          ]),
        ),
      );
      if (pick == null) return;
      setState(() {
        _title.text = pick['title'] as String;
        _artist.text = (pick['artist'] as Map)['name'] as String;
        _album.text = (pick['album'] as Map)['title'] as String;
      });
      final cover = (pick['album'] as Map)['cover_xl'] as String?;
      if (cover != null) {
        final img = await http.get(Uri.parse(cover));
        if (img.statusCode == 200 && mounted) {
          setState(() {
            _artwork = img.bodyBytes;
            _artworkMime = 'image/jpeg';
            _artworkChanged = true;
          });
        }
      }
      // genre/year from album endpoint
      final albumId = (pick['album'] as Map)['id'];
      final ar = await http
          .get(Uri.parse('https://api.deezer.com/album/$albumId'))
          .timeout(const Duration(seconds: 12));
      final album = jsonDecode(ar.body) as Map<String, dynamic>;
      final genres = ((album['genres'] as Map?)?['data'] as List?) ?? [];
      if (mounted) {
        setState(() {
          if (genres.isNotEmpty) {
            _genre.text = (genres.first as Map)['name'] as String;
          }
          final date = album['release_date'] as String?;
          if (date != null && date.length >= 4) _year.text = date.substring(0, 4);
        });
        toast(context, 'Metadata filled — review, then Save');
      }
    } catch (_) {
      if (mounted) toast(context, 'Lookup failed. Check your connection.');
    }
  }

  TagData _collect(Track base) => TagData()
    ..title = _title.text.trim()
    ..artist = _artist.text.trim()
    ..album = _album.text.trim()
    ..albumArtist = _albumArtist.text.trim()
    ..genre = _genre.text.trim()
    ..composer = _composer.text.trim()
    ..year = int.tryParse(_year.text) ?? 0
    ..trackNo = int.tryParse(_trackNo.text) ?? 0
    ..discNo = int.tryParse(_discNo.text) ?? 0
    ..lyrics = _lyrics.text
    ..artwork = _artworkChanged ? _artwork : null
    ..artworkMime = _artworkMime;

  Future<void> _save() async {
    setState(() => _saving = true);
    final targets = widget.batch ?? [widget.track];
    var ok = 0;
    final errors = <String>[];
    for (final t in targets) {
      try {
        final bytes = await widget.store.readTrackBytes(t);
        if (bytes == null) {
          errors.add('${t.title}: cannot read file');
          continue;
        }
        final existing = readTags(bytes, t.path ?? t.id);
        final data = _collect(t);
        if (widget.batch != null) {
          // Batch: keep each song's own title/track number/lyrics.
          data.title = existing.title.isEmpty ? t.title : existing.title;
          data.trackNo = t.trackNo;
          data.lyrics = existing.lyrics;
          if (!_artworkChanged) data.artwork = null;
        } else if (!_artworkChanged) {
          data.artwork = existing.artwork;
          data.artworkMime = existing.artworkMime;
        }
        final out = writeTags(bytes, t.path ?? t.id, data);
        final err = await widget.store.writeTrackBytes(t, out);
        if (err != null) {
          errors.add('${t.title}: $err');
          continue;
        }
        // Update in-memory library.
        t.title = data.title.isEmpty ? t.title : data.title;
        t.artist = data.artist.isEmpty ? t.artist : data.artist;
        t.album = data.album.isEmpty ? t.album : data.album;
        t.albumArtist = data.albumArtist;
        t.genre = data.genre;
        t.composer = data.composer;
        t.year = data.year;
        t.trackNo = data.trackNo;
        t.discNo = data.discNo;
        widget.store.onTagsEdited(t);
        ok++;
      } catch (e) {
        errors.add('${t.title}: $e');
      }
    }
    clearArtCache();
    widget.store.saveUserData();
    if (!mounted) return;
    setState(() => _saving = false);
    if (errors.isEmpty) {
      toast(context,
          ok == 1 ? 'Tags saved to file' : 'Tags saved to $ok files');
      Navigator.pop(context, true);
    } else {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ok > 0 ? 'Saved $ok, some failed' : 'Could not save'),
          content: SingleChildScrollView(child: Text(errors.join('\n'))),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'))
          ],
        ),
      );
    }
  }

  Widget _field(TextEditingController c, String label,
      {TextInputType? keyboard, int lines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: keyboard,
        maxLines: lines,
        decoration: InputDecoration(
            labelText: label,
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final batch = widget.batch;
    return Scaffold(
      appBar: AppBar(
        title: Text(batch != null
            ? 'Edit ${batch.length} songs'
            : 'Edit tags'),
        actions: [
          IconButton(
              icon: const Icon(Icons.auto_fix_high_rounded),
              tooltip: 'Find metadata & artwork online',
              onPressed: _fetchSuggestions),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: InkWell(
                    onTap: _pickArtwork,
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: _artwork != null
                            ? Image.memory(_artwork!,
                                width: 180, height: 180, fit: BoxFit.cover)
                            : Container(
                                width: 180, height: 180,
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHigh,
                                child: const Icon(Icons.music_note_rounded,
                                    size: 72)),
                      ),
                      Positioned(
                        right: 8, bottom: 8,
                        child: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary,
                            child: const Icon(Icons.photo_camera_rounded,
                                color: Colors.white, size: 18)),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                    child: Text(
                        _format.isEmpty
                            ? ''
                            : canWriteTags(_format)
                                ? '${_format.toUpperCase()} • tags write into the file'
                                : '${_format.toUpperCase()} • tag writing not supported yet for this format',
                        style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontSize: 12))),
                const SizedBox(height: 16),
                if (batch == null) _field(_title, 'Title'),
                _field(_artist, 'Artist'),
                _field(_album, 'Album'),
                _field(_albumArtist, 'Album artist'),
                Row(children: [
                  Expanded(child: _field(_genre, 'Genre')),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _field(_year, 'Year',
                          keyboard: TextInputType.number)),
                ]),
                Row(children: [
                  Expanded(
                      child: _field(_trackNo, 'Track #',
                          keyboard: TextInputType.number)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _field(_discNo, 'Disc #',
                          keyboard: TextInputType.number)),
                ]),
                _field(_composer, 'Composer'),
                if (batch == null)
                  _field(_lyrics, 'Lyrics (paste LRC for synced)', lines: 6),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_rounded),
                  label: Text(_saving ? 'Saving…' : 'Save to file'),
                ),
                const SizedBox(height: 8),
                Text(
                    widget.store.backupTags
                        ? 'Original file is backed up before writing.'
                        : 'Tip: enable tag backups in Settings.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12)),
              ],
            ),
    );
  }
}
