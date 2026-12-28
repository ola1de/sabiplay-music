import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../online/online.dart';
import 'store.dart';
import 'track_widgets.dart';
import 'ui.dart';

class SettingsScreen extends StatelessWidget {
  final AppStore store;
  final VoidCallback onAddFolder;
  final GoogleAuth? auth;
  const SettingsScreen(this.store, this.onAddFolder, {super.key, this.auth});

  static const accents = [
    (0xFFFF5A3C, 'Coral'),
    (0xFF00BFA6, 'Teal'),
    (0xFFFFB300, 'Gold'),
    (0xFF7C4DFF, 'Violet'),
    (0xFFEC407A, 'Pink'),
    (0xFF42A5F5, 'Blue'),
    (0xFF66BB6A, 'Green'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(children: [
        const SectionTitle('Account'),
        if (auth != null)
          ListenableBuilder(
            listenable: auth!,
            builder: (context, _) => ListTile(
              leading: store.googlePhotoUrl != null
                  ? CircleAvatar(
                      backgroundImage: NetworkImage(store.googlePhotoUrl!))
                  : const CircleAvatar(
                      child: Icon(Icons.person_rounded)),
              title: Text(store.googleName ?? 'Guest mode'),
              subtitle: Text(store.googleEmail ??
                  'Browse, search, lyrics and local library work without an account. Sign in to play full songs online.'),
              trailing: FilledButton(
                onPressed: () async {
                  if (auth!.signedIn || store.googleEmail != null) {
                    await auth!.signOut();
                    store.googleName = null;
                    store.googleEmail = null;
                    store.googlePhotoUrl = null;
                    store.saveSettings();
                  } else {
                    final err = await auth!.signIn();
                    if (err != null) {
                      if (context.mounted) toast(context, err);
                    } else {
                      store.googleName = auth!.name;
                      store.googleEmail = auth!.email;
                      store.googlePhotoUrl = auth!.photoUrl;
                      store.saveSettings();
                      if (context.mounted) {
                        toast(context, 'Signed in as ${auth!.email}');
                      }
                    }
                  }
                },
                child: Text(store.googleEmail != null
                    ? 'Sign out'
                    : 'Sign in with Google'),
              ),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.key_rounded),
          title: const Text('YouTube API key (optional)'),
          subtitle: Text(store.youtubeApiKey.isEmpty
              ? 'Only needed on Windows or without Google sign-in'
              : 'Saved • ending ${store.youtubeApiKey.length > 4 ? store.youtubeApiKey.substring(store.youtubeApiKey.length - 4) : ''}'),
          onTap: () async {
            final key = await promptText(
                context, 'YouTube API key', 'Paste your Data API v3 key',
                initial: store.youtubeApiKey);
            if (key != null) {
              store.youtubeApiKey = key.trim();
              store.saveSettings();
              if (context.mounted) toast(context, 'API key saved');
            }
          },
        ),
        const SectionTitle('Library'),
        ListTile(
          leading: const Icon(Icons.refresh_rounded),
          title: const Text('Rescan music'),
          subtitle: Text(store.scanMessage),
          onTap: store.scan,
        ),
        ListTile(
          leading: const Icon(Icons.folder_open_rounded),
          title: const Text('Add music folder'),
          subtitle: Text(store.folders.isEmpty
              ? 'Watch a folder for songs'
              : store.folders.join('\n')),
          onTap: onAddFolder,
        ),
        for (final f in store.folders)
          ListTile(
            leading: const Icon(Icons.folder_rounded),
            title: Text(f, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () {
                  store.folders.remove(f);
                  store.saveUserData();
                  store.scan();
                }),
          ),
        const SectionTitle('Lyrics'),
        SwitchListTile(
          secondary: const Icon(Icons.lyrics_rounded),
          title: const Text('Auto-find synced lyrics'),
          subtitle: Text(
              '${store.lyricsReadyCount} of ${store.tracks.length} songs ready'),
          value: store.autoLyrics,
          onChanged: (v) {
            store.autoLyrics = v;
            store.saveSettings();
            if (v) store.fetchMissingLyrics();
          },
        ),
        if (store.lyricsTotal > 0 && store.lyricsProgress < store.lyricsTotal)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LinearProgressIndicator(
                value: store.lyricsProgress / store.lyricsTotal),
          ),
        ListTile(
          leading: const Icon(Icons.search_rounded),
          title: const Text('Fetch lyrics now'),
          subtitle: const Text('Embedded, .lrc files, then LRCLIB'),
          onTap: () {
            store.clearLyricsMissing();
            store.fetchMissingLyrics();
            toast(context, 'Fetching lyrics in the background');
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.wifi_rounded),
          title: const Text('Fetch lyrics on Wi-Fi only'),
          subtitle: const Text('Background fetching waits for Wi-Fi'),
          value: store.lyricsWifiOnly,
          onChanged: (v) {
            store.lyricsWifiOnly = v;
            store.saveSettings();
            if (!v && store.autoLyrics) store.fetchMissingLyrics();
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.view_sidebar_rounded),
          title: const Text('Lyrics side panel on desktop'),
          subtitle:
              const Text('Synced lyrics show automatically beside the app'),
          value: store.desktopLyricsPanel,
          onChanged: (v) {
            store.desktopLyricsPanel = v;
            store.saveSettings();
          },
        ),
        const SectionTitle('Tags'),
        SwitchListTile(
          secondary: const Icon(Icons.backup_rounded),
          title: const Text('Back up file before tag edits'),
          value: store.backupTags,
          onChanged: (v) {
            store.backupTags = v;
            store.saveSettings();
          },
        ),
        const ListTile(
          leading: Icon(Icons.info_outline_rounded),
          title: Text('Tag writing support'),
          subtitle: Text(
              'MP3 and FLAC write into the file. M4A/OGG are read-only for now.'),
        ),
        const SectionTitle('Appearance'),
        ListTile(
          leading: const Icon(Icons.brightness_6_rounded),
          title: const Text('Theme'),
          trailing: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'dark', label: Text('Dark')),
              ButtonSegment(value: 'light', label: Text('Light')),
              ButtonSegment(value: 'system', label: Text('Auto')),
            ],
            selected: {store.themeMode},
            onSelectionChanged: (v) {
              store.themeMode = v.first;
              store.saveSettings();
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Wrap(spacing: 12, children: [
            for (final (value, name) in accents)
              InkWell(
                onTap: () {
                  store.accent = value;
                  store.saveSettings();
                },
                borderRadius: BorderRadius.circular(999),
                child: Column(children: [
                  CircleAvatar(
                    backgroundColor: Color(value),
                    child: store.accent == value
                        ? const Icon(Icons.check_rounded, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(height: 4),
                  Text(name, style: const TextStyle(fontSize: 11)),
                ]),
              ),
          ]),
        ),
        ListTile(
          leading: const Icon(Icons.text_fields_rounded),
          title: const Text('Text size'),
          subtitle: Slider(
            value: store.fontScale,
            min: 0.85, max: 1.3, divisions: 9,
            label: store.fontScale.toStringAsFixed(2),
            onChanged: (v) {
              store.fontScale = v;
              store.saveSettings();
            },
          ),
        ),
        if (Platform.isAndroid) ...[
          const SectionTitle('App icon'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              for (final v in ['default', 'coral', 'teal', 'gold', 'violet', 'light'])
                ChoiceChip(
                  label: Text(v[0].toUpperCase() + v.substring(1)),
                  selected: store.iconVariant == v,
                  onSelected: (_) async {
                    store.iconVariant = v;
                    store.saveSettings();
                    try {
                      await const MethodChannel(
                              'ng.olawande.sabiplay/icon')
                          .invokeMethod('setIcon', {'variant': v});
                    } catch (_) {}
                  },
                ),
            ]),
          ),
        ],
        const SectionTitle('Backup'),
        ListTile(
          leading: const Icon(Icons.file_download_rounded),
          title: const Text('Export backup'),
          subtitle: const Text('Playlists, liked, stats and history'),
          onTap: () async {
            final path = await FilePicker.saveFile(
                dialogTitle: 'Export SabiPlay backup',
                fileName: 'sabiplay-backup.json',
                bytes: utf8.encode(store.exportBackup()));
            if (path != null && context.mounted) {
              toast(context, 'Backup exported');
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.file_upload_rounded),
          title: const Text('Import backup'),
          onTap: () async {
            final res = await FilePicker.pickFiles(
                type: FileType.custom, allowedExtensions: ['json']);
            final path = res.isEmpty ? null : res.single.path;
            if (path == null) return;
            final ok = store.importBackup(await File(path).readAsString());
            if (context.mounted) {
              toast(context, ok ? 'Backup imported' : 'That file is not a SabiPlay backup');
            }
          },
        ),
        const SectionTitle('About'),
        const ListTile(
          leading: Icon(Icons.music_note_rounded),
          title: Text('SabiPlay Music v3.0.0'),
          subtitle: Text(
              'Online + local player. No ads inserted by the app. GPL-3.0.'),
        ),
        const CreditStrip(),
        const SizedBox(height: 90),
      ]),
    );
  }
}
