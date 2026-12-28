import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';
import 'local/player.dart';
import 'local/player_screen.dart';
import 'local/screens.dart';
import 'local/settings.dart';
import 'local/stats.dart';
import 'local/store.dart';
import 'local/ui.dart';
import 'local/wrapped.dart';
import 'online/online.dart';
import 'online/online_screens.dart';

final store = AppStore();
late final PlayerController player;
final googleAuth = GoogleAuth();
late final OnlinePlayer onlinePlayer;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  ));
  await store.init();
  googleAuth.name = store.googleName;
  googleAuth.email = store.googleEmail;
  googleAuth.photoUrl = store.googlePhotoUrl;
  player = PlayerController(store);
  await player.init();
  onlinePlayer = OnlinePlayer(store, googleAuth);
  onlinePlayer.onPlayStarted = () => player.player.pause();
  player.onPlayStarted = () => onlinePlayer.pause();
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    try {
      await windowManager.ensureInitialized();
      const options = WindowOptions(
        size: Size(1280, 820),
        minimumSize: Size(420, 560),
        center: true,
        title: 'SabiPlay Music',
      );
      await windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.show();
        await windowManager.focus();
      });
      await trayManager.setIcon('assets/tray_icon.ico');
      await trayManager.setToolTip('SabiPlay Music');
    } catch (_) {}
  }
  runApp(const SabiPlayApp());
  // Scan after first frame so the UI is instant.
  WidgetsBinding.instance.addPostFrameCallback((_) => store.scan());
}

class SabiPlayApp extends StatelessWidget {
  const SabiPlayApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final accent = Color(store.accent);
        return MaterialApp(
          title: 'SabiPlay Music',
          debugShowCheckedModeBanner: false,
          theme: sabiTheme(Brightness.light, accent, store.fontScale),
          darkTheme: sabiTheme(Brightness.dark, accent, store.fontScale),
          themeMode: switch (store.themeMode) {
            'light' => ThemeMode.light,
            'system' => ThemeMode.system,
            _ => ThemeMode.dark,
          },
          home: const Shell(),
        );
      },
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  Future<void> _addFolder() async {
    final path = await FilePicker.getDirectoryPath(
        dialogTitle: 'Choose your music folder');
    if (path == null) return;
    if (!store.folders.contains(path)) {
      store.folders.add(path);
      store.saveUserData();
    }
    await store.scan();
  }

  void _openPlayer() {
    Navigator.push(
        context,
        MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => PlayerScreen(store, player)));
  }

  void _openOnlinePlayer() {
    Navigator.push(
        context,
        MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) =>
                OnlinePlayerScreen(onlinePlayer, store, player)));
  }

  bool get _onlineActive =>
      onlinePlayer.current != null &&
      (onlinePlayer.playing || onlinePlayer.matching || player.current == null);

  Widget _miniPlayer({VoidCallback? onToggleLyrics}) {
    if (_onlineActive) {
      return OnlineMiniPlayer(onlinePlayer, store, player, _openOnlinePlayer);
    }
    return MiniPlayer(store, player, _openPlayer,
        onToggleLyrics: onToggleLyrics);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    void openSettings() => Navigator.push(context,
        MaterialPageRoute(
            builder: (_) => SettingsScreen(store, _addFolder, auth: googleAuth)));
    final pages = [
      HomeScreen(store, player, _addFolder, online: onlinePlayer),
      SearchScreen(store, player, online: onlinePlayer),
      LibraryScreen(store, player, online: onlinePlayer),
      CreateScreen(store, player, _addFolder, openSettings),
    ];
    final destinations = const [
      (Icons.home_rounded, 'Home'),
      (Icons.search_rounded, 'Search'),
      (Icons.library_music_rounded, 'Library'),
      (Icons.add_circle_rounded, 'Create'),
    ];
    return ListenableBuilder(
      listenable: Listenable.merge([store, player, onlinePlayer]),
      builder: (context, _) {
        final body = IndexedStack(index: _tab, children: pages);
        if (wide) {
          // Three-pane desktop shell: nav/library rail, centre rounded
          // panel, Now Playing + lyrics + queue right panel, 8px gutters,
          // persistent bottom player.
          return Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                NavigationRail(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  labelType: NavigationRailLabelType.all,
                  leading: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child:
                        CircleAvatar(child: Icon(Icons.music_note_rounded)),
                  ),
                  trailing: Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: IconButton(
                            icon: const Icon(Icons.settings_rounded),
                            tooltip: 'Settings',
                            onPressed: openSettings),
                      ),
                    ),
                  ),
                  destinations: [
                    for (final (icon, label) in destinations)
                      NavigationRailDestination(
                          icon: Icon(icon), label: Text(label))
                  ],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(20), child: body),
                ),
                if (store.desktopLyricsPanel &&
                    (_onlineActive || player.current != null)) ...[
                  const SizedBox(width: 8),
                  if (_onlineActive)
                    DesktopOnlinePanel(onlinePlayer, store, player,
                        onCollapse: () {
                      store.desktopLyricsPanel = false;
                      store.saveSettings();
                    })
                  else
                    DesktopLyricsPanel(store, player, onCollapse: () {
                      store.desktopLyricsPanel = false;
                      store.saveSettings();
                    }),
                ],
              ]),
            ),
            bottomNavigationBar: _miniPlayer(onToggleLyrics: () {
              store.desktopLyricsPanel = !store.desktopLyricsPanel;
              store.saveSettings();
            }),
          );
        }
        return Scaffold(
          body: body,
          bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
            _miniPlayer(),
            NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                for (final (icon, label) in destinations)
                  NavigationDestination(icon: Icon(icon), label: label)
              ],
            ),
          ]),
        );
      },
    );
  }
}

// Re-exported for tests / previews.
StatsSummary previewSummary() => summarize(store.events, StatsRange.month);
Widget wrappedPreview() => WrappedScreen(store, StatsRange.month);
