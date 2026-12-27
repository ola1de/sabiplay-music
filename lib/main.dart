import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';
import 'migration_screen.dart';
import 'models.dart';
import 'player.dart';
import 'player_screen.dart';
import 'screens.dart';
import 'services.dart';
import 'settings_screen.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Edge-to-edge like a native Samsung/iPhone music app: content draws
  // behind transparent system bars, icons stay legible on the dark UI.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  ));
  await store.load();
  await initPlayer();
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
    } catch (_) {}
    if (Platform.isWindows) {
      try {
        await trayManager.setIcon('assets/tray_icon.ico');
        await trayManager.setToolTip('SabiPlay Music');
        await trayManager.setContextMenu(Menu(items: [
          MenuItem(key: 'play_pause', label: 'Play / Pause'),
          MenuItem(key: 'next', label: 'Next'),
          MenuItem(key: 'previous', label: 'Previous'),
          MenuItem.separator(),
          MenuItem(key: 'show', label: 'Show SabiPlay'),
          MenuItem(key: 'quit', label: 'Quit'),
        ]));
      } catch (_) {}
    }
  }
  runApp(const SabiPlayApp());
}

ThemeData sabiTheme(bool dark) {
  final scheme = ColorScheme.fromSeed(
    seedColor: kAccent,
    brightness: dark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: kAccent,
    secondary: kAccent2,
    surface: dark ? kSurface : Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? kBg : const Color(0xFFF7F5F2),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? kBg : const Color(0xFFF7F5F2),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: TextStyle(
        color: dark ? Colors.white : Colors.black,
        fontFamily: 'Roboto',
        fontSize: 19,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: dark ? kSurface : Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF101018) : Colors.white,
      indicatorColor: kAccent.withValues(alpha: 0.22),
    ),
    visualDensity:
        store.compactDensity ? VisualDensity.compact : VisualDensity.standard,
    sliderTheme: SliderThemeData(
      trackHeight: 5,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      activeTrackColor: kAccent,
      inactiveTrackColor: dark ? Colors.white24 : Colors.black12,
      thumbColor: kAccent,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle:
            const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: dark ? const Color(0xFF23232E) : const Color(0xFFEDEAE6),
      selectedColor: kAccent.withValues(alpha: 0.22),
      labelStyle:
          const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? const Color(0xFF1B1B24) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      showDragHandle: true,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      // Android predictive-back gesture (Samsung One UI feel); iOS-style
      // swipe-back elsewhere. No web-page crossfades.
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
    }),
    textTheme: const TextTheme(
      labelLarge: TextStyle(
          fontFamily: 'Roboto', fontSize: 14, fontWeight: FontWeight.w600),
      labelMedium: TextStyle(
          fontFamily: 'Roboto', fontSize: 12, fontWeight: FontWeight.w600),
      labelSmall: TextStyle(
          fontFamily: 'Roboto', fontSize: 11, fontWeight: FontWeight.w600),
      titleSmall: TextStyle(
          fontFamily: 'Roboto', fontSize: 14, fontWeight: FontWeight.w700),
      bodyLarge: TextStyle(fontFamily: 'Roboto', fontSize: 16, height: 1.45),
      bodySmall: TextStyle(fontFamily: 'Roboto', fontSize: 12, height: 1.4),
      headlineMedium: const TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
          height: 1.15),
      headlineSmall: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          height: 1.2),
      titleLarge: const TextStyle(
          fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.3),
      titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      bodyMedium: const TextStyle(fontSize: 15, height: 1.45),
    ),
  );
}

class SabiPlayApp extends StatelessWidget {
  const SabiPlayApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        title: 'SabiPlay Music',
        debugShowCheckedModeBanner: false,
        theme: sabiTheme(false),
        darkTheme: sabiTheme(true),
        themeMode: switch (store.themeMode) {
          'light' => ThemeMode.light,
          'system' => ThemeMode.system,
          _ => ThemeMode.dark,
        },
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(store.fontScale)),
          child: child!,
        ),
        home: const RootScreen(),
      ),
    );
  }
}

class RootScreen extends StatefulWidget {
  const RootScreen({super.key});
  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> with TrayListener {
  late int _tab = store.startTab.clamp(0, 3);
  bool _miniMode = false;

  @override
  void initState() {
    super.initState();
    openYouTubeTrack = (ctx, Track t) => Navigator.push(
        ctx, MaterialPageRoute(builder: (_) => YouTubeScreen(track: t)));
    openFullPlayer = (ctx) => Navigator.push(
        ctx, MaterialPageRoute(builder: (_) => const FullPlayerScreen()));
    openArtistTrack = (ctx, t) {
      if (t.artistId != null) pushArtist(ctx, t.artistId!, t.artist, null);
    };
    openAlbumTrack = (ctx, t) {
      if (t.albumId != null) {
        pushAlbum(
            ctx,
            Album(
                id: t.albumId!,
                title: t.album,
                artist: t.artist,
                artworkUrl: t.artworkUrl));
      }
    };
    openPlayerQueue = (ctx, queue, index) => Navigator.push(
        ctx,
        MaterialPageRoute(
            builder: (_) => FullPlayerScreen(queue: queue, index: index)));
    if (!kIsWeb && Platform.isWindows) trayManager.addListener(this);
    if (!kIsWeb && Platform.isAndroid) {
      const channel = MethodChannel('ng.olawande.sabiplay/widgets');
      channel.setMethodCallHandler((call) async {
        if (call.method == 'widgetAction')
          _handleWidgetAction('${call.arguments}');
      });
      channel.invokeMethod<String>('initialAction').then((action) {
        if (action != null) {
          Future.delayed(const Duration(milliseconds: 1600),
              () => _handleWidgetAction(action));
        }
      }).catchError((_) => null);
    }
  }

  void _handleWidgetAction(String action) {
    if (!mounted) return;
    switch (action) {
      case 'playpause':
        player.playing ? player.pause() : player.play();
      case 'next':
        player.next();
      case 'prev':
        player.previous();
      case 'player':
        if (player.current != null) openFullPlayer?.call(context);
      case 'search':
        setState(() => _tab = 2);
      case 'library':
        setState(() => _tab = 3);
      case 'liked':
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => TrackListScreen(
                    title: 'Liked Songs', tracks: store.liked)));
      case 'offline':
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const DownloadsScreen()));
    }
  }

  @override
  void dispose() {
    if (!kIsWeb && Platform.isWindows) trayManager.removeListener(this);
    super.dispose();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'play_pause':
        player.playing ? player.pause() : player.play();
        break;
      case 'next':
        player.next();
        break;
      case 'previous':
        player.previous();
        break;
      case 'show':
        windowManager.show();
        windowManager.focus();
        break;
      case 'quit':
        windowManager.destroy();
        break;
    }
  }

  @override
  void onTrayIconMouseDown() {
    windowManager.show();
    windowManager.focus();
  }

  Future<void> _toggleMiniMode() async {
    _miniMode = !_miniMode;
    try {
      if (_miniMode) {
        await windowManager.setSize(const Size(400, 190));
        await windowManager.setAlwaysOnTop(true);
      } else {
        await windowManager.setSize(const Size(1280, 820));
        await windowManager.setAlwaysOnTop(false);
        await windowManager.center();
      }
    } catch (_) {}
    setState(() {});
  }

  void _openMigration() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => const MigrationScreen()));
  void _openDownloads() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => const DownloadsScreen()));

  @override
  Widget build(BuildContext context) {
    // Instant start: native launch screen covers load, no fake splash delay.
    if (!store.onboarded) {
      return OnboardingScreen(onDone: () => setState(() {}));
    }
    final pages = [
      HomeScreen(
          onOpenMigration: _openMigration, onOpenDownloads: _openDownloads),
      const ExploreScreen(),
      const SearchScreen(),
      LibraryScreen(
          onOpenMigration: _openMigration, onOpenDownloads: _openDownloads),
    ];
    final wide = MediaQuery.of(context).size.width >= 900;
    final isDesktop =
        !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

    final content = Column(children: [
      Expanded(child: IndexedStack(index: _tab, children: pages)),
      const MiniPlayer(),
    ]);

    final shell = wide
        ? Row(children: [
            NavigationRail(
              selectedIndex: _tab,
              onDestinationSelected: (i) {
                HapticFeedback.selectionClick();
                setState(() => _tab = i);
              },
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: _Logo(size: 46),
              ),
              destinations: const [
                NavigationRailDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home),
                    label: Text('Home')),
                NavigationRailDestination(
                    icon: Icon(Icons.explore_outlined),
                    selectedIcon: Icon(Icons.explore),
                    label: Text('Explore')),
                NavigationRailDestination(
                    icon: Icon(Icons.search), label: Text('Search')),
                NavigationRailDestination(
                    icon: Icon(Icons.library_music_outlined),
                    selectedIcon: Icon(Icons.library_music),
                    label: Text('Library')),
              ],
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (isDesktop)
                        IconButton(
                          icon: Icon(_miniMode
                              ? Icons.fullscreen
                              : Icons.picture_in_picture_alt),
                          tooltip: _miniMode
                              ? 'Exit mini player'
                              : 'Mini player mode',
                          onPressed: _toggleMiniMode,
                        ),
                      IconButton(
                        icon: const Icon(Icons.settings_outlined),
                        tooltip: 'Settings',
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const SettingsScreen())),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: content),
          ])
        : content;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () =>
            player.playing ? player.pause() : player.play(),
        const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
            () => player.next(),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
            () => player.previous(),
        const SingleActivator(LogicalKeyboardKey.arrowUp, control: true): () =>
            player.setVolume((player.volume + 0.1).clamp(0.0, 1.0)),
        const SingleActivator(LogicalKeyboardKey.arrowDown, control: true):
            () => player.setVolume((player.volume - 0.1).clamp(0.0, 1.0)),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const Row(children: [
              _Logo(size: 32),
              SizedBox(width: 10),
              Flexible(
                child: Text('SabiPlay Music',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ]),
            actions: [
              IconButton(
                icon: store.googlePhotoUrl != null
                    ? CircleAvatar(
                        radius: 15,
                        backgroundImage: NetworkImage(store.googlePhotoUrl!))
                    : const Icon(Icons.account_circle_outlined),
                tooltip: 'Profile',
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ProfileScreen())),
              ),
              IconButton(
                icon: const Icon(Icons.settings_outlined),
                tooltip: 'Settings',
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen())),
              ),
            ],
          ),
          body: shell,
          bottomNavigationBar: wide
              ? null
              : _FloatingNav(
                  selectedIndex: _tab,
                  onSelected: (i) {
                    HapticFeedback.selectionClick();
                    setState(() => _tab = i);
                  },
                ),
        ),
      ),
    );
  }
}

/// Floating pill navigation with frosted glass (One UI reachability:
/// large targets, low on screen, thumb-friendly).
class _FloatingNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  const _FloatingNav({required this.selectedIndex, required this.onSelected});

  static const _items = [
    (Icons.home_outlined, Icons.home, 'Home'),
    (Icons.explore_outlined, Icons.explore, 'Explore'),
    (Icons.search, Icons.search, 'Search'),
    (Icons.library_music_outlined, Icons.library_music, 'Library'),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              decoration: BoxDecoration(
                color: (dark ? const Color(0xFF1B1B24) : Colors.white)
                    .withValues(alpha: 0.86),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(
                    color: dark
                        ? Colors.white12
                        : Colors.black.withValues(alpha: 0.06)),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 24,
                      offset: const Offset(0, 8)),
                ],
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < _items.length; i++)
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(26),
                        onTap: () => onSelected(i),
                        child: AnimatedContainer(
                          duration: Motion.standard,
                          curve: Motion.curve,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: selectedIndex == i
                                ? kAccent.withValues(alpha: 0.16)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(26),
                          ),
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(
                              store.navIconStyle == 'outline'
                                  ? _items[i].$1
                                  : (selectedIndex == i
                                      ? _items[i].$2
                                      : _items[i].$1),
                              size: 24,
                              color: selectedIndex == i
                                  ? kAccent
                                  : (dark ? Colors.white70 : Colors.black54),
                            ),
                            const SizedBox(height: 2),
                            Text(_items[i].$3,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: selectedIndex == i
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: selectedIndex == i
                                      ? kAccent
                                      : (dark
                                          ? Colors.white70
                                          : Colors.black54),
                                )),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  final double size;
  const _Logo({required this.size});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.3),
          color: const Color(0xFF14141B),
          border: Border.all(color: Colors.white12),
        ),
        child: Icon(Icons.graphic_eq, color: kAccent, size: size * 0.6),
      );
}
