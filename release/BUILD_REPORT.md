# SabiPlay Music v2.0.0 — Build Report

**Pivot:** local-player only (user verdict 2026-12-28). YouTube embed, catalog
streaming, Google login and API-key flows removed. No login wall; works
100% offline/local. Package `ng.olawande.sabiplay`, versionName 2.0.0,
versionCode 4, same signing key as v1.x (installs over v1.0.2).

Built by Omotoso Omotayo Olawande — github.com/ola1de

## Features

- MediaStore scan (Android, READ_MEDIA_AUDIO) + watched folders (Windows/Android)
- Songs/Albums/Artists (albums-first)/Genres/Folders/Playlists/Liked/History,
  search-as-you-type, sorting, smart playlists, M3U import/export
- Player: artwork hero, queue drag/swipe+undo, shuffle/repeat, speed,
  sleep timer + fade, background/lockscreen/notification (audio_service),
  mini-player gestures, widgets, customization (theme/accent/icons/text size)
- Lyrics: embedded tag → .lrc sidecar → LRCLIB (cleaned match, duration
  scoring, word-sync where present), offline cache, background auto-fetch,
  Spotify-style synced view, tap-line seek, per-song offset, manual
  search/paste/edit. Honest not-found state; never fake sync.
- Tag editor: all core fields + artwork pick/online suggestions (Deezer,
  user confirms), batch edit. Write: MP3 ID3v2 + FLAC Vorbis/picture,
  pure Dart, unknown frames/blocks preserved, temp+verify, optional
  original backup, Android MediaStore write consent flow.
- Most Played + Wrapped: events (plays/minutes/skips/streak/peak hour),
  week/month/year/all-time, swipeable Wrapped cards, share image,
  backup export/import of playlists/liked/history/stats.

## Honest limits

- Tag writing: MP3 + FLAC only. M4A/OGG tags read, not written (editor says so).
- Android may ask once for write consent per file batch (MediaStore rules).
- Gapless/crossfade: not implemented (not faked). Speed + sleep fade are real.
- Lyrics quality depends on LRCLIB coverage; offset control fixes drift.
- Not on-device verified by builder; Galaxy A56 test is the verdict.

## Verification

- `flutter analyze`: no errors/warnings (info-level deprecations only)
- `flutter test`: tag round-trips (MP3/FLAC, payload preserved), M4A
  unsupported-write, LRC parse/word-sync, stats aggregation — all passing
- Preview renders: `release/previews/` (seeded sample library, labelled renders)

## Artifacts (CI runs 52233250914 Android ✅ / 52233250996 Windows ✅, commit c4d9d6b)

- `SabiPlayMusic-v2.0.0.apk` — 62,118,765 bytes — SHA-256 `f9aae85bf6b96b2c7d8c97c8d03ff39dacd2f6e6e363a488329fc2eac653df0e`
  Re-signed locally with release keystore; signer CN=Omotoso Omotayo Olawande,
  SHA-1 `08:83:34:64:A0:ED:32:44:FB:4F:81:4F:24:89:FE:C6:95:99:C7:B7` (same as v1.x).
- `SabiPlayMusic-Windows-Setup-v2.0.0.exe` — 11,265,474 bytes — SHA-256 `c76443305ae8095510da435806f55690e79c45ee34b4ddb589123b5014544072`
- `SabiPlayMusic-Windows-v2.0.0.zip` — 13,222,183 bytes — SHA-256 `af318e7fa877291e1ced884e6feee5f18ca457bf3cebebc5073c620b8cc7b402`
