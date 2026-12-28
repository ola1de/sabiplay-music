# SabiPlay Music

**Online + local music player for Android and Windows.** Charts, search and full songs online — plus your own files, beautifully played offline.

Built by Omotoso Omotayo Olawande — github.com/ola1de

Free forever • No ads inserted by the app • Guest mode fully works • Local library works 100% offline

## What it does

- **Online** — Nigeria Top 50 and Global Top 50 charts, Made-for-you mixes, catalog search (songs/artists/albums), artist pages (albums first, then Popular) and album pages. Metadata/artwork via Deezer public API + iTunes/Apple RSS.
- **Full songs** — played in the **official YouTube embedded player** (Song/Video toggle, artwork hero, embed always visible while playing, labelled "YouTube • ads may show"). Matching uses the YouTube Data API with your **direct Google sign-in** or an optional API key. No extraction, no ad-blocking, no downloads/background play for YouTube tracks.
- **Auto synced lyrics** — detected automatically from embedded lyrics, `.lrc` sidecar files, then LRCLIB with a multi-strategy matcher (dirty titles, filename `Artist - Title`, duration scoring); fetched on play, cached offline. **Tap the cover** for full-screen synced lyrics on phone; on desktop lyrics **show automatically in a side panel** beside Now Playing + queue. Tap a lyric, jump to it.
- **Local library** — scans your phone's music (MediaStore) or watched folders on Windows. Songs / Albums / Artists (albums first) / Genres / Folders / Playlists (pins + folders) / Liked / History, in-library search and sorting.
- **Tag editor** — edit title, artist, album, album artist, genre, year, track/disc, composer, lyrics and artwork; fetch metadata + artwork suggestions online and confirm; batch edit; writes into MP3 (ID3) and FLAC files with backup + verification. M4A/OGG tags are read-only for now.
- **Your listening, rewound** — Most Played, Your Top 50, play counts, minutes, streaks, top songs/artists/albums/genres for week/month/year/all-time, **Listen to my Rewind playlist**, plus swipeable Wrapped story cards you can share as an image.
- **Create tab** — new playlist/folder, import M3U, add music folder, rescan, fix tags, find lyrics.
- **Player** — artwork hero, queue with drag/swipe + undo, true shuffle, repeat, speed, sleep timer with fade, background/lockscreen/notification controls for local files, mini-player gestures, widgets.
- **Customization** — dark/light/auto, accent colours, alternate app icons, text size, resizable desktop lyrics panel.

## Screenshots (renders)

![Home](release/previews/01-home.png) ![Library](release/previews/02-library.png)
![Artist](release/previews/03-artist.png) ![Most Played](release/previews/04-most-played.png)
![Lyrics](release/previews/05-lyrics.png) ![Nigeria Top 50](release/previews/06-nigeria-top50.png)
![Online player](release/previews/07-online-player.png)
![Windows](release/previews/windows-01-home.png) ![Windows lyrics panel](release/previews/windows-03-lyrics-panel.png)

Renders use a seeded sample library; your real artwork appears on device.

## Build

Flutter app. `flutter pub get && flutter run`. Android/Windows release builds run in GitHub Actions (`.github/workflows/`).

## License

GPL-3.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
