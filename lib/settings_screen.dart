import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'auth_config.dart';
import 'screens.dart' show fmtBytes;
import 'services.dart';
import 'widgets.dart';

bool _gsiInitialized = false;

Future<void> _ensureGsi() async {
  if (_gsiInitialized) return;
  // serverClientId (Web OAuth client ID, a public identifier) is REQUIRED
  // on Android by google_sign_in 7.x; the Android OAuth client
  // (ng.olawande.sabiplay + release SHA-1) authorizes the app itself.
  await GoogleSignIn.instance
      .initialize(serverClientId: googleServerClientId);
  _gsiInitialized = true;
}

Future<void> googleSignIn(BuildContext context) async {
  if (!(Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
    toast(context,
        'Google sign-in is available on Android. Guest mode works fully without it.');
    return;
  }
  if (!googleSignInConfigured) {
    toast(context,
        "Google sign-in isn't set up in this build yet. Guest mode works fully without it.");
    return;
  }
  try {
    await _ensureGsi();
    final account = await GoogleSignIn.instance.authenticate(scopeHint: const [
      'email',
      'profile',
    ]);
    store.googleName = account.displayName ?? account.email;
    store.googleEmail = account.email;
    store.googlePhotoUrl = account.photoUrl;
    await store.saveSettings();
    store.refresh();
    // YouTube read scope powers search/matching/import directly with the
    // OAuth token — no API-key paste. Profile succeeds even if declined.
    const scopes = ['https://www.googleapis.com/auth/youtube.readonly'];
    try {
      final authz = await account.authorizationClient.authorizeScopes(scopes);
      youtubeAccessToken = authz.accessToken;
      youtubeTokenRefresher = () async {
        try {
          final a =
              await account.authorizationClient.authorizationForScopes(scopes);
          youtubeAccessToken = a?.accessToken;
          return youtubeAccessToken;
        } catch (_) {
          return null;
        }
      };
    } catch (_) {}
    if (context.mounted) toast(context, 'Signed in as ${account.email}');
  } catch (e) {
    // Never show raw exception text to the user.
    if (context.mounted) toast(context, friendlyGoogleSignInError(e));
  }
}

Future<void> googleSignOut() async {
  youtubeAccessToken = null;
  youtubeTokenRefresher = null;
  try {
    if (googleSignInConfigured) {
      await _ensureGsi();
      await GoogleSignIn.instance.signOut();
    }
  } catch (_) {}
  store.googleName = null;
  store.googleEmail = null;
  store.googlePhotoUrl = null;
  await store.saveSettings();
  store.refresh();
}

Widget googleAvatar({double radius = 26}) {
  if (store.googlePhotoUrl != null) {
    return CircleAvatar(
        radius: radius, backgroundImage: NetworkImage(store.googlePhotoUrl!));
  }
  return CircleAvatar(
    radius: radius,
    backgroundColor: kAccent,
    child: Text(
      (store.googleName?.isNotEmpty == true ? store.googleName![0] : 'S')
          .toUpperCase(),
      style: TextStyle(
          fontFamily: 'Roboto',
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: radius * 0.8),
    ),
  );
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              googleAvatar(radius: 36),
              const SizedBox(height: 10),
              Text(store.googleName ?? 'SabiPlay listener',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900)),
              Text(
                  store.googleEmail ??
                      'Not signed in — everything still works, free.',
                  style: TextStyle(color: Colors.grey.shade500)),
              const SizedBox(height: 16),
              if (store.googleEmail == null)
                FilledButton.icon(
                  icon: const Icon(Icons.login),
                  label: const Text('Sign in with Google'),
                  onPressed: () => googleSignIn(context),
                )
              else
                Wrap(spacing: 10, children: [
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.switch_account),
                    label: const Text('Switch account'),
                    onPressed: () async {
                      await googleSignOut();
                      if (context.mounted) await googleSignIn(context);
                    },
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.logout),
                    label: const Text('Sign out'),
                    onPressed: googleSignOut,
                  ),
                ]),
            ]),
          ),
          const SectionHeader(title: 'Your SabiPlay recap'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              childAspectRatio: 1.45,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              children: [
                _stat(context, '${store.totalPlays}', 'Songs played'),
                _stat(context, store.topArtist ?? '—', 'Top artist'),
                _stat(context, '${store.liked.length}', 'Liked songs'),
                _stat(context, '${store.playlists.length}', 'Playlists'),
                _stat(context, '${store.localTracks.length}',
                    'Downloads (offline)'),
                _stat(context, '${store.savedAlbums.length}', 'Saved albums'),
              ],
            ),
          ),
          const SectionHeader(title: 'Listening statistics'),
          ListTile(
            leading: const Icon(Icons.bar_chart),
            title: Text('${store.history.length} songs in recent history'),
            subtitle: Text(
                '${store.localTracks.length} offline songs • ${store.savedAlbums.length} saved albums'),
          ),
          const CreditStrip(),
          const SizedBox(height: 90),
        ]),
      ),
    );
  }

  Widget _stat(BuildContext context, String value, String label) => Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: kAccent)),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            ]),
      );
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _ytKey = TextEditingController(text: store.youtubeApiKey);
  late final _jamendo = TextEditingController(text: store.jamendoClientId);
  late final _sbUrl = TextEditingController(text: store.supabaseUrl);
  late final _sbKey = TextEditingController(text: store.supabaseAnonKey);
  late final _syncId = TextEditingController(text: store.syncId);
  bool _syncBusy = false;

  @override
  void dispose() {
    _ytKey.dispose();
    _jamendo.dispose();
    _sbUrl.dispose();
    _sbKey.dispose();
    _syncId.dispose();
    super.dispose();
  }

  String _randomSyncId() {
    final r = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return 'sabi-${List.generate(24, (_) => chars[r.nextInt(chars.length)]).join()}';
  }

  Future<void> _saveKeys() async {
    store.youtubeApiKey = _ytKey.text.trim();
    store.jamendoClientId = _jamendo.text.trim();
    store.supabaseUrl = _sbUrl.text.trim();
    store.supabaseAnonKey = _sbKey.text.trim();
    store.syncId = _syncId.text.trim();
    await store.saveSettings();
    if (mounted) toast(context, 'Settings saved');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(children: [
        const SectionHeader(title: 'Playback'),
        ListenableBuilder(
          listenable: store,
          builder: (context, _) => Column(children: [
            SwitchListTile(
              secondary: const Icon(Icons.block),
              title: const Text('Prefer ad-free sources'),
              subtitle: const Text(
                  'Downloads, Audius and Jamendo play first. YouTube is only a labelled fallback — ads may show on free accounts; YouTube Premium plays ad-free. SabiPlay itself never inserts ads.'),
              value: store.preferAdFreeSources,
              onChanged: (v) async {
                store.preferAdFreeSources = v;
                await store.saveSettings();
                store.refresh();
              },
            ),
          ]),
        ),
        const SectionHeader(title: 'Customization'),
        ListenableBuilder(
          listenable: store,
          builder: (context, _) =>
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: 'dark',
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode)),
                  ButtonSegment(
                      value: 'light',
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode)),
                  ButtonSegment(
                      value: 'system',
                      label: Text('System'),
                      icon: Icon(Icons.phone_android)),
                ],
                selected: {store.themeMode},
                onSelectionChanged: (sel) async {
                  store.themeMode = sel.first;
                  await store.saveSettings();
                  store.refresh();
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Text('Accent colour',
                  style: TextStyle(
                      fontFamily: 'Roboto', fontWeight: FontWeight.w700)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(spacing: 12, runSpacing: 12, children: [
                for (final a in const <(String, int)>[
                  ('Coral', 0xFFFF6B4A),
                  ('Teal', 0xFF2DD4BF),
                  ('Gold', 0xFFF5B841),
                  ('Violet', 0xFF8B7CF6),
                  ('Pink', 0xFFF472B6),
                  ('Green', 0xFF4ADE80),
                  ('Blue', 0xFF60A5FA),
                  ('Red', 0xFFF87171),
                ])
                  Tooltip(
                    message: a.$1,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () async {
                        store.accentColor = a.$2;
                        store.dynamicAccent = false;
                        await store.saveSettings();
                        store.refresh();
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Color(a.$2),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: store.accentColor == a.$2 &&
                                    !store.dynamicAccent
                                ? Colors.white
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: store.accentColor == a.$2 && !store.dynamicAccent
                            ? const Icon(Icons.check, color: Colors.black)
                            : null,
                      ),
                    ),
                  ),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _customColour(context),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white38),
                    ),
                    child: const Icon(Icons.colorize),
                  ),
                ),
              ]),
            ),
            SwitchListTile(
              title: const Text('Dynamic colour from artwork'),
              subtitle: const Text('Accent follows the current song cover'),
              value: store.dynamicAccent,
              onChanged: (v) async {
                store.dynamicAccent = v;
                await store.saveSettings();
                store.refresh();
              },
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Text('App icon (Android)',
                  style: TextStyle(
                      fontFamily: 'Roboto', fontWeight: FontWeight.w700)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(spacing: 10, children: [
                for (final icon in const [
                  ('default', 'Classic', 0xFFFF6B4A),
                  ('coral', 'Coral', 0xFFFF6B4A),
                  ('teal', 'Teal', 0xFF2DD4BF),
                  ('gold', 'Gold', 0xFFF5B841),
                  ('violet', 'Violet', 0xFF8B7CF6),
                  ('light', 'Light', 0xFFF5F5F5),
                ])
                  ChoiceChip(
                    avatar: CircleAvatar(
                        backgroundColor: Color(icon.$3), radius: 9),
                    label: Text(icon.$2),
                    selected: store.appIcon == icon.$1,
                    onSelected: (_) => _setAppIcon(context, icon.$1),
                  ),
              ]),
            ),
            ListTile(
              title: const Text('Navigation icon style'),
              trailing: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'rounded', label: Text('Rounded')),
                  ButtonSegment(value: 'outline', label: Text('Outline')),
                  ButtonSegment(value: 'filled', label: Text('Filled')),
                ],
                selected: {store.navIconStyle},
                onSelectionChanged: (sel) async {
                  store.navIconStyle = sel.first;
                  await store.saveSettings();
                  store.refresh();
                },
              ),
            ),
            ListTile(
              title: const Text('Font size'),
              subtitle: Slider(
                value: store.fontScale,
                min: 0.85,
                max: 1.3,
                divisions: 9,
                label: '${(store.fontScale * 100).round()}%',
                onChanged: (v) async {
                  store.fontScale = v;
                  await store.saveSettings();
                  store.refresh();
                },
              ),
            ),
            SwitchListTile(
              title: const Text('Compact layout'),
              value: store.compactDensity,
              onChanged: (v) async {
                store.compactDensity = v;
                await store.saveSettings();
                store.refresh();
              },
            ),
            ListTile(
              title: const Text('Player artwork style'),
              trailing: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'rounded', label: Text('Rounded')),
                  ButtonSegment(value: 'circle', label: Text('Circle')),
                  ButtonSegment(value: 'square', label: Text('Square')),
                ],
                selected: {store.playerStyle},
                onSelectionChanged: (sel) async {
                  store.playerStyle = sel.first;
                  await store.saveSettings();
                  store.refresh();
                },
              ),
            ),
            ListTile(
              title: const Text('Mini-player style'),
              trailing: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'glass', label: Text('Glass')),
                  ButtonSegment(value: 'solid', label: Text('Solid')),
                ],
                selected: {store.miniPlayerStyle},
                onSelectionChanged: (sel) async {
                  store.miniPlayerStyle = sel.first;
                  await store.saveSettings();
                  store.refresh();
                },
              ),
            ),
            ListTile(
              title: const Text('Lyrics font size'),
              subtitle: Slider(
                value: store.lyricsFontSize,
                min: 18,
                max: 36,
                divisions: 9,
                label: '${store.lyricsFontSize.round()}',
                onChanged: (v) async {
                  store.lyricsFontSize = v;
                  await store.saveSettings();
                  store.refresh();
                },
              ),
            ),
            SwitchListTile(
              title: const Text('Lyrics highlight uses accent colour'),
              value: store.lyricsHighlightAccent,
              onChanged: (v) async {
                store.lyricsHighlightAccent = v;
                await store.saveSettings();
                store.refresh();
              },
            ),
            ListTile(
              title: const Text('Start screen'),
              trailing: DropdownButton<int>(
                value: store.startTab,
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Home')),
                  DropdownMenuItem(value: 1, child: Text('Explore')),
                  DropdownMenuItem(value: 2, child: Text('Search')),
                  DropdownMenuItem(value: 3, child: Text('Library')),
                ],
                onChanged: (v) async {
                  if (v == null) return;
                  store.startTab = v;
                  await store.saveSettings();
                  store.refresh();
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Text(
                  'Home sections (drag to reorder, toggle to show/hide)',
                  style: TextStyle(
                      fontFamily: 'Roboto', fontWeight: FontWeight.w700)),
            ),
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              onReorder: (oldI, newI) async {
                if (newI > oldI) newI--;
                final id = store.homeSections.removeAt(oldI);
                store.homeSections.insert(newI, id);
                await store.saveSettings();
                store.refresh();
              },
              children: [
                for (final id in store.homeSections)
                  ListTile(
                    key: ValueKey(id),
                    leading: const Icon(Icons.drag_handle),
                    title: Text(const {
                          'continue': 'Continue listening',
                          'mixes': 'Daily Mixes',
                          'playlists': 'Your playlists',
                          'trending': 'Trending now',
                          'audius': 'Free full songs (Audius)',
                          'releases': 'New releases',
                          'artists': 'Popular artists',
                          'genres': 'Browse by genre',
                        }[id] ??
                        id),
                    trailing: Switch(
                      value: !store.hiddenHomeSections.contains(id),
                      onChanged: (v) async {
                        if (v) {
                          store.hiddenHomeSections.remove(id);
                        } else {
                          store.hiddenHomeSections.add(id);
                        }
                        await store.saveSettings();
                        store.refresh();
                      },
                    ),
                  ),
              ],
            ),
          ]),
        ),
        const SectionHeader(title: 'Music sources (optional keys)'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Optional fallback only — signing in with Google already enables YouTube search, exact matching and library import, no key needed. Guest mode plays Audius/Jamendo/downloads with no account. Jamendo client_id is free from devportal.jamendo.com.',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ytKey,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'YouTube Data API key (optional fallback)',
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _jamendo,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Jamendo client_id (optional, free full streams)',
                  helperText:
                      'Free from devportal.jamendo.com. Jamendo tracks are Creative Commons — attribution and licence are shown in player details. Free tier is non-commercial.',
                  helperMaxLines: 3,
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
                icon: const Icon(Icons.save),
                label: const Text('Save keys'),
                onPressed: _saveKeys),
          ]),
        ),
        const SectionHeader(title: 'Account'),
        ListenableBuilder(
          listenable: store,
          builder: (context, _) => ListTile(
            leading: googleAvatar(),
            title: Text(store.googleName ?? 'Sign in with Google',
                style: const TextStyle(
                    fontFamily: 'Roboto', fontWeight: FontWeight.w700)),
            subtitle: Text(store.googleEmail ??
                'Optional. Your avatar, name and email show here after sign-in.'),
            trailing: store.googleEmail == null
                ? const Icon(Icons.chevron_right)
                : PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'switch') {
                        await googleSignOut();
                        if (context.mounted) await googleSignIn(context);
                      } else {
                        await googleSignOut();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'switch', child: Text('Switch account')),
                      PopupMenuItem(value: 'out', child: Text('Sign out')),
                    ],
                  ),
            onTap:
                store.googleEmail == null ? () => googleSignIn(context) : null,
          ),
        ),
        const SectionHeader(title: 'Sync (optional, your own backend)'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Local-first: your library lives on this device. To sync Android ↔ Windows, create a free Supabase project (schema in the supabase/ folder), then paste its URL + anon key and a secret sync ID. Use the same sync ID on both devices. Treat the sync ID like a password.',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
                controller: _sbUrl,
                decoration: const InputDecoration(
                    labelText: 'Supabase project URL',
                    border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(
                controller: _sbKey,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Supabase anon key',
                    border: OutlineInputBorder())),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                    controller: _syncId,
                    decoration: const InputDecoration(
                        labelText: 'Sync ID (secret)',
                        border: OutlineInputBorder())),
              ),
              IconButton(
                icon: const Icon(Icons.casino),
                tooltip: 'Generate sync ID',
                onPressed: () => setState(() => _syncId.text = _randomSyncId()),
              ),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              FilledButton.icon(
                  icon: const Icon(Icons.save),
                  label: const Text('Save keys'),
                  onPressed: _saveKeys),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.cloud_upload),
                label: const Text('Push library'),
                onPressed: _syncBusy
                    ? null
                    : () async {
                        await _saveKeys();
                        setState(() => _syncBusy = true);
                        try {
                          await store.syncPush();
                          if (context.mounted)
                            toast(context, 'Library pushed to your Supabase');
                        } catch (e) {
                          if (context.mounted) toast(context, '$e');
                        }
                        setState(() => _syncBusy = false);
                      },
              ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.cloud_download),
                label: const Text('Pull library'),
                onPressed: _syncBusy
                    ? null
                    : () async {
                        await _saveKeys();
                        setState(() => _syncBusy = true);
                        try {
                          await store.syncPull();
                          if (context.mounted)
                            toast(context, 'Library pulled from your Supabase');
                        } catch (e) {
                          if (context.mounted) toast(context, '$e');
                        }
                        setState(() => _syncBusy = false);
                      },
              ),
            ]),
          ]),
        ),
        const SectionHeader(title: 'Library backup (no backend needed)'),
        ListTile(
          leading: const Icon(Icons.file_download),
          title: const Text('Export library file'),
          subtitle: const Text(
              'Playlists, liked songs, history — move it to your other device'),
          onTap: () async {
            final dir = await Directory.systemTemp.createTemp();
            final file = File('${dir.path}/sabiplay-library.json');
            await file.writeAsString(const JsonEncoder.withIndent('  ')
                .convert(store.libraryJson()));
            await SharePlus.instance.share(ShareParams(
                files: [XFile(file.path)],
                text: 'SabiPlay Music library backup'));
          },
        ),
        ListTile(
          leading: const Icon(Icons.file_upload),
          title: const Text('Import library file'),
          onTap: () async {
            final picked = await FilePicker.pickFile(
                type: FileType.custom, allowedExtensions: ['json']);
            final path = picked?.path;
            if (path == null) return;
            try {
              final j = jsonDecode(await File(path).readAsString())
                  as Map<String, dynamic>;
              store.applyLibraryJson(j);
              await store.save();
              if (context.mounted) toast(context, 'Library imported');
            } catch (e) {
              if (context.mounted)
                toast(context, 'That file is not a SabiPlay library export.');
            }
          },
        ),
        const SectionHeader(title: 'Downloads & storage'),
        ListenableBuilder(
          listenable: store,
          builder: (context, _) => SwitchListTile(
            title: const Text('Wi-Fi only downloads'),
            value: store.wifiOnlyDownloads,
            onChanged: (v) async {
              store.wifiOnlyDownloads = v;
              await store.saveSettings();
              store.refresh();
            },
          ),
        ),
        FutureBuilder<int>(
          future: store.offlineBytes(),
          builder: (context, snap) => ListTile(
            leading: const Icon(Icons.storage),
            title: Text('Offline music: ${fmtBytes(snap.data ?? 0)}'),
            subtitle: Text('${store.localTracks.length} imported songs'),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.history),
          title: const Text('Clear listening history'),
          onTap: () async {
            store.history = [];
            store.playCounts = {};
            await store.save();
            if (context.mounted) toast(context, 'History cleared');
          },
        ),
        const SectionHeader(title: 'About'),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('About SabiPlay Music v1.0.0'),
          subtitle: const Text(
              'Free, no ads inserted by the app. Full songs via official YouTube embed, Audius/Jamendo streams and your offline files.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const AboutScreen())),
        ),
        const CreditStrip(),
        const SizedBox(height: 90),
      ]),
    );
  }

  Future<void> _setAppIcon(BuildContext context, String variant) async {
    store.appIcon = variant;
    await store.saveSettings();
    store.refresh();
    if (!Platform.isAndroid) {
      toast(context,
          'Icon choice saved. On Windows, pick the icon variant during installation.');
      return;
    }
    try {
      const channel = MethodChannel('ng.olawande.sabiplay/icon');
      await channel.invokeMethod('setIcon', {'variant': variant});
      if (context.mounted)
        toast(context, 'App icon updated — check your home screen');
    } catch (e) {
      if (context.mounted) toast(context, 'Could not switch icon: $e');
    }
  }

  Future<void> _customColour(BuildContext context) async {
    var r = 255.0, g = 107.0, b = 74.0;
    Widget slider(String label, double value, ValueChanged<double> onChanged) =>
        Row(children: [
          SizedBox(width: 52, child: Text(label)),
          Expanded(
              child:
                  Slider(value: value, min: 0, max: 255, onChanged: onChanged)),
          Text('${value.round()}'),
        ]);
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Custom accent colour'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: Color.fromARGB(255, r.round(), g.round(), b.round()),
                shape: BoxShape.circle,
              ),
            ),
            slider('Red', r, (v) => setLocal(() => r = v)),
            slider('Green', g, (v) => setLocal(() => g = v)),
            slider('Blue', b, (v) => setLocal(() => b = v)),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(
                  ctx,
                  Color.fromARGB(255, r.round(), g.round(), b.round())
                      .toARGB32()),
              child: const Text('Use colour'),
            ),
          ],
        ),
      ),
    );
    if (picked != null) {
      store.accentColor = picked;
      store.dynamicAccent = false;
      await store.saveSettings();
      store.refresh();
    }
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About SabiPlay')),
      body: ListView(children: [
        const SizedBox(height: 24),
        const Center(
            child: Text('SabiPlay Music',
                style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 28,
                    fontWeight: FontWeight.w900))),
        const Center(child: Text('Version 1.0.0 • Free • No ads from the app')),
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'Tap a song and the full track plays in-app: catalog songs via YouTube\'s '
            'official embedded player (YouTube ads may show), free full streams from '
            'Audius/Jamendo, and your own downloaded/imported files fully offline with '
            'background + lock-screen controls. Metadata, artwork and synced lyrics are '
            'collected automatically (Deezer, iTunes Search, MusicBrainz, LRCLIB). '
            'SabiPlay never rips audio, blocks ads, or bypasses subscriptions.\n\n'
            'Not affiliated with YouTube, Google, Deezer, Audius, Jamendo or LRCLIB.',
            style: TextStyle(height: 1.55),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.code),
          title: const Text('github.com/ola1de'),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => launchUrl(Uri.parse('https://github.com/ola1de'),
              mode: LaunchMode.externalApplication),
        ),
        const CreditStrip(),
        const SizedBox(height: 90),
      ]),
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;
  static const _pages = [
    (
      Icons.music_note,
      'Welcome to SabiPlay Music',
      'A free, premium music app for Android and Windows. No subscription. No ads inserted by SabiPlay.'
    ),
    (
      Icons.library_music,
      'Your library, everywhere',
      'Tap a song and the full track plays in-app, with synced lyrics, automatic artwork and credits. Import your playlists and download your own music for offline.'
    ),
    (
      Icons.smart_display,
      'Full songs on YouTube',
      'Sign in with Google for full songs + your playlists, or continue as guest — Audius, downloads, lyrics and playlists all work with no account. YouTube ads may show in its official player.'
    ),
  ];

  Future<void> _finish() async {
    store.onboarded = true;
    await store.saveSettings();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: PageView.builder(
              controller: _page,
              itemCount: _pages.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF1B1B24),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Icon(_pages[i].$1, size: 58, color: kAccent),
                      ),
                      const SizedBox(height: 32),
                      Text(_pages[i].$2,
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 14),
                      Text(_pages[i].$3,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.grey.shade500,
                              fontSize: 16,
                              height: 1.5)),
                    ]),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _pages.length; i++)
                Container(
                  width: _index == i ? 26 : 9,
                  height: 9,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: _index == i ? kAccent : Colors.grey.shade700,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16)),
                  onPressed: () {
                    if (_index < _pages.length - 1) {
                      _page.nextPage(
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeOut);
                    } else {
                      _finish();
                    }
                  },
                  child: Text(_index < _pages.length - 1
                      ? 'Continue'
                      : 'Continue as guest — free, no account'),
                ),
              ),
              TextButton(
                onPressed: () async {
                  await googleSignIn(context);
                  await _finish();
                },
                child: const Text(
                    'Sign in with Google — full songs + your library'),
              ),
              const SizedBox(height: 12),
            ]),
          ),
        ]),
      ),
    );
  }
}
