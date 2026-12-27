# Open-Source Music Players — Review for SabiPlay Music

**Date:** 2026-12-27 · **Context:** SabiPlay Music (Flutter, Android + Windows, public repo `ola1de/sabiplay-music`, currently **no license file**). User wants: native app feel (not website/shell), full songs, no ads, direct Google login, perfect guest mode, synced lyrics, organised decluttered UI, albums-first artist pages, widgets, customization, offline. User asked: "Find better open source to make our better."

**Method:** GitHub API metadata (stars/license/last push) checked 2026-12-27 + project READMEs/feature lists. Star counts are that day's snapshot.

---

## ⚠️ The one hard truth first (legal architecture)

Almost every app below that plays "full songs, no ads, background, offline" from YouTube/YouTube Music does it the same way: **unofficial InnerTube API + stream extraction** (resolving direct audio URLs, bypassing the official player, its ads, and its background/download restrictions). Metrolist's own README warns: *"The use of Metrolist to access YouTube Music may violate YouTube's Terms of Service."*

SabiPlay's agreed legal lines — **no ripping/extraction, no ad-blocking, no DRM/Premium bypass, no unofficial InnerTube** — mean we **cannot copy their playback engine**. That is precisely the part that makes them feel magical.

What we *can* legally take, and where the real value is for v1.0.1/v1.1:
1. **UI/UX patterns** (ideas are not copyrightable; reimplement in our own Flutter code) — player layout, navigation, library organisation, artist page, queue, lyrics presentation. This is exactly what the user complained about ("looks like a website", "everything on one page").
2. **Architecture ideas** — source-adapter/plugin separation (metadata vs audio source), local-first library, cache/offline design, guest-first + optional login.
3. **Code reuse only where license allows** — see license section. Most are GPL-3.0: copying code into SabiPlay would force SabiPlay to be GPL-3.0 (it is public already, but has no license yet — decision needed, see below). Reimplementing patterns from scratch avoids that entirely.

**Ad-free full songs, legally, in SabiPlay =** direct-audio sources first (Audius, Jamendo, local files, user downloads), official visible YouTube embed as labelled fallback (ads may show on free accounts; Premium = ad-free), zero ads inserted by SabiPlay. The open-source apps below do not offer a legal shortcut around that.

---

## Ranked shortlist — Top 3 to learn from

### 🥇 1. Metrolist — best overall reference for organised, native-feeling music UX
- **Repo:** https://github.com/MetrolistGroup/Metrolist · **16,788★** · Kotlin (Multiplatform since v14, Nov 2026) · **GPL-3.0** · pushed 2026-12-27 (very active) · Android, iOS, Windows, macOS, Linux
- **Why it feels native/premium:** Material 3 Expressive, dynamic colour + preset palettes, player/miniplayer/background/thumbnail *styles* (customizable), custom fonts and app icons, animated artwork (Canvas), home-screen widget, sleep timer, crossfade/normalization/EQ. One job per screen; secondary stuff lives in menus/sheets.
- **Playback:** InnerTube extraction (**legal flag — do not adopt**), background, offline download/cache, gapless, silence skip, tempo/pitch.
- **Lyrics:** live synced lyrics with translation + romanization; word-by-word via Better Lyrics integration.
- **Login:** optional Google/YouTube Music login; **works fully as guest**, login only adds library sync (playlists, likes, albums, artists). ← Exactly the model the user asked for.
- **Offline:** download + cache, local playlists, playlist import from 30+ clients / 6 services, backup/restore.
- **Adopt (patterns):** guest-first + optional-login information architecture; player style variants; miniplayer that expands to full player; queue reorder; library tabs (Songs/Albums/Artists/Playlists); search filters by type; quick picks home section; widget design; sleep timer placement in player menu; import/backup UX.
- **Do not adopt:** InnerTube engine, ad-free YouTube claim, SponsorBlock-style skipping, downloading YouTube tracks.

### 🥈 2. Spotube — best Flutter cross-platform architecture reference
- **Repo:** https://github.com/team-spotube/spotube · **51,599★** (most-starred music app here) · Flutter heritage, now plugin-based (Kotlin/Rust components) · **AGPL-3.0** (GitHub) · pushed 2026-12-27 · Android, Windows, Linux, macOS, iOS (sideload)
- **Why it matters for SabiPlay:** Same problem shape as ours — **metadata from one service, audio from another** — solved with a clean **source-plugin architecture**: metadata/playlists provider separate from audio-source plugins, local library alongside streams, one queue. Desktop + mobile from one codebase with native performance, keyboard shortcuts, desktop playback controls.
- **Playback:** YouTube/Piped/JioSaavn audio sources (**legal flag — extraction/Piped bypass; do not adopt those sources**), downloads, local files.
- **Lyrics:** time-synced (LRCLIB), now animated word-synced — same lyrics provider SabiPlay already uses.
- **Login:** anonymous/guest login first-class; account only for playlist sync. ← Guest-perfect model.
- **Adopt (patterns):** formalise SabiPlay's catalog adapters into a Spotube-style **provider interface** (metadata provider ≠ audio provider ≠ lyrics provider) so Audius/Jamendo/local/YouTube-embed are interchangeable; "prefer ad-free source" becomes source-priority ordering; playlist import/export (M3U8/CSV/JSON); desktop keyboard shortcuts + media keys; local+stream unified library/search.
- **Do not adopt:** YouTube/Piped audio extraction, Spotify-catalog-as-frontend trick (user already cancelled Spotify), AGPL code (strongest copyleft — pattern only).

### 🥉 3. Namida — best Flutter native-feel + library organisation reference
- **Repo:** https://github.com/namidaco/namida · **7,254★** · **Flutter/Dart** · license **not clearly asserted on GitHub** (NOASSERTION — treat as all-rights-reserved for code; patterns only) · pushed 2026-12-23 · Android + desktop
- **Why it feels native:** Material 3-like dynamic theming, **waveform seekbar**, widescreen player layout, visualizers/animated backgrounds, gesture video controls, persistent queue/session restore, reliable history, global track selection, smart playlists.
- **Library organisation (the anti-"everything on one page" model):** dedicated pages — Home, Tracks, Albums, Artists, Genres, Playlists, Folders, Queues, Most Played, Moods, Stats — each with sorting by almost any property, folder-based library with exclusions, artist/genre separators, duplicate prevention.
- **Playback:** local-first indexer (taglib), YouTube support (**legal flag**), crossfade/gapless/skip-silence, EQ, sleep timer, multi-library (local/Subsonic/Jellyfin/WebDAV).
- **Adopt (patterns):** waveform seekbar (direct-audio tracks), dedicated Albums/Artists/Playlists library pages with sort controls, persistent queue restore on relaunch, most-played/history pages, folder view for local files, widescreen (Windows) player layout, stats page.
- **Do not adopt:** YouTube extraction; any code (unclear license); feature-dump density — Namida is powerful but busy, and the user explicitly wants decluttered. Take its organisation, not its density.

**Honourable mention — Auxio** (https://github.com/OxygenCobalt/Auxio · 4,637★ · Kotlin · GPL-3.0 · active): the declutter manifesto. "A simple, rational music player… without the many useless features." Local-only, Media3 ExoPlayer, advanced artist system unifying artist/album-artist, disc numbers/multiple artists/release types. Best reference for *what to leave off a screen* and for local-library metadata correctness. No streaming/login/lyrics focus — pattern reference for library + restraint only.

---

## Full candidate table (checked 2026-12-27)

| App | Repo | ★ | Stack | License | Status | Platforms | Legal flag |
|---|---|---|---|---|---|---|---|
| Metrolist | MetrolistGroup/Metrolist | 16,788 | Kotlin Multiplatform | GPL-3.0 | Active, pushed today | Android/iOS/Win/mac/Linux | InnerTube extraction |
| Spotube | team-spotube/spotube | 51,599 | Flutter→plugin/Kotlin/Rust | AGPL-3.0 | Active, pushed today | Android/Win/Linux/mac/iOS | YT/Piped extraction |
| SimpMusic | maxrave-dev/SimpMusic | 15,248 | Kotlin Multiplatform | GPL-3.0 | Active | Android/Desktop | InnerTube + SponsorBlock |
| ArchiveTune | rukamori/ArchiveTune | 9,760 | Kotlin | GPL-3.0 | Active | Android | InnerTube (OuterTune fork) |
| ViMusic | vfsfitvnm/ViMusic | 9,464 | Kotlin | GPL-3.0 | **Archived Jul 2024** | Android | InnerTube/NewPipeExtractor |
| Namida | namidaco/namida | 7,254 | Flutter | Unclear (NOASSERTION) | Active | Android/Desktop | YouTube extraction |
| InnerTune | z-huang/InnerTune | 6,172 | Kotlin | GPL-3.0 | Stale (last push Nov 2025; no release since Sep 2024) | Android | InnerTube |
| OuterTune | OuterTune/OuterTune | 5,497 | Kotlin | GPL-3.0 | **Discontinued** (README says so; forks: Metrolist, ArchiveTune) | Android | InnerTube |
| Musify | gokadzev/Musify | 4,627 | Flutter | GPL-3.0 | Active, pushed today | Android | YT extraction + SponsorBlock |
| Auxio | OxygenCobalt/Auxio | 4,637 | Kotlin/Media3 | GPL-3.0 | Active | Android | None (local only) ✅ |
| NewPipe | TeamNewPipe/NewPipe | 41,662 | Java/Kotlin | GPL-3.0 | Active | Android | Extraction, no account, downloads |
| RiMusic | fast4x/RiMusic | 3,887 | Kotlin | GPL-3.0 | **Archived** (last release Mar 2025) | Android | InnerTube |
| Harmony Music | anandnet/Harmony-Music | 3,084 | Flutter | GPL-3.0 (+extra condition) | **Unmaintained** (forks exist) | Android/Win/Linux | YT/YTM extraction |
| Gramophone | FoedusProgramme/Gramophone | 2,463 | Kotlin/Media3 | GPL-3.0 | Active | Android | None (local only) ✅ |
| BloomeeTunes | HemantKArya/BloomeeTunes | 2,377 | Flutter + Rust plugins | GPL-2.0 | Active, experimental | Android/Win/Linux | Plugin sources (varies) |
| Phonograph Plus | chr56/Phonograph_Plus | 756 | Kotlin | GPL-3.0 | Active (semi) | Android | None (local only) ✅ |
| Music You | DanielSevillano/music-you | 230 | Kotlin | GPL-3.0 | Slow | Android | InnerTube |
| LibreTube | (Piped frontend) | — | Kotlin | GPL-3.0 | Active | Android | Piped proxy extraction |

Notes:
- **InnerTune → OuterTune → Metrolist/ArchiveTune** is one lineage; Metrolist is the living, cross-platform successor. Study Metrolist, ignore the ancestors except for history.
- **ViMusic/RiMusic are dead**; SimpMusic is their spiritual successor (Kotlin Multiplatform, Android+Desktop, SponsorBlock). Same legal flag.
- **Flutter peers worth reading:** Musify (active, Material UI, dynamic colour, radio, recaps, LAN sync, EQ — but YT extraction), BloomeeTunes (plugin-first, karaoke lyrics with offset, offline-first, unified local+stream queue — closest philosophy to SabiPlay's legal model *if* plugins are restricted to authorised sources), Harmony Music (dead, but was Flutter Android+Windows — historical reference only).
- **Local-only players (Auxio, Gramophone, Phonograph Plus)** carry **zero legal risk** and are the best teachers for library organisation, artist/album handling, and restraint. Gramophone: strict Material 3 + Media3. Phonograph Plus: classic material, lightweight — user rejected "classic" design before, so borrow organisation, not look.

---

## License implications for SabiPlay (public repo, no license yet)

- **GPL-3.0 (most candidates):** copying code → SabiPlay must be licensed GPL-3.0, source available (already public), derivatives GPL. That may actually be fine/good for this project, but it is a **user decision**, and it would apply to the whole app. Learning patterns and reimplementing = no obligation.
- **AGPL-3.0 (Spotube):** GPL + network-use clause. Pattern only; do not copy code.
- **GPL-2.0 (BloomeeTunes):** copyleft, incompatible with GPL-3.0 code mixing in some directions. Pattern only.
- **Namida:** license unclear on GitHub → assume no code reuse rights. Pattern only.
- **Recommendation:** (1) Reimplement patterns in original Flutter code — zero license contamination. (2) Add a license to SabiPlay repo deliberately: **GPL-3.0** if user wants open-source copyleft (matches ecosystem, allows future code reuse with attribution), or **MIT** if user wants maximum permissiveness for own code. Decide before copying anything from anyone. Attribution file (`NOTICE`/`CREDITS`) for inspiration + any reused assets regardless.

---

## Concrete adoption plan

### v1.0.1 (fix release — declutter + native feel)
1. **Player (Metrolist/Auxio pattern):** artwork hero, title/artist, seek, controls, like, lyrics/queue icons only. Credits → details bottom sheet; sleep timer + speed + volume → overflow menu; disclaimer off-player (source label only: "YouTube • ads may show" / "Audius • ad-free"). YouTube embed = compact rounded video card under artwork, dark, tap-to-play thumbnail overlay; direct-audio = pure native player.
2. **Navigation (Namida/Metrolist):** 4 tabs max (Home, Explore/Search, Library, Profile); Library gets sub-pages/tabs: Playlists, Albums, Artists, Songs, Downloads, History — each one job, with sort. No chip pile-ups on Home; sections with clear hierarchy.
3. **Artist page (user request + Auxio artist system):** header → **Albums first** → Singles/EPs → Top songs → Similar artists. Album-artist unification for local files.
4. **Guest-first (Metrolist/Spotube):** full app without login; one gentle "Sign in with Google" entry (Profile + player prompt); login adds profile, YouTube import, exact matching via OAuth token — no API-key paste in main flow.
5. **Native feel:** bottom-sheet player expansion (miniplayer → full), predictive back, haptics, ripple/press states, pull-to-refresh, skeleton loading, cached home, edge-to-edge system bars, swipe actions on list rows (queue/like/download).
6. **Queue (Namida):** persistent queue restored on relaunch; drag reorder; "Play next / Add to queue" everywhere via long-press menu.

### v1.1 (feature release)
7. **Source-provider architecture (Spotube/Bloomee pattern, legal sources only):** formal provider interface; priority order = local/downloaded → Audius → Jamendo → YouTube embed; "Prefer ad-free sources" toggle reorders. Unified search/library across sources.
8. **Lyrics (Metrolist/Bloomee):** word-level highlight where LRCLIB has it, translation/romanization toggle, per-track offset (already), lyrics cached offline, tap-line seek.
9. **Waveform seekbar (Namida)** for direct-audio/local tracks; **player style variants** (Metrolist): artwork size, background blur/gradient/dynamic, miniplayer styles — feeds existing customization.
10. **Library depth (Auxio/Namida):** folder view, most-played + stats, smart playlists (rules), duplicate detection, tag editor for local files.
11. **Import/backup (Metrolist/Spotube):** M3U8/CSV/JSON playlist import-export, full backup/restore file, more service importers.
12. **Desktop (Spotube/Namida):** keyboard shortcuts, media keys, widescreen player layout, tray mini-player polish, floating lyrics window (Windows).
13. **Audio (Metrolist, direct-audio only):** crossfade, normalization, EQ, skip-silence, tempo — for local/Audius/Jamendo playback; never fake for embed.

### Explicitly NOT adopting
InnerTube/unofficial APIs, stream extraction (yt-dlp/NewPipeExtractor/Piped), ad-blocking/SponsorBlock, YouTube downloading/background bypass, Spotify-frontend trick, any GPL/AGPL code copy without a deliberate license decision + attribution.

---

## Bottom line for the user

The best open-source players feel better mainly because of **organisation and restraint** — one job per screen, artwork-first player, guest-first, library split into clean pages — and that part we can fully copy as patterns. Their "free Premium" playback trick is extraction, which breaks YouTube's terms and our legal lines, so SabiPlay's ad-free full-song route stays: direct-audio sources first, official YouTube embed as labelled fallback. Study **Metrolist** (UX), **Spotube** (architecture), **Namida** (Flutter library/player), with **Auxio** as the declutter conscience.
