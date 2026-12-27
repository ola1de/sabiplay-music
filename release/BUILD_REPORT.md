# SabiPlay Music — Build Report (v1.0.0)

Engineering report for the Flutter app **SabiPlay Music**
(package `ng.olawande.sabiplay`, version `1.0.0+1` in `pubspec.yaml`),
targeting Android and Windows from one codebase.

Built by Omotoso Omotayo Olawande — github.com/ola1de

This report describes what is in the code as of writing. Anything not yet
verified on a real device is called out as such — see
[Known limitations](#known-limitations) and [Verification](#verification).
Manual test steps live in [TESTING.md](TESTING.md); user-facing install and
usage instructions live in [README.md](README.md); key setup lives in
[API_CONFIG_GUIDE.md](API_CONFIG_GUIDE.md).

## Architecture

Single Flutter app, no backend of its own. State is local-first: library and
settings persist on device (JSON in the app documents folder plus
SharedPreferences). Optional sync is bring-your-own Supabase (see
`supabase/`). All third-party services are called directly from the client
with either no key or the user's own key; no keys are embedded in the build.

### `lib/` files

| File | Responsibility |
|---|---|
| `lib/main.dart` | App entry, theme, root shell (Home / Explore / Search / Library, floating pill nav on narrow screens, navigation rail on wide), splash, onboarding gate, widget-action handling, keyboard shortcuts, Windows window + system tray setup, desktop mini-player mode (400×190, always-on-top). |
| `lib/models.dart` | Core models: `Track` (sources: deezer, local, youtube, imported, audius, jamendo), `Album`, `Artist`, `RemotePlaylist`, `Playlist`, and pure `PlaylistOps` (duplicate/merge/sort/dedupe/export, unit-tested). Deezer previews are explicitly not a listening mode (`isPreview` is always false). |
| `lib/services.dart` | Catalog adapters and storage: `DeezerCatalog` (metadata/artwork/charts), `YouTubeCatalog` (Data API v3 with the user's key), `AudiusCatalog` (keyless full streams), `JamendoCatalog` (user `client_id`), `LyricsService` (LRCLIB), `MetadataService` (iTunes Search + MusicBrainz enrichment, cached), `LibraryStore` (playlists, liked, history, local files, settings, optional Supabase sync), `DownloadManager` (user-supplied authorised direct audio URLs; progress, pause/resume via HTTP Range, cancel, retry). |
| `lib/player.dart` | Playback engine: `just_audio` wrapped in `audio_service` (`SabiPlayer`) for local/downloaded/Audius/Jamendo full audio — background playback, lock-screen/notification controls, media buttons. Owns queue state, shuffle/repeat, sleep timer (presets/custom/end-of-track, final-minute fade for direct audio), dynamic accent from artwork, and syncing state to the Android home-screen widgets. YouTube tracks never enter this player. |
| `lib/player_screen.dart` | Unified full-song player screen: native audio UI for local/Audius/Jamendo tracks; official YouTube embedded player for catalog tracks (queue/seek/shuffle/repeat wired to the embed); sleep-timer sheet; queue screen; synced-lyrics screen (LRCLIB, tap-to-seek, word highlight when enhanced LRC exists, per-track ±0.1s offset); standalone YouTube screen. |
| `lib/screens.dart` | Home (hero/trending, daily mixes, playlists, new releases, artists, genres, Audius trending), Explore (moods/genres), Search, Artist/Album/RemotePlaylist pages, user playlist page (rename/describe/artwork/duplicate/merge/sort/dedupe/public/export/share/reorder), Library, Downloads/Offline (import files/folder, download-from-link, task list with pause/resume/retry/cancel). |
| `lib/settings_screen.dart` | Profile (Google sign-in state, listening stats), Settings (theme, accent/dynamic colour, app-icon switch, nav icon style, font size, compact layout, artwork style, mini-player style, lyrics options, start screen, home-section reorder/show-hide, music-source keys, account, Supabase sync, library export/import, downloads & storage, About), About screen, onboarding. |
| `lib/migration_screen.dart` | Library migration wizard: YouTube playlist (user's Data API key), Deezer playlist, Google Takeout / CSV / JSON file; matched/unmatched/duplicates review before saving. |
| `lib/matcher.dart` | Pure migration matching (title/artist normalisation and 0–1 confidence scoring, CSV and Takeout parsing), unit-tested. |
| `lib/lyrics.dart` | Pure LRC synced-lyrics parsing (multi-timestamp lines, word timings, active-line index), unit-tested. |
| `lib/queue_logic.dart` | Pure queue navigation logic (next/previous under repeat off/all/one, shuffle), unit-tested. |
| `lib/widgets.dart` | Shared UI: design/motion tokens, artwork, section headers, track tiles (incl. "Download for offline" where a track carries an authorised download URL), media cards, mini-player, shimmer skeletons, credit strip (exact credit line, animated coffee cup, tap-to-copy BTC/ETH/BNB). |

Native/platform pieces outside `lib/` (not covered in depth here): Android
home-screen widgets (`NowPlayingWidget`, `ShortcutsWidget`, `SearchWidget`)
and app-icon switching in `android/app/src/main/kotlin/ng/olawande/sabiplay/`;
Windows runner under `windows/`; Inno Setup script `installer/sabiplay.iss`;
GitHub Actions workflow `.github/workflows/build-windows.yml`.

### Key dependencies

`just_audio` + `audio_service` (native playback/background),
`youtube_player_iframe` (official YouTube embed), `google_sign_in`,
`file_picker`, `share_plus`, `url_launcher`, `http`, `shared_preferences`,
`path_provider`, `window_manager` + `tray_manager` (Windows desktop).

## Legal model

The app is designed to stay inside each service's rules. In plain terms:

- **No ripping, no ad-blocking, no DRM bypass.** There is no yt-dlp-style
  extraction, no stream saving, and no attempt to remove or skip ads.
- **YouTube** full songs play **only** through YouTube's official embedded
  player, which stays visible in the app. YouTube's own ads may show inside
  it. There is **no background playback and no downloading** for YouTube
  tracks, and the UI says so.
- **YouTube Data API v3 / Google OAuth** are used only with the user's own
  API key / OAuth clients (see API_CONFIG_GUIDE.md). The app ships with no
  keys embedded. OAuth does not grant YouTube Music library access, and the
  app does not pretend otherwise.
- **Deezer** public API is used for **metadata, artwork, search and charts
  only**. There is no 30-second preview listening mode; tapping a catalog
  song plays the full song via the routes above, not a Deezer preview.
- **Audius** provides keyless full-song streams via its public API; these
  play through the native player (background/lock-screen allowed).
- **Jamendo** provides full streams using the user's own free `client_id`.
  A track is downloadable in-app only where Jamendo marks it
  `audiodownload_allowed`.
- **LRCLIB** provides synced/plain lyrics. Lyrics are real timestamped data
  or clearly unsynchronised — never faked timings.
- **iTunes Search** and **MusicBrainz** are used only for metadata
  enrichment (artwork, album, genre, year, ISRC), cached on device.
- **Downloads** are limited to the user's own imported files, direct links
  to audio the user owns or is authorised to download, and Jamendo tracks
  marked download-allowed. The download manager never downloads YouTube or
  Deezer catalog streams.
- **No ads are inserted by the app**, and there is no SabiPlay backend or
  tracking server. Optional sync lives in the user's own Supabase project.
- **Spotify is not included** in v1 and no Spotify API, branding or content
  is used.

## Feature checklist

Implemented in code (device verification status: see Verification):

- [x] Home with trending hero, continue listening, daily mixes (generated
      on device), playlists, trending/new releases, popular artists, genres,
      Audius trending; sections reorderable and hideable.
- [x] Explore (moods/genres) and Search across catalog sources.
- [x] Full-song playback: catalog songs via official YouTube embed (with
      API key for exact matching), Audius keyless full streams, Jamendo full
      streams with user `client_id`, local/downloaded files offline.
- [x] Native playback with background play, lock-screen/notification
      controls and media buttons for direct-audio tracks.
- [x] Queue, shuffle, repeat off/all/one, seek, mini-player.
- [x] Synced lyrics (LRCLIB) with tap-to-seek, word highlight when data
      exists, per-track sync offset, adjustable lyrics font/highlight.
- [x] Automatic metadata enrichment (iTunes Search + MusicBrainz).
- [x] Playlists: create, reorder, rename, description, cover art, duplicate,
      merge, sort, dedupe, public/private flag, export JSON/CSV, share.
- [x] Liked songs, listening history, play counts, profile stats.
- [x] Library migration: YouTube playlist (user key), Deezer playlist,
      Google Takeout / CSV / JSON, with matched/unmatched/duplicate review.
- [x] Downloads/Offline: import audio files, import folder (recursive),
      download from authorised direct URL with progress/pause/resume/
      cancel/retry, Wi-Fi-only option, storage usage display.
- [x] Sleep timer: 5/10/15/30/45/60-minute presets, custom 1–120 minutes,
      end-of-track, pause-vs-stop, extend +10, cancel, final-minute fade
      for direct audio, pause-at-expiry for YouTube embeds.
- [x] Customization: theme (dark/light/system), accent colour + custom
      colour, dynamic colour from artwork, Android app-icon variants,
      nav icon style, font size, compact layout, artwork style, mini-player
      style, lyrics options, start screen, home sections.
- [x] Android home-screen widgets: Now Playing, Shortcuts, Search.
- [x] Google sign-in (profile name/email/avatar) — needs OAuth clients,
      see limitations.
- [x] Optional Supabase sync (user's own project) and library
      export/import file.
- [x] Windows: side-rail layout, always-on-top desktop mini-player, system
      tray controls, keyboard shortcuts; portable zip + Inno Setup
      installer produced by GitHub Actions.
- [x] Credit strip with exact credit line and tap-to-copy BTC/ETH/BNB.

## Known limitations

Honest list — these are real gaps, not fine print:

- **Crossfade, equalizer and loudness normalization are omitted, not
  faked.** There are no placeholder toggles pretending to work; the features
  simply are not in v1. (The animated bars in the UI are a playing
  indicator, not an equalizer.)
- **Google sign-in is not fully wired yet.** It needs an **Android OAuth
  client** created with the release signing SHA-1, and a **desktop OAuth
  client** for Windows. The Google Cloud project, API key and consent screen
  already exist (see API_CONFIG_GUIDE.md); until the clients are created,
  sign-in will report that it is not configured, and the app works fully
  without it. On Windows the current code path also tells the user an OAuth
  client is needed for the platform.
- **Settings search is not implemented.** Settings is a single scrollable
  list with section headers; there is no search box filtering it.
- **Windows exe only via CI.** No Windows binary exists in this repo and
  none can be compiled on the Linux development VM. `.github/workflows/
  build-windows.yml` builds the portable zip (always) and the Inno Setup
  installer from `installer/sabiplay.iss` (best-effort) on a Windows runner.
  The installer is not code-signed, so SmartScreen may warn.
- **Windows 11 Widgets board is not supported in v1.** It requires MSIX
  packaging plus a COM widget provider. Android home-screen widgets exist;
  on Windows the equivalents are the always-on-top mini-player and tray
  controls.
- **YouTube exact matching needs the user's API key.** YouTube removed
  search-by-query from the embedded player, so without a Data API key the
  app cannot reliably resolve a catalog song to the exact YouTube video;
  it shows setup guidance instead of playing a preview or guessing. Audius
  and downloads work keyless regardless.
- **Widget play/pause opens the app.** Tapping playback controls on the
  Android Now Playing widget launches/foregrounds SabiPlay to apply the
  action (next/previous likewise route through the app). It is not a silent
  background control in v1.
- **No emulator or physical-device test has been run yet.** The first real
  test is on the user's Samsung Galaxy A56, following TESTING.md. Until
  then, on-device behaviour (widgets, icon switching, lock-screen controls,
  background playback, sideload install) is implemented but unverified.
- **YouTube playback constraints are inherent**: visible player, YouTube
  ads may show, no background play, no downloads, and availability depends
  on the video being embeddable in the user's region.
- **Quota**: YouTube search/matching uses the user's own free Data API
  quota (10,000 units/day; a search costs 100). Hitting the quota pauses
  YouTube matching until reset; other sources keep working.

## Verification

> Numbers below are placeholders to be filled from the actual verification
> run. Do not ship this report with placeholders still in place.

- `flutter analyze`: no errors/warnings; 21 info-level issues (deprecated imports/APIs) — 2026-12-27, local + CI
- Unit tests (`flutter test`): 14/14 passed — 2026-12-27, local + CI
- Release APK file name: SabiPlayMusic-v1.0.0.apk (built by GitHub Actions run 52179086422, re-signed locally with the release keystore; CI has no keystore secrets so its artifact is debug-signed)
- Release APK size (bytes): 65,355,439 (universal APK, all ABIs)
- Release APK SHA-256: 3aece56db1019f731fca29f7151f8a3712a9cf8248c559cd95799e4740dbd18a
- Release signing certificate SHA-1 (for the Android OAuth client, package ng.olawande.sabiplay): 08:83:34:64:A0:ED:32:44:FB:4F:81:4F:24:89:FE:C6:95:99:C7:B7
- Windows CI run: https://github.com/ola1de/sabiplay-music/actions/runs/52179091145 (success) — SabiPlayMusic-Windows-v1.0.0.zip (13,353,095 bytes, SHA-256 ef553a43ba79a5c8847a1a76659464d1ebd566d444a59ea246db05703c9ca2b3), SabiPlayMusic-Windows-Setup-v1.0.0.exe (11,341,904 bytes, SHA-256 12fbdfeb6c8bb8d5e7b1fd70019fa56a52c576991d940eb0562b34f8dcdd798f). Android CI run: https://github.com/ola1de/sabiplay-music/actions/runs/52179086422 (success, 7m15s). Repo made public 2026-12-27 by user decision after private-repo Actions billing block.
- Device test (Samsung Galaxy A56, per TESTING.md): NOT YET DONE — first install/test on the user device is the next step

## v1.0.1 (2026-12-27) — native feel + direct Google login + guest mode
User on-device feedback: "looks like a website, not an app", artist albums
should come first, wants direct login (no API-key paste), and full guest
mode without login.
- No blank white YouTube webview: embed mounts only with a real video ID,
  dark/rounded/integrated; otherwise native artwork player + gentle
  "Sign in with Google to play full songs" card (guest songs still play).
- Edge-to-edge, dark native launch screen (no white flash), predictive
  back, instant startup (no fake splash), haptics, mini-player swipe
  next/prev, skeleton loading, Deezer response cache, artwork decoded at
  display size, futures cached per screen (no refetch-on-rebuild),
  working retry buttons everywhere.
- Artist page: Albums first, then Top songs.
- Direct Google login is primary: OAuth youtube.readonly access token
  (Bearer) powers YouTube search/matching/my playlists/Liked Music import;
  silent token refresh + 401 retry; profile avatar/name/email; sign-out
  clears token. API key demoted to optional Settings fallback.
- Guest mode complete: home/explore/search, Audius/Jamendo/local full
  playback, MusicBrainz YouTube-link matching where available, lyrics,
  playlists/liked/history/downloads/widgets/customization/sleep timer.
- Android OAuth client verified config: package ng.olawande.sabiplay,
  release SHA-1 08:83:34:64:A0:ED:32:44:FB:4F:81:4F:24:89:FE:C6:95:99:C7:B7,
  project sabiplay-music. No serverClientId needed for Android client
  sign-in + client-side API token; only needed if a backend must verify
  ID tokens (web/desktop OAuth client in same project).
- Tests: 19/19 (incl. guest/login catalog tests). Analyze: no errors.

### Declutter redesign + ad-free priority + GPL-3.0 (2026-12-27, user verdict round)
- Player decluttered to one job: artwork hero, title/artist, seek, controls,
  like, lyrics/queue icons. Credits & details moved to a bottom sheet (tap
  title or overflow menu), sleep timer and volume/speed into overflow menu /
  sheets, disclaimer paragraph removed (small source label only).
- YouTube embed is now a compact rounded “Video • YouTube • ads may show”
  card under the controls with a thumbnail tap-to-play overlay; the official
  player mounts only after tap and stays visible while playing. No giant
  embed dominating first view, no white box.
- “Prefer ad-free sources” toggle (Settings → Playback, default ON):
  downloads/local, Audius, Jamendo and Internet Archive direct audio are
  matched before any YouTube fallback. Tracks are labelled before play
  (“Audius • ad-free”, “YouTube • ads may show”). SabiPlay inserts zero ads;
  YouTube embed ads are not blocked (Premium accounts play embed ad-free).
- Internet Archive added as an ad-free direct source (search filter +
  matching). Search filters now include Archive.
- Home chip pile-up removed; genres are one horizontal row. Library gained
  Namida-style sub-pages: Playlists / Albums / Artists / Songs / Downloads /
  History. Persistent queue restored on relaunch.
- UX flows: swipe artwork next/prev, swipe player down to close, mini-player
  swipe up to expand / down to dismiss / sideways next-prev, queue swipe-to-
  remove with Undo, drag reorder, long-press track menus everywhere,
  go-to-artist/album from player and track menus, search-as-you-type filters.
- Open-source patterns adopted (original Flutter reimplementation):
  Metrolist organised native UX + guest-first, Namida Library sub-pages +
  persistent queue, Spotube source-priority, Auxio restraint. No GPL code
  copied; no InnerTube/extraction/ad-blocking.
- License: GPL-3.0 adopted (LICENSE + README + NOTICE attribution).
- Tests: 21/21 passed. Analyze: info-level only.
- Previews re-rendered locally; artwork renders black in the golden-test
  environment, so degraded previews were NOT committed — committed previews
  remain the previous artwork-correct renders. On-device verdict still needed.

### v1.0.1 final artifacts (code commit cebbee5)
- CI: Android run 52183224986 success; Windows run 52183224786 success.
- APK re-signed locally with the same release keystore as v1.0.0
  (signer CN=Omotoso Omotayo Olawande, SHA-1
  08:83:34:64:A0:ED:32:44:FB:4F:81:4F:24:89:FE:C6:95:99:C7:B7),
  package ng.olawande.sabiplay, versionName 1.0.1, versionCode 2 —
  installs over v1.0.0 keeping data.
  - SabiPlayMusic-v1.0.1.apk — 65,580,719 bytes — SHA-256
    74798aa79fb89f39316024526e0008022860f27cecf57b7647fd8127e1473bbd
  - SabiPlayMusic-Windows-Setup-v1.0.1.exe — 11,376,992 bytes — SHA-256
    6b07bd9f98b26a79501d1161422ac63ed1fbca2cc28a19eda954c27c07ca1435
  - SabiPlayMusic-Windows-v1.0.1.zip — 13,394,582 bytes — SHA-256
    54007962ec43442c111b7f36b3823b453f9d7e5ce6f5e5c7633fffb762525f7f
- Not on-device verified by Muse; Galaxy A56 re-test required.

## v1.0.2 (2026-12-28) — urgent fixes after user verdict "Worst" on v1.0.1
- Google sign-in fixed: Web OAuth client ID embedded as serverClientId
  (public identifier, lib/auth_config.dart); friendly error messages only,
  raw exceptions never shown; dark premium toast styling.
- Player header: short source label ("YouTube" / "Audius • ad-free" /
  album), no truncation.
- Song/Video toggle (YouTube Music style): Song view = artwork only, no
  video card; Video view = official embed visible while playing; main
  play in Song view switches to Video; switching back pauses (never
  hidden playback); queue advance from Video view stays in Video.
- Profile recap compact 3-column stats, no empty brown blocks.
- Audius deepened: genre shelves (Home chips + Explore), trending
  playlists, verified-artist badges, streamable/opt-out filter.
- Jamendo: attribution + licence in player details, client_id helper
  text (free, non-commercial tier noted).
- Internet Archive: CC/public-domain licence-filtered results only.
- Audiomack provider slot (inert until Audiomack grants consumer keys).
- Tests 29/29 passed; analyze info-level only.
- CI: Android run 52185252580 success, Windows run 52185252509 success
  (commit 4c2fbf3). APK re-signed locally with release keystore,
  signer CN=Omotoso Omotayo Olawande, SHA-1
  08:83:34:64:A0:ED:32:44:FB:4F:81:4F:24:89:FE:C6:95:99:C7:B7,
  package ng.olawande.sabiplay, versionName 1.0.2, versionCode 3.
  - SabiPlayMusic-v1.0.2.apk — 65,597,103 bytes — SHA-256
    306a61970fc49709df62887c20469da127325469c41ae9e5624a3e06cc85c30f
  - SabiPlayMusic-Windows-Setup-v1.0.2.exe — 11,384,750 bytes — SHA-256
    900365d81dc506b7201a0bb50f525ba214a8123bfd491f4f085941af30d325a7
  - SabiPlayMusic-Windows-v1.0.2.zip — 13,409,909 bytes — SHA-256
    d2fc1e514de0184e5ebf45aaa7a3f1cced1098ed99e85dd8ee84dfd2e76acd8b
- Not on-device verified; Galaxy A56 re-test is the verdict step
  (Google sign-in first).
