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

final store = AppStore();
late final PlayerController player;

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
  player = PlayerController(store);
  await player.init();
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

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final pages = [
      HomeScreen(store, player, _addFolder),
      LibraryScreen(store, player),
      SearchScreen(store, player),
      StatsScreen(store, player),
      SettingsScreen(store, _addFolder),
    ];
    final destinations = const [
      (Icons.home_rounded, 'Home'),
      (Icons.library_music_rounded, 'Library'),
      (Icons.search_rounded, 'Search'),
      (Icons.bar_chart_rounded, 'Stats'),
      (Icons.settings_rounded, 'Settings'),
    ];
    return ListenableBuilder(
      listenable: Listenable.merge([store, player]),
      builder: (context, _) {
        final body = IndexedStack(index: _tab, children: pages);
        if (wide) {
          return Scaffold(
            body: Row(children: [
              NavigationRail(
                selectedIndex: _tab,
                onDestinationSelected: (i) => setState(() => _tab = i),
                labelType: NavigationRailLabelType.all,
                leading: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: CircleAvatar(child: Icon(Icons.music_note_rounded)),
                ),
                destinations: [
                  for (final (icon, label) in destinations)
                    NavigationRailDestination(
                        icon: Icon(icon), label: Text(label))
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
              if (store.desktopLyricsPanel && player.current != null)
                DesktopLyricsPanel(store, player, onCollapse: () {
                  store.desktopLyricsPanel = false;
                  store.saveSettings();
                }),
            ]),
            bottomNavigationBar: MiniPlayer(store, player, _openPlayer,
                onToggleLyrics: () {
              store.desktopLyricsPanel = !store.desktopLyricsPanel;
              store.saveSettings();
            }),
          );
        }
        return Scaffold(
          body: body,
          bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
            MiniPlayer(store, player, _openPlayer),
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
