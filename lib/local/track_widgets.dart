import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'editor.dart';
import 'models.dart';
import 'player.dart';
import 'store.dart';
import 'ui.dart';

class TrackTile extends StatelessWidget {
  final Track track;
  final AppStore store;
  final PlayerController player;
  final List<Track> queueContext;
  final int indexInQueue;
  final String? trailingText;
  final VoidCallback? onRemove;
  const TrackTile(this.track, this.store, this.player,
      {super.key,
      required this.queueContext,
      required this.indexInQueue,
      this.trailingText,
      this.onRemove});
  @override
  Widget build(BuildContext context) {
    final isCurrent = player.current?.id == track.id;
    final accent = Theme.of(context).colorScheme.primary;
    return ListTile(
      leading: Artwork(track, store),
      title: Text(track.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
              color: isCurrent ? accent : null)),
      subtitle: Text(
          trailingText ?? '${track.artist} • ${track.album}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (isCurrent && player.playing)
          Icon(Icons.graphic_eq_rounded, color: accent, size: 20),
        if (track.durationMs > 0)
          Text(fmtDur(track.duration),
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12)),
        IconButton(
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () =>
                showTrackMenu(context, track, store, player, onRemove: onRemove)),
      ]),
      onTap: () {
        HapticFeedback.selectionClick();
        player.playQueue(queueContext, indexInQueue);
      },
      onLongPress: () =>
          showTrackMenu(context, track, store, player, onRemove: onRemove),
    );
  }
}

void showTrackMenu(BuildContext context, Track t, AppStore store,
    PlayerController player,
    {VoidCallback? onRemove}) {
  final liked = store.liked.contains(t.id);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetCtx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: Artwork(t, store),
          title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${t.artist} • ${t.album}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const Divider(height: 1),
        ListTile(
            leading: Icon(liked ? Icons.favorite : Icons.favorite_border),
            title: Text(liked ? 'Remove from Liked' : 'Like'),
            onTap: () {
              store.toggleLiked(t);
              Navigator.pop(sheetCtx);
            }),
        ListTile(
            leading: const Icon(Icons.playlist_play_rounded),
            title: const Text('Play next'),
            onTap: () {
              player.insertNext(t);
              Navigator.pop(sheetCtx);
              toast(context, 'Playing next');
            }),
        ListTile(
            leading: const Icon(Icons.queue_music_rounded),
            title: const Text('Add to queue'),
            onTap: () {
              player.addToQueue(t);
              Navigator.pop(sheetCtx);
              toast(context, 'Added to queue');
            }),
        ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: const Text('Add to playlist'),
            onTap: () {
              Navigator.pop(sheetCtx);
              showAddToPlaylist(context, t, store);
            }),
        ListTile(
            leading: const Icon(Icons.edit_rounded),
            title: const Text('Edit tags & artwork'),
            onTap: () {
              Navigator.pop(sheetCtx);
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => TagEditorScreen(t, store)));
            }),
        ListTile(
            leading: const Icon(Icons.lyrics_rounded),
            title: const Text('Find lyrics'),
            onTap: () async {
              Navigator.pop(sheetCtx);
              toast(context, 'Searching lyrics…');
              final res = await store.lyricsFor(t, force: true);
              if (context.mounted) {
                toast(
                    context,
                    res == null
                        ? 'No lyrics found for this song yet'
                        : res.synced
                            ? 'Synced lyrics saved'
                            : 'Lyrics saved');
              }
            }),
        if (onRemove != null)
          ListTile(
              leading: const Icon(Icons.remove_circle_outline),
              title: const Text('Remove from playlist'),
              onTap: () {
                Navigator.pop(sheetCtx);
                onRemove();
              }),
        const SizedBox(height: 8),
      ]),
    ),
  );
}

void showAddToPlaylist(BuildContext context, Track t, AppStore store) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetCtx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(
            title: Text('Add to playlist',
                style: TextStyle(fontWeight: FontWeight.w800))),
        for (final pl in store.playlists)
          ListTile(
            leading: const Icon(Icons.playlist_play_rounded),
            title: Text(pl.name),
            subtitle: Text('${pl.trackIds.length} songs'),
            onTap: () {
              if (!pl.trackIds.contains(t.id)) pl.trackIds.add(t.id);
              store.saveUserData();
              Navigator.pop(sheetCtx);
              toast(context, 'Added to ${pl.name}');
            },
          ),
        ListTile(
          leading: const Icon(Icons.add_rounded),
          title: const Text('New playlist'),
          onTap: () async {
            Navigator.pop(sheetCtx);
            final name = await promptText(context, 'New playlist', 'Name');
            if (name != null && name.trim().isNotEmpty) {
              final pl = store.createPlaylist(name.trim());
              pl.trackIds.add(t.id);
              store.saveUserData();
              if (context.mounted) toast(context, 'Added to ${pl.name}');
            }
          },
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
}

Future<String?> promptText(
    BuildContext context, String title, String label,
    {String initial = ''}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Save')),
      ],
    ),
  );
}
