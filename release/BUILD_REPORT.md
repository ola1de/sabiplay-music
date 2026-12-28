# SabiPlay Music v3.0.0 — Build Report

**Online + local hybrid** (user redirect 2026-12-28: "use freefy.app to
build, ours online but better"). Freefy used as design/product spec only
(`research/freefy-ux-review.md`); no Freefy assets, code, backend or
scraping. Package `ng.olawande.sabiplay`, versionName 3.0.0, versionCode 7,
same signing key as v1/v2 (installs over v2.0.0, data preserved).

Built by Omotoso Omotayo Olawande — github.com/ola1de

## Online (new)
- Nigeria Top 50 + Global Top 50 charts (Apple RSS metadata/artwork,
  live-verified 2026-12-28), Made-for-you mixes seeded from listening
  history, catalog search songs/artists/albums (Deezer public API,
  iTunes NG fallback), artist pages (albums first, then Popular),
  album pages, online Liked songs.
- Full songs via the **official YouTube embedded player**: Song/Video
  toggle, artwork hero, embed always visible while playing, labelled
  "Full song • YouTube • ads may show". SabiPlay inserts zero ads.
- Matching via YouTube Data API v3 with **direct Google sign-in token**
  (youtube.readonly) or optional user API key (Settings; needed on
  Windows). Guest mode: browse/search/charts/lyrics/local fully work;
  playback prompts sign-in honestly. Official-audio scoring rejects
  covers/karaoke/sped-up/live wrong versions.
- Desktop three-pane shell: nav rail / centre rounded panel / right
  Now Playing panel (embed + synced lyrics + queue), 8px gutters,
  persistent bottom player, collapsible + resizable panel.

## Lyrics (the v2.0.1 bug, fixed)
- Root causes: exact LRCLIB get 404'd on album/duration mismatch, one
  cleaned search variant only ("official audio" junk returned zero
  results live), permanent not-found cache, no fetch-on-play, Wi-Fi
  toggle unwired.
- Now: multi-strategy cascade (cleaned variants, filename Artist-Title
  parsing, exact get loosened, search variants, title-only with duration
  scoring), not-found expires in 7 days / on metadata change, network
  errors never cached, fetch on play + prefetch next, Wi-Fi-only wired.
- **Tap the cover** → full-screen synced lyrics (centred active line,
  word-sync where available, tap-line seek, offset). Desktop lyrics
  auto-show in side panel. Not-found offers Retry / Search manually /
  Paste / Fix tags & retry (prefilled editor).
- Live evidence 2026-12-28 (real LRCLIB, dirty metadata): Infinity
  clean + dirty, Rush filename-only, Essence feat-junk, Elohim site-junk,
  Last Last unknown-artist — all returned synced lyrics (48–72 lines).

## Local (kept, beats online-only rivals)
- MediaStore/folder library, Songs/Albums/Artists (albums first)/Genres/
  Folders/Playlists (pins + folders)/Liked/History, in-library search,
  sorting, smart playlists, M3U import/export.
- Tag editor (MP3 ID3 + FLAC write, backup + verify; M4A/OGG read-only).
- Most Played, Your Top 50, **Listen to my Rewind playlist**, Wrapped
  story cards + share image, backup export/import.
- Player: artwork hero, queue drag/swipe + undo, true shuffle, repeat,
  speed, sleep timer + fade, background/lockscreen for local files,
  widgets, themes/accent/icons/text size, credit + coffee + coins.

## Freefy patterns adopted / loopholes beaten
Adopted: 4-destination nav + Create tab, content-first minimal chrome,
benefit-named features ("Tap a lyric, jump to it", "Your listening,
rewound", "Your library, organized", "Made for you"), home shelves
(Continue / Made for you / Your Top 50 / Recently added / Rewind /
Nigeria + Global Top 50), collage mix tiles, artwork-wash heroes with
huge tight type, one accent for action/active, library search/pins/
folders/sort, artist Popular + latest + similar + about, lyrics
headline + desktop side panel, guest-perfect zero onboarding.
Beaten: no ads/interstitials ever, real artwork (no placeholder
circles), relevant token search (local always returns; online with
fallback), correct counts, no dead cards, true shuffle (no subset
repeats), virtualized lists + capped artwork cache for large libraries,
offline local playback with exact files (no wrong versions), tag
editor, expiring lyrics not-found.
Deferred to v3.1: playlist-folder grouping headers in list, hover-reveal
row actions, ReplayGain volume normalisation, lyrics 3-line preview card
(full panel shipped instead), radio/podcasts.

## Honest limits
- YouTube embed: ads may show on free accounts (Premium = ad-free);
  no background play or downloads for YouTube tracks (YouTube terms).
- Matching needs Google sign-in or API key and is quota-bound
  (~100 searches/day per Google Cloud project); guest playback of
  online songs is therefore sign-in-gated, browsing is not.
- Deezer public API can rate-limit/block some networks; iTunes fallback
  covers search, charts come from Apple RSS.
- Tag writing MP3 + FLAC only. Gapless/crossfade not implemented.
- Not on-device verified by builder; Galaxy A56 test is the verdict.

## Verification
- `flutter analyze`: no errors/warnings (info-level deprecations only).
- `flutter test`: 26/26 (lyrics cascade fixtures incl. dirty Nigerian
  metadata, not-found expiry, tap-cover + desktop panel widget tests,
  online catalog parsing + iTunes fallback, YouTube match scoring,
  tag round-trips, stats).
- Preview renders: `release/previews/` (seeded sample library, labelled
  renders; phone + Windows, incl. Nigeria Top 50 + online player).
- CI: Android run 52237253602 ✅ / Windows run 52237253598 ✅,
  commit aad3552 pushed to public ola1de/sabiplay-music.

## Artifacts
- `SabiPlayMusic-v3.0.0.apk` — 65,220,271 bytes — SHA-256
  `b873205ab337bf6a0144b13e2ddc892e793a644f1420ad7233224138d19629e8`
  Re-signed locally with release keystore; signer
  CN=Omotoso Omotayo Olawande, SHA-1
  `08:83:34:64:A0:ED:32:44:FB:4F:81:4F:24:89:FE:C6:95:99:C7:B7`.
- `SabiPlayMusic-Windows-Setup-v3.0.0.exe` — 11,373,043 bytes — SHA-256
  `a781faaf4c1b1817fb5c0bea9e3ccbf9a2f8b3bf1d68efd9560f9a778527de32`
- `SabiPlayMusic-Windows-v3.0.0.zip` — 13,385,416 bytes — SHA-256
  `3ffd6f1ef28d718b7c5e344819ca867b0bb29f64a4e84155452a720273308a27`
