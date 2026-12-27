# SabiPlay Music — Manual Test Plan

First real-device test: **Samsung Galaxy A56** (Android), plus a Windows PC
for the desktop build. No emulator/device pass has been done before this, so
treat every item as unverified until ticked here.

How to use this plan:

- Work top to bottom; later sections assume earlier ones passed.
- For each item, mark pass/fail and note exactly what you tapped, what you
  expected, and what actually happened (a screenshot or screen recording
  helps more than a description).
- Note the APK file name/size and whether a YouTube API key was saved in
  Settings during each playback test — results differ with and without it.
- Keep the phone on Wi-Fi for the first pass; repeat key playback/download
  items on mobile data afterwards if you want.

Record at the top before starting:

- [ ] APK file name / version:
- [ ] Date and tester:
- [ ] Phone / Android version (Galaxy A56):
- [ ] Windows version (for the Windows section):

## 1. Install (Android)

- [ ] Copy the APK to the Galaxy A56 and open it from Files.
- [ ] If prompted, allow "Install unknown apps" for Files; install completes
      without errors.
- [ ] App icon appears on the home screen / app drawer with the SabiPlay
      name; tapping it launches the app (splash, then onboarding on first
      run).
- [ ] Reinstall the same APK over the top: Android offers Update, and the
      app still launches afterwards.
- [ ] Check Settings → Apps → SabiPlay Music shows the expected version.

## 2. Onboarding

- [ ] First launch shows the 3 welcome pages; Continue advances, dots track
      the page, last page button reads "Start listening — free".
- [ ] Finishing onboarding lands on Home (or the chosen start screen).
- [ ] Kill and reopen the app: onboarding does **not** show again.
- [ ] (Optional path) "Sign in with Google (optional)" on onboarding either
      signs in or shows the honest "not configured yet" message — it must
      not crash or block entry. Note: sign-in is expected to fail until the
      Android OAuth client exists (see API_CONFIG_GUIDE.md).

## 3. Home and hero

- [ ] Home loads without a key: hero shows the #1 trending song with artwork
      and a "Play full song" action.
- [ ] Sections render with real data: Trending now, New releases, Popular
      artists, Browse by genre, Audius trending (exact set depends on home
      section settings and network).
- [ ] Quick actions work: Liked Songs, Offline, Import my library, History.
- [ ] Pull/refresh or revisit Home after liking/playing songs: Continue
      listening and Daily Mixes appear once there is history/likes.
- [ ] With airplane mode on, Home shows a clear error/empty state with a
      retry option — no infinite spinner, no crash. Turn airplane mode off
      and retry successfully.
- [ ] Bottom navigation (Home / Explore / Search / Library) switches tabs;
      mini-player stays visible above it once something has played.

## 4. Tap a catalog song — without API key

Precondition: Settings → Music sources has **no** YouTube API key saved
(clear it first if needed, then restart the app).

- [ ] Tap a trending/catalog song on Home. Expected: the player explains
      that exact YouTube matching needs the free API key (one-tap setup
      guidance), **not** a 30-second preview and not a wrong/guessed song.
- [ ] Browsing, search results, artwork, charts and lyrics still work
      without the key.
- [ ] Audius songs (Home Audius section / search) play in full with no key
      (see section 6).

## 5. Tap a catalog song — with API key

Precondition: paste the YouTube Data API key (Google Cloud project
`sabiplay-music`, key ending `…dPrY`) into Settings → Music sources →
YouTube Data API key, tap Save keys. Never share the key in test notes or
screenshots.

- [ ] Tap the same catalog song: the **full song** plays in the official
      YouTube embedded player, visible in the app, and it is the correct
      song/artist (exact match, not a cover or unrelated video).
- [ ] Player controls work with the embed: play/pause, seek, next/previous
      in queue, shuffle, repeat.
- [ ] The player clearly states YouTube ads may show and background
      play/downloads are unavailable for YouTube tracks. If a YouTube ad
      appears, it plays in the embed (app does not block it).
- [ ] Leave the player screen / switch apps / lock the phone during a
      YouTube track: playback does **not** continue in the background
      (expected), and returning to the app does not crash.
- [ ] Try 3–5 different catalog songs, including one Nigerian/Afrobeats
      track and one older song; note any wrong matches by title/artist.
- [ ] Search for a song and tap the result: same full-song behaviour.
- [ ] Remove the key, restart, and confirm behaviour returns to section 4.

## 6. Audius playback, background and lock screen

- [ ] Play an Audius track: full song streams through the native player
      (artwork, seek bar, duration all sane).
- [ ] Press Home: music keeps playing; a media notification shows artwork,
      title/artist and working play/pause + next/previous.
- [ ] Lock the phone: lock-screen controls appear and work (play/pause,
      next/previous, seek if offered).
- [ ] Pause from the notification/lock screen, then resume from the app
      mini-player; state stays in sync everywhere.
- [ ] If Bluetooth earbuds/speaker are available: play/pause and skip from
      the accessory work; disconnecting pauses or behaves sanely.
- [ ] Queue behaviour: play from a list, let a track finish — next track
      starts; repeat one replays; repeat all wraps; repeat off stops at the
      end; shuffle does not immediately repeat the current song.
- [ ] Incoming interruption (call or another app's audio): playback pauses
      or ducks and recovers sensibly afterwards.

## 7. Lyrics sync and offset

- [ ] Open lyrics for a well-known song with LRCLIB data: lines highlight in
      time with the music, the current line is emphasised, and the view
      auto-scrolls keeping the current line centred.
- [ ] Tap a lyric line: playback seeks to that line.
- [ ] Use the offset controls (−0.1s / +0.1s): the displayed offset changes,
      highlighting shifts accordingly, and the offset is remembered for that
      track after leaving and reopening lyrics (and after app restart).
- [ ] A song with only plain lyrics shows them labelled unsynchronised; a
      song with no lyrics (or an instrumental) shows an honest empty state —
      no fake timings.
- [ ] Lyrics font size and accent-highlight settings visibly apply.

## 8. Sleep timer

Use a direct-audio track (Audius or imported file) unless stated otherwise.

- [ ] Open Sleep timer in the player: presets 5/10/15/30/45/60 min, End of
      track, custom slider (1–120 min), and Stop-vs-pause toggle are all
      present.
- [ ] Set a short custom timer (e.g. 1 min): countdown shows in the player
      and mini-player; volume fades over the final minute; playback pauses
      at zero and volume is restored for the next play.
- [ ] Repeat with "Stop playback" on: playback stops instead of pausing.
- [ ] End of track: set it mid-song; music pauses/stops when the track ends
      and does not roll into the next queue item.
- [ ] Extend +10 min adds ten minutes to a running timer; Cancel timer
      clears it and playback continues normally.
- [ ] With a YouTube embed playing, set a 1-minute timer: the embed pauses
      at expiry (no fade expected for YouTube).

## 9. Downloads and offline

- [ ] Library → Downloads / Offline opens; the screen explains what can and
      cannot be downloaded (YouTube/Deezer streams cannot).
- [ ] **Import audio files**: pick 2–3 MP3/M4A files from the phone; they
      appear in the offline library with sensible title/artist, and play in
      full.
- [ ] **Import folder**: pick a folder containing audio (including a
      subfolder); count imported matches the audio files present; non-audio
      files are ignored.
- [ ] Airplane mode: imported/downloaded songs still play in full, in the
      background and from the lock screen ("Play all offline" works).
- [ ] **Download from a link**: paste a direct link to an audio file you own
      or are authorised to download; progress shows, then the track appears
      in the offline library and plays offline.
- [ ] During a larger URL download: **Pause** halts progress, **Resume**
      continues (ideally without restarting from 0%), **Cancel** removes the
      task; a deliberately bad URL fails with a clear error and **Retry** is
      offered.
- [ ] Wi-Fi only downloads ON, Wi-Fi off: a new download is blocked/queued
      with a clear message; turning Wi-Fi back on lets it proceed. Turn the
      setting back off afterwards if desired.
- [ ] Storage used figure updates after imports/downloads and after removing
      a song from the offline library.
- [ ] Jamendo (only if a client_id is saved): a track Jamendo marks
      download-allowed offers "Download for offline" and downloads; tracks
      without that mark do not offer it.
- [ ] Playlist download report: open a playlist containing a mix of catalog,
      Audius/Jamendo and local tracks and check what the app reports/offers
      for making it offline — which tracks can be downloaded, which cannot
      and why. Expected: catalog/YouTube tracks are never silently
      "downloaded"; anything unavailable is reported honestly. (If no
      playlist-level download/report action exists in this build, record
      that as a finding rather than a pass.)
- [ ] Confirm there is **no** download button that saves a YouTube or Deezer
      stream anywhere (player, track menus, playlist).

## 10. Google profile

Note: full sign-in needs the Android OAuth client (release SHA-1) — see
API_CONFIG_GUIDE.md. Test both states and record which applied.

- [ ] Before OAuth setup: tapping Sign in with Google shows the honest
      "not configured yet" guidance; the app remains fully usable signed
      out; Profile shows "Not signed in — everything still works, free."
- [ ] After OAuth setup: sign in with the test account
      (`omotayo.olawande@gmail.com` while consent is in Testing); Profile
      and Settings show the correct name, email and avatar; the app-bar
      avatar updates.
- [ ] Switch account and Sign out both work; after sign-out the profile
      returns to the signed-out state and the library is untouched.
- [ ] Signing in does **not** claim to import a YouTube Music library,
      liked songs or Premium features anywhere in the UI.

## 11. Customization

In Settings, change each item and confirm it applies immediately (or after
the stated step):

- [ ] Theme Dark / Light / System.
- [ ] Accent colour presets and a custom colour; buttons/highlights follow.
- [ ] Dynamic colour from artwork: play songs with different covers; accent
      follows the artwork; turning it off returns to the chosen accent.
- [ ] App icon (Android): switch between coral/teal/gold/violet/light;
      home-screen and app-drawer icons actually change; the app still
      launches from the new icon and widgets still work.
- [ ] Navigation icon style (rounded/outline/filled), font size slider,
      compact layout, player artwork style (rounded/circle/square),
      mini-player style (glass/solid).
- [ ] Start screen: set to Library (or Search), force-stop and relaunch —
      app opens on that tab. Set it back to Home afterwards.
- [ ] Home sections: drag to reorder two sections and hide one; Home
      reflects the new order and the hidden section is gone; unhide it.

## 12. Widgets (Android)

- [ ] Long-press home screen → Widgets → SabiPlay: all three widgets are
      listed (Now Playing, Shortcuts, Search) with descriptions.
- [ ] Add **Now Playing**: shows current/last track artwork, title and
      artist; after playing a different song in the app, the widget updates.
- [ ] Widget play/pause, next and previous work. Expected v1 behaviour:
      tapping a control opens the app to apply the action — record whether
      that is what happens and whether the action itself applied correctly.
- [ ] Tapping the widget body/artwork opens the app (player if a track is
      loaded).
- [ ] Add **Shortcuts**: Liked Songs, Playlists and Offline shortcuts each
      open the app at the right place.
- [ ] Add **Search**: tapping it opens the app on the Search tab.
- [ ] Resize each widget if the launcher allows; layout stays readable, no
      clipped controls.
- [ ] Remove and re-add a widget; remove all widgets — app still works.
- [ ] Restart the phone: widgets reappear and still respond.

## 13. Migration import

- [ ] Library/Home → Import / migrate library opens the wizard with clear
      explanations (no promise of private YouTube Music access).
- [ ] Deezer playlist link/ID (no key): imports and shows the review step.
- [ ] YouTube playlist link **without** API key: clear message to add the
      key first. **With** key: playlist fetches and matching runs with
      progress.
- [ ] File import: a small CSV (`title,artist` columns) and/or a Google
      Takeout export file is read on-device; matching runs.
- [ ] Review step shows matched / unmatched / duplicates counts; unmatched
      songs are listed, not silently dropped; selection can be adjusted.
- [ ] Save as playlist: the playlist appears in Library with the selected
      songs, artwork and metadata; tapping a song plays the full track
      (subject to the API-key rule in sections 4–5).
- [ ] Start over returns to the first step without saving anything.

## 14. Persistence after restart

- [ ] Set a distinctive combination: accent colour, dynamic colour off/on,
      app icon variant, font size, home-section order + one hidden section,
      start screen, lyrics offset on one track, Wi-Fi-only downloads,
      liked songs, a playlist, history.
- [ ] Force-stop the app (Settings → Apps → SabiPlay Music → Force stop)
      and relaunch: every choice above is still in effect; library,
      playlists, likes, history and offline songs are intact; onboarding
      does not reappear.
- [ ] Restart the phone and repeat the check, including widgets.
- [ ] Saved keys (YouTube/Jamendo/Supabase if set) survive restart and are
      not shown in plain text in Settings fields.

## 15. Windows

Precondition: build from GitHub Actions (`.github/workflows/
build-windows.yml`) — portable zip and, if produced, the Inno Setup
installer. There is no exe in the repo to test.

- [ ] Download the workflow artifacts; unzip `SabiPlayMusic-windows.zip`
      and run `sabiplay_music.exe`: app opens in a desktop window with the
      side rail (Home / Explore / Search / Library), Settings and profile
      buttons.
- [ ] If the installer was produced: run `SabiPlayMusic-Setup.exe`, install
      (note any SmartScreen warning — expected for an unsigned installer),
      launch from the Start Menu entry; uninstall cleanly afterwards if
      testing that path.
- [ ] Core flows on Windows: browse Home, search, tap a catalog song with
      and without the API key (same expectations as sections 4–5), play an
      Audius track, lyrics, playlists, import a local file, sleep timer.
- [ ] Desktop mini-player: toggle it from the side rail — window shrinks to
      a small always-on-top player that stays above other windows; toggle
      back to the full window.
- [ ] System tray: tray icon appears with tooltip; right-click menu
      Play/Pause, Next, Previous, Show SabiPlay and Quit all work; clicking
      the tray icon brings the window forward.
- [ ] Keyboard shortcuts with the app focused: Space (play/pause),
      Ctrl+←/→ (previous/next), Ctrl+↑/↓ (volume).
- [ ] Resize the window small and large: layout adapts (rail vs narrow),
      nothing is clipped or unreachable.
- [ ] Google sign-in on Windows shows the honest OAuth-client-needed
      message until the desktop OAuth client exists; app works signed out.
- [ ] Confirm there is no SabiPlay entry on the Windows 11 Widgets board
      (expected in v1 — needs MSIX + COM provider) and that nothing in the
      app promises one.
- [ ] Close and reopen: settings/library persist on Windows too. If Supabase
      sync is configured, push from one device and pull on the other;
      library changes arrive and no keys/tokens are synced.

## 16. Regression sanity

- [ ] No 30-second preview playback anywhere; no "Preview" listening mode.
- [ ] No ads inserted by the app itself (YouTube embed ads are YouTube's).
- [ ] Credit line reads exactly (Settings/About/Home/Library footers):
      Built by Omotoso Omotayo Olawande — github.com/ola1de
- [ ] Coffee strip coins copy only the BTC/ETH/BNB address, with a clear
      toast, and pasting elsewhere shows the bare address.
- [ ] No Spotify branding, login or content anywhere.
- [ ] Rotate the phone on Home, player and lyrics: layout survives.
- [ ] Rapid tab switching, back-button behaviour, and opening/closing the
      player repeatedly cause no crashes or stuck audio.

## Results summary

- Passed:
- Failed (with section numbers):
- Blocked / not tested (and why):
- Overall verdict for release:
