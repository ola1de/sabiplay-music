# SabiPlay Music

**Premium local music player for Android and Windows.** Your files, beautifully played.

Built by Omotoso Omotayo Olawande — github.com/ola1de

Free forever • No ads • No account • Works 100% offline (lyrics/metadata lookup optional)

## What it does

- **Local library** — scans your phone's music (MediaStore) or watched folders on Windows. Songs / Albums / Artists (albums first) / Genres / Folders / Playlists / Liked / History.
- **Auto synced lyrics** — detected automatically from embedded lyrics, `.lrc` sidecar files, then LRCLIB with a multi-strategy matcher (dirty titles, filename `Artist - Title`, duration scoring); fetched on play, cached offline. **Tap the cover** for full-screen synced lyrics on phone; on desktop lyrics **show automatically in a side panel**. Tap-a-line to seek, per-song offset, manual search/paste/edit, fix-tags-and-retry.
- **Tag editor** — edit title, artist, album, album artist, genre, year, track/disc, composer, lyrics and artwork; fetch metadata + artwork suggestions online and confirm; batch edit; writes into MP3 (ID3) and FLAC files with backup + verification. M4A/OGG tags are read-only for now.
- **Most Played & Wrapped** — play counts, minutes, streaks, top songs/artists/albums/genres for week/month/year/all-time, plus swipeable Wrapped story cards you can share as an image.
- **Player** — artwork hero, queue with drag/swipe + undo, shuffle/repeat, speed, sleep timer with fade, background/lockscreen/notification controls, mini-player gestures, widgets.
- **Playlists** — create, smart playlists (most played, recently added, never played, favourites), M3U import/export, full backup export/import.
- **Customization** — dark/light/auto, accent colours, alternate app icons, text size.

## Screenshots (renders)

![Home](release/previews/01-home.png) ![Library](release/previews/02-library.png)
![Artist](release/previews/03-artist.png) ![Most Played](release/previews/04-most-played.png)
![Windows](release/previews/windows-01-home.png)

Renders use a seeded sample library; your real artwork appears on device.

## Build

Flutter app. `flutter pub get && flutter run`. Android release builds run in GitHub Actions (`.github/workflows/`).

## License

GPL-3.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
