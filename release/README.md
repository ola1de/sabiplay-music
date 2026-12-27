# SabiPlay Music

Built by Omotoso Omotayo Olawande — github.com/ola1de

SabiPlay Music is a free music app for Android and Windows. There is no
subscription, and **the app itself inserts no ads**. Tap a song and the full
track plays in the app — SabiPlay is built around full songs, not short
previews.

How full songs play, honestly:

- **Catalog songs** (found through search, charts and browsing) play in full
  through **YouTube's official embedded player**, visible inside the app.
  YouTube's own ads may show inside that player, because it is YouTube's
  player. SabiPlay does not block ads, rip audio, or bypass any restriction.
  YouTube tracks therefore have **no background playback and cannot be
  downloaded** — those are YouTube's rules, and the app follows them.
- **Audius songs** stream in full with no key and no setup, and can play in
  the background with lock-screen controls.
- **Jamendo songs** stream in full once you add your own free Jamendo
  `client_id` in Settings (optional).
- **Your own music files** — imported or downloaded from a direct link to
  audio you own or are authorised to download — play in full, offline, in the
  background, with lock-screen controls.

Deezer is used only for discovery: search, charts, artwork and song details.
There is no 30-second preview listening mode.

Synced lyrics come from LRCLIB where available. Artwork and song details are
filled in automatically (iTunes Search and MusicBrainz), so you should not
need to type metadata by hand.

## Install on Android (APK)

SabiPlay is distributed as an APK file you install directly (sideloading);
it is not on the Play Store.

1. Copy the SabiPlay APK to your phone (for example by USB, Bluetooth, or a
   download link you trust), or download it on the phone itself.
2. Open the APK file from your Files app or the download notification.
3. Android will warn that the file comes from outside the Play Store. If
   asked, allow **"Install unknown apps"** for the app you opened the APK
   from (Files, Chrome, etc.): Settings → Apps → that app → Install unknown
   apps → Allow. This is the normal step for any sideloaded APK.
4. Tap **Install**, then **Open**.
5. To update later, install the newer APK over the old one — your library
   and settings stay. (Updates must be signed with the same key; if Android
   refuses an update, do not uninstall first unless you are sure, because
   uninstalling deletes the app's on-device library.)

First test device for this release is a Samsung Galaxy A56. If something
looks wrong on your phone, note what you tapped and what happened.

## First run

1. Swipe through the short welcome screens and tap **Start listening — free**.
   Signing in with Google is optional and can be skipped; everything works
   without it.
2. Optional but recommended: sign in with Google for exact song
   matching. Go to **Settings → Music sources (optional keys)**, paste the
   key into **YouTube Data API key**, and tap **Save keys**. See
   [API_CONFIG_GUIDE.md](API_CONFIG_GUIDE.md) for where the key lives in
   Google Cloud Console. Without a key, Audius songs and your downloads
   still play in full, and catalog browsing still works — but tapping a
   catalog song may not be able to find the exact matching YouTube video,
   because YouTube removed search-by-query from its embedded player. The key
   is what lets the app match the exact song.
3. Try it: tap a trending song on Home, open the lyrics, like a song, and
   make a playlist. Then import some of your own files under
   **Library → Downloads / Offline** for true offline listening.

No key is ever embedded in the app. Any key you paste stays on your device.

## Android home-screen widgets

SabiPlay has three home-screen widgets:

- **SabiPlay Now Playing** — artwork, title/artist, and playback controls.
- **SabiPlay Shortcuts** — quick shortcuts to Liked Songs, Playlists and
  Offline.
- **SabiPlay Search** — tap to jump straight into search.

To add one:

1. Long-press an empty area of your home screen.
2. Tap **Widgets**.
3. Find **SabiPlay** in the list and expand it.
4. Long-press the widget you want (Now Playing / Shortcuts / Search), drag
   it onto the home screen, and release. Resize it if your launcher offers
   handles.

Honest note: tapping play/pause (or next/previous) on the Now Playing widget
opens the app to apply the action. That is how v1 works; it is not a silent
background control.

## Windows

There is **no Windows .exe inside this repo**, and none should be expected
there: the app was developed on Linux, and Windows builds must be compiled on
Windows. The Windows version is built by GitHub Actions instead:

- Workflow: `.github/workflows/build-windows.yml` — run it manually
  (Actions → Build Windows → Run workflow) or by pushing to `main`. It
  produces a portable zip, **SabiPlayMusic-windows.zip**, and, best-effort,
  an Inno Setup installer, **SabiPlayMusic-Setup.exe**, built from
  `installer/sabiplay.iss`.
- To use the zip: download it from the workflow run's artifacts, unzip it
  anywhere, and run `sabiplay_music.exe` from the unzipped folder. Keep the
  DLLs and `data` folder next to the exe.
- To use the installer: run `SabiPlayMusic-Setup.exe` and follow the wizard.
  It installs per-user by default, so it should not need admin rights.
  Windows SmartScreen may warn because the installer is not code-signed;
  choose "More info → Run anyway" only if you got the file from a build you
  trust.

On Windows you also get:

- A **desktop mini-player**: use the mini-player button in the side rail to
  shrink SabiPlay to a small always-on-top window; tap it again to return to
  the full window.
- **System tray controls**: right-click the SabiPlay tray icon for
  Play/Pause, Next, Previous, Show SabiPlay and Quit. Clicking the tray icon
  brings the window back.
- Keyboard shortcuts in the app window: Space for play/pause, Ctrl+←/→ for
  previous/next, Ctrl+↑/↓ for volume.

Honest note about Windows 11 widgets: the Windows 11 Widgets board is a
different system from Android widgets. Putting SabiPlay on that board needs
MSIX packaging plus a COM widget provider, which is **not in v1**. The
mini-player and tray controls above are the v1 desktop extras.

## Sleep timer

Open a song, then tap **Sleep timer** in the player:

- Presets: 5, 10, 15, 30, 45 or 60 minutes, or drag the custom slider
  (1–120 minutes) and tap **Set**.
- **End of track**: music pauses (or stops) when the current track finishes.
- Choose **Stop playback (instead of pause)** if you want playback to stop
  fully rather than pause.
- For direct audio (Audius, Jamendo, your files) the volume fades out gently
  over the final minute. A YouTube embed pauses at expiry instead — the app
  cannot fade YouTube's player volume for you.
- While a timer is running you can **Extend +10 min** or **Cancel timer**.
  The remaining time shows in the player and the mini-player.

## Make it yours (customization)

Under **Settings** you can change, among other things:

- Theme: Dark / Light / System.
- Accent colour (preset colours or a custom colour), or **Dynamic colour
  from artwork** so the accent follows the current song cover.
- App icon on Android (coral, teal, gold, violet, light) — check your home
  screen after switching.
- Navigation icon style, font size, compact layout, player artwork style
  (rounded / circle / square), mini-player style (glass / solid).
- Lyrics font size and whether the current line uses the accent colour.
- Start screen (Home / Explore / Search / Library).
- Home sections: drag to reorder them, toggle each one to show or hide it.

Your choices are saved on the device and should still be there after you
close and reopen the app.

## Offline downloads — the rules

Downloaded means truly offline: no internet needed. But only some music can
be downloaded, and the app is strict about this:

- **You can** import audio files and folders you own, and download from a
  direct link to an audio file you own or are authorised to download
  (MP3/M4A/FLAC…). Downloads show progress and can be paused, resumed,
  cancelled and retried. Turn on **Wi-Fi only downloads** in Settings if you
  do not want downloads using mobile data.
- **You can** download a Jamendo track where Jamendo itself marks that track
  as download-allowed ("Download for offline" on the song).
- **You cannot** download YouTube or Deezer catalog streams. SabiPlay does
  not rip, extract or save those streams, by design. Catalog songs need
  internet and play in the app; that is the deal that keeps the app legal
  and free.

Storage used by offline music is shown in Settings and on the
Downloads / Offline screen.

## Playlists and bringing your library with you

- Create playlists, reorder songs by dragging, rename, add a description and
  cover art, duplicate, merge, sort, remove duplicates, and export/share as
  JSON or CSV.
- **Import / migrate library** (from Home or Library) brings playlists in
  from a YouTube playlist link (needs your API key), a Deezer playlist link
  (no key), or a Google Takeout / CSV / JSON file read on your device. You
  review matched, unmatched and duplicate songs before anything is saved —
  nothing is silently dropped.
- Optional sync between Android and Windows uses your own free Supabase
  project; there is no SabiPlay server. See
  [API_CONFIG_GUIDE.md](API_CONFIG_GUIDE.md). A library export/import file
  also works with no backend at all.

## Credit

Built by Omotoso Omotayo Olawande — github.com/ola1de

If you enjoy the app, the About/Settings screen has a coffee strip with
tap-to-copy BTC, ETH and BNB addresses. See [CREDITS.txt](CREDITS.txt) for
the full credits and service attributions.

SabiPlay Music is an independent app. It is not affiliated with, endorsed
by, or sponsored by YouTube, Google, Deezer, Audius, Jamendo, LRCLIB, Apple
or MusicBrainz. The app inserts no ads; ads you may see inside YouTube's
embedded player are YouTube's.


## License

SabiPlay Music is licensed under GPL-3.0. See `LICENSE` and `NOTICE` in the
source repository for the full license and open-source pattern attribution.
