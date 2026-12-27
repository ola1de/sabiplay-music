# SabiPlay Music — API Configuration Guide

SabiPlay Music works with **no keys at all**. Out of the box it uses:

- **Deezer public API** — search, charts, artwork and song details
  (metadata only). Deezer is **not** a listening mode in SabiPlay: there are
  no 30-second previews to play. Tapping a catalog song plays the full song
  via the routes below. No key needed.
- **Audius public API** — free, legal **full-song streams**, played through
  the app's native player with background and lock-screen controls. No key
  needed.
- **LRCLIB** — synced/plain lyrics. No key needed.
- **iTunes Search** and **MusicBrainz** — automatic metadata enrichment
  (artwork, album, genre, year, ISRC), cached on device. No key needed.
- **Your local audio files** — full playback, background play, lock-screen
  controls and offline listening. No key needed.

Optional setup adds exact YouTube matching, Jamendo streams, Google sign-in
and cross-device sync. Understand the limits first:

- Full YouTube songs play **only** inside YouTube's official embedded
  player. The player must stay visible, YouTube's own ads may show inside
  it, and there is **no background playback and no downloading** for YouTube
  tracks. The app does not rip, extract or ad-block YouTube audio — by
  design.
- YouTube exact matching/search uses **your own** Google Cloud API key
  (already created, see below), so usage counts against your own free
  quota. The app ships with no keys embedded, and any key you paste stays
  on your device. This key matters because YouTube removed search-by-query
  from the embedded player: without the Data API, the app cannot reliably
  resolve a catalog song to the exact YouTube video, so it asks for the key
  instead of guessing or playing a preview.
- **OAuth does NOT grant YouTube Music access.** Signing in with Google
  does not unlock your YouTube Music library, liked songs, private
  playlists, Premium playback or downloads. There is no public API for
  that, and this app does not use unofficial ones. Sign-in only identifies
  your Google account (name/email/avatar) to Google's official APIs within
  the scopes you approve.

**Never embed any real key** in the app, this guide, screenshots, or a repo.
Keys live in Google Cloud Console / the provider's dashboard and in the
app's Settings fields on your own devices — nowhere else.

---

## Already done — Google Cloud setup (completed 2026-12-27)

The Google Cloud side is **already set up**. You do not need to create a
project, enable an API, create an API key, or configure a consent screen.

| Item | Value / status |
|---|---|
| Project name | SabiPlay Music |
| Project ID | `sabiplay-music` |
| Project number | `270978929841` |
| YouTube Data API v3 | **Enabled** |
| API key | **Created and restricted** — named `SabiPlay YouTube Data API`, ending in `…dPrY`. The full key lives only in Google Cloud Console; it is never embedded in the app, this guide, or the source code. |
| OAuth consent screen | **Configured** — External, publishing status **Testing** |
| OAuth scopes | `youtube.readonly`, `userinfo.email`, `userinfo.profile`, `openid` |
| Test user | `omotayo.olawande@gmail.com` (sign-in works for this account while the consent screen is in Testing; publishing for everyone would require Google verification, which is not needed for personal use) |
| Billing | **None** — no billing account attached; everything runs on the free quota |

Only the three Google steps below remain, plus the optional Audius/Jamendo/
Supabase notes after them.

---

## Remaining step (a) — Copy the API key into the app

This enables exact YouTube matching, YouTube search and YouTube playlist
import.

1. Go to <https://console.cloud.google.com> and sign in with
   `omotayo.olawande@gmail.com`.
2. Make sure the project picker at the top shows **SabiPlay Music**
   (`sabiplay-music`).
3. Open **APIs & Services → Credentials**.
4. Find the API key named **SabiPlay YouTube Data API** (it ends in
   `…dPrY`) and click **Show key** / copy it. Check the last four
   characters are `dPrY` so you know you copied the right key.
5. Open SabiPlay Music → **Settings → Music sources (optional keys)**,
   paste the key into **YouTube Data API key**, and tap **Save keys**.
   Tapping a catalog song should now match and play the exact full song in
   the official embedded player.

Never share the key publicly, commit it to a repo, or embed it in the app
build. If it ever leaks, delete/regenerate it under **Credentials** and
paste the new one into Settings.

### Quota — what to expect
- The YouTube Data API v3 free quota is **10,000 units per day** per
  project (resets at midnight Pacific Time).
- A search costs **100 units**, so roughly **100 searches/day** if you do
  nothing else; listing videos/channels costs far less (about 1 unit).
- If you hit the quota, YouTube matching/search pauses until reset, but
  Deezer browsing, Audius streams, lyrics and local files keep working.
  You can request a quota increase from Google, but approval is not
  guaranteed and is usually unnecessary for personal use.

---

## Remaining step (b) — Create the Android OAuth client

Needed for Google sign-in in the Android app. The consent screen is
already configured (see above) — you only need to add the client. This
step needs the **release signing SHA-1**, which comes from the final signed
APK build (recorded in [BUILD_REPORT.md](BUILD_REPORT.md) once filled in).

1. In Google Cloud Console (project **SabiPlay Music** selected), open
   **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
2. Application type: **Android**.
3. Package name: `ng.olawande.sabiplay`
4. SHA-1 certificate fingerprint: use the release signing fingerprint from
   the final build —

   ```
   SHA-1: <from BUILD_REPORT.md>
   ```

5. Click **Create**. On Android the app is matched by package name +
   SHA-1, so there is no client ID to paste into the app. If you later
   install a build signed with a different keystore (e.g. a debug build),
   create a second Android OAuth client with that build's SHA-1.

Until this client exists, Google sign-in in the app reports that it is not
configured yet. That is expected, and the app works fully signed out.

---

## Remaining step (c) — Create the Desktop OAuth client (Windows)

Needed for Google sign-in in the Windows app.

1. In Google Cloud Console (project **SabiPlay Music** selected), open
   **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
2. Application type: **Desktop app**.
3. Name it e.g. `SabiPlay Music Windows`, click **Create**.
4. Copy the **Client ID** (and the client secret, if the app asks for
   one — note a desktop-app secret is not truly secret once shipped in an
   app) and enter it in the app under **Settings** (Google sign-in
   section) if prompted.

Until this client exists, Google sign-in on Windows reports that an OAuth
client is needed for the platform. The YouTube API key (step a) works on
Windows independently of sign-in.

---

## Audius — no key, nothing to do

Audius full-song streams work out of the box via the public API
(`api.audius.co`). There is no key to create, paste or renew. If Audius
tracks ever fail to load, check your connection first; the app needs no
configuration change.

## Jamendo — optional free client_id

Jamendo adds more full-song streams. It needs your own free `client_id`:

1. Go to <https://devportal.jamendo.com> and create a free developer
   account / sign in.
2. Create an application (any name, e.g. `SabiPlay Music`) in the developer
   portal.
3. Copy the application's **client_id**.
4. In SabiPlay Music → **Settings → Music sources (optional keys)**, paste
   it into **Jamendo client_id (optional, free full streams)** and tap
   **Save keys**.

Jamendo tracks stream in full through the native player. A track can be
downloaded for offline only where Jamendo itself marks it
download-allowed; the app follows that flag. Never share or embed your
client_id in a public build — each user should use their own.

## Services that need no key

Nothing to set up for any of these:

- **Deezer** — metadata, artwork, search and charts only (no preview
  listening mode).
- **Audius** — full streams (see above).
- **LRCLIB** — synced/plain lyrics.
- **iTunes Search** — artwork/album/genre/year enrichment.
- **MusicBrainz** — ISRC/year enrichment.
- **Local files / authorised direct downloads** — your own music, offline.

## Supabase sync (optional)

Full instructions live in [`../supabase/README.md`](../supabase/README.md).
Summary:

1. Create a free project at <https://supabase.com>.
2. Run [`../supabase/schema.sql`](../supabase/schema.sql) in the SQL Editor.
3. Copy the **Project URL** and **anon public** key from
   **Project Settings → API** (never the `service_role` key).
4. In the app: **Settings → Sync (optional, your own backend)** → paste URL
   + anon key → generate a sync ID → tap **Save keys**, then **Push
   library**. Enter the same three values on your other device and **Pull
   library**.

There is no hosted SabiPlay backend; sync data (playlists, liked tracks,
history — metadata only, never audio files, API keys or tokens) lives only
in your own Supabase project, and your sync ID acts as a password — keep it
private. If you skip sync entirely, the app still works fully on each
device, and Settings also offers a library export/import file that needs
no backend.

---

## Spotify — NOT included

Spotify is **not included** in SabiPlay Music. There is no Spotify login,
API key, playback, import or branding in the app, and nothing to set up.
If a guide, screenshot or older note mentions Spotify setup for SabiPlay,
it is out of date.

---

## Services summary

| Service | Used for | Key needed? |
|---|---|---|
| Deezer public API | Search, charts, artwork, metadata only (no preview listening) | No |
| Audius public API | Full-song streams, background/lock-screen playback | No |
| LRCLIB | Synced/plain lyrics | No |
| iTunes Search | Metadata enrichment (artwork/album/genre/year) | No |
| MusicBrainz | Metadata enrichment (ISRC/year) | No |
| Local files / authorised downloads | Full offline playback, background/lock-screen controls | No |
| YouTube embedded player | Full-song YouTube playback (visible player, ads may show, no background/download) | No key for the player itself; exact matching/search needs the API key below |
| YouTube Data API v3 | Exact song matching, YouTube search, playlist import | Yes — already created (ends `…dPrY`); just paste it into Settings (step a) |
| Jamendo | Full-song streams; downloads only where Jamendo allows | Yes — your own free `client_id` from devportal.jamendo.com |
| Google OAuth | Optional Google sign-in (profile only, no YouTube Music access) | Consent screen already configured; Android + Desktop clients still to create (steps b and c) |
| Supabase | Optional library sync in your own project | Yes — your own project URL + anon key + sync ID |
| Spotify | Not included | — |
