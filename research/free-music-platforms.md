# Free music platforms SabiPlay can legally fetch full songs from
Researched + live-tested 2026-12-27. Constraints: Flutter Android+Windows, guest mode, no ads inserted, full songs, Nigerian/Afrobeats audience, open-source app. NO extraction, unofficial APIs, ad-blocking, DRM bypass.

## Headline (honest)
There is **no free legal API that gives mainstream Afrobeats catalog** (Olamide/Burna Boy/Wizkid/Ayra Starr official recordings) as direct audio for a third-party app. Every mainstream catalog is locked behind: (a) official embed players with ads (YouTube), (b) premium-subscriber-only SDK playback (Spotify/Deezer/Tidal/Qobuz), or (c) partnership-only APIs (Boomplay, Mdundo, Bandcamp). The one **official API with real Afrobeats mainstream presence is Audiomack's Data API** — worth pursuing for consumer keys. Everything else free/legal is independent/CC catalog: good for ad-free native playback, weak for mainstream hits. Strategy remains: ad-free direct sources first, YouTube embed fallback for mainstream, plus pursue Audiomack keys + deepen Audius.

## Live-test evidence (2026-12-27, curl)
- **Audius** `api.audius.co/v1/tracks/search`: works keyless. "Olamide" → type-beats/covers + one "Olamide - Celebrate | OLAMIDE BADDOO" (unverified uploader). "Burna Boy" → cover/type-beat/re-upload. "Ayra Starr" → remixes only. "Wizkid" → type-beats. Trending works; `/tracks/{id}/stream` → 302 to signed creator-node MP3. Genre=Afrobeats trending → 0. Conclusion: real full-song direct audio, almost no official mainstream Afrobeats.
- **Jamendo** `api.jamendo.com/v3.0`: without client_id → `Invalid Client Id`. Needs registered client_id (free, non-commercial).
- **Internet Archive** advancedsearch: works keyless. Olamide 176 audio hits, Burna Boy 222, Ayra Starr 34 — but results are mixtapes/radio/re-uploads (e.g. "Asake Ft. Olamide – Omo Olope" by random uploader), rights unclear. CC-license-filtered afrobeat: 1,070 hits, mostly radio shows. Usable only with strict licenseurl filtering; mainstream hits there are not rights-cleared.
- **Openverse** `api.openverse.org/v1/audio`: anonymous request throttled immediately ("register… Expected available in 10960 seconds") from this IP; registered OAuth raises limits (secret can't ship in open-source app → needs user-supplied token or proxy). Aggregates Jamendo/ccMixter/FMA/Freesound — mostly duplicates of sources already covered, Freesound previews have restrictive ToS.
- **HearThis.at** `api-v2.hearthis.at/search/?t=afrobeats`: works keyless, returns stream_url + artwork; results are DJ mixes (75–94 min) containing Ayra/Rema/Davido/Wizkid — mixes, not clean singles; rights are uploader's problem, terms for third-party app streaming unclear. Discovery/mixes shelf only, with caution.
- **ccMixter** API: works keyless, CC-licensed remixes/stems, afrobeat tag exists; small catalog, remix culture, per-track CC license (often NC).
- **Wikimedia Commons**: audio search "Olamide" → 0 hits. Classical/PD niche only.
- **Free Music Archive**: legacy API dead (404). No programmatic path.
- **Funkwhale** (open.audio): instance API path 404 from here; federated instances = small CC/indie catalogs, per-instance terms. **PeerTube** search afrobeats → 0. Neither helps mainstream.
- **Audiomack** `api.audiomack.com/v1/search` unauthenticated → 401. Official docs live at audiomack.com/data-api/docs: OAuth 1.0a, consumer key/secret required, `streaming_url` MP3 valid ~10s (request just before play), artwork up to 1600×1600, search/charts/genres/artist/album/playlist endpoints. No self-serve key registration found in docs → contact Audiomack for consumer credentials.
- **Deezer** search works keyless, returns metadata + 30s preview only (confirmed "Infinity – Olamide" preview present, no full stream).
- **Bandcamp** discover endpoint 200 but undocumented/robots-disallowed; official surface = embed player + oEmbed + label/partner API by email. No public catalog API.
- **Pixabay Music**: no music API (API = images/videos only), site 403 to bots. **Uppbeat/Bensound/NCS**: download-license libraries for creators, no streaming API; licenses are for use in videos/content, not redistribution in a music app.

## Platform-by-platform
| Platform | Catalog / Afrobeats | Full stream in 3rd-party app? | Offline? | Key? | Terms / limits | Verdict |
|---|---|---|---|---|---|---|
| **Audiomack Data API** | Strongest Afrobeats/hip-hop indie+mainstream-adjacent; charts/genres | Yes — official `streaming_url` MP3 via API | Not documented; assume no | Consumer key/secret via Audiomack (no self-serve found) | OAuth 1.0a; ads? API playback terms must be confirmed with Audiomack | **PURSUE — #1 add if keys granted** |
| **Audius** (already in) | 1M+ tracks claimed, indie/electronic skew; mainstream = covers/beats/remixes | Yes, 320kbps direct, keyless read API, API Terms + Open Music License (2025), artist opt-out respected | Download only where artist enables | No key for reads | Free, no stated rate limit (node-level limits); respect per-track API-access setting | **Deepen**: trending/playlists/genres, verified-artist filter, quality |
| **Jamendo** (already in) | 500k+ CC indie tracks, little Afrobeats mainstream | Yes MP3 stream | Only tracks marked downloadable; API terms restrict offline copies | Free client_id, register app | **Non-commercial only** free (35k req/mo cited); commercial/ads → paid license; attribution + backlink required; per-track CC | Keep; register proper client_id; note non-commercial constraint vs coffee donations |
| **Internet Archive** (already in) | Huge, incl. live/PD/CC; mainstream hits = uncleared re-uploads | Yes direct files | Yes for CC/PD items | No | Per-item license; filter `licenseurl` CC/PD only, exclude NC if monetized | Keep with strict license filter; never surface uncleared mainstream re-uploads |
| **HearThis.at** | DJ mixes/sets, strong Afro house/Amapiano mixes | API returns stream_url keyless | download_url present | No | Third-party app terms unclear — verify before shipping | Optional mixes shelf, verify terms first |
| **ccMixter** | ~40k CC remixes/stems | Yes | Yes per CC | No | Per-track CC, often NC | Optional niche add, low effort |
| **Openverse Audio** | Aggregator (Jamendo/ccMixter/FMA/Freesound) | Direct URLs per item | Per license | Anonymous throttled hard; OAuth secret can't ship in OSS app | Per-item CC; Freesound preview ToS trap | Skip — duplicates existing sources |
| **Free Music Archive** | CC indie | No API (dead) | Manual only | — | — | Skip |
| **Funkwhale / PeerTube** | Federated indie/CC, tiny | Per-instance APIs | Per instance | Per instance | Fragmented | Skip for now |
| **Wikimedia Commons** | PD/classical | Yes | Yes | No | Free licenses | Skip (no Afrobeats) |
| **SoundCloud** | Huge indie + some mainstream | Official API `/tracks/{id}/stream` exists BUT app registration now requires paid Artist Pro subscription; commercial-use restrictions in API terms | No | Client ID/secret behind Artist Pro | Playback terms restrictive; oEmbed/widget = embed only | Only if user gets Artist Pro + accepts terms; embed fallback possible |
| **Bandcamp** | Indie, some African artists | Embed player/oEmbed only; no public API | Purchased only | Partner/label by email | Scraping internal API = unofficial → excluded | Embed-only optional; skip |
| **Pixabay/Uppbeat/Bensound/NCS/Epidemic/Artlist** | Royalty-free creator libraries | No streaming API; licenses = use in content, not app redistribution | Download under license | Various | Epidemic/Artlist paid, no app API | Skip |
| **Boomplay** | Africa's largest, deep Afrobeats | No public developer program; partnership agreement required | — | Partner only | Third-party wrappers = unofficial/paid | Partnership outreach only; no code path now |
| **Mdundo** | African catalog, free downloads on own platform | No public API; terms prohibit automated access | Own app only | — | — | Skip; partnership only |
| **Music in Africa** | Industry/news, not a streaming catalog | No | — | — | — | Skip |
| **Spotify Web API/SDK** | Mainstream everything | Playback Premium-only; dev mode ≤5 allowlisted users, owner must have Premium; public apps need business tier; no mixing/lyrics overlay etc. User already cancelled Spotify | No | App registration | Very restrictive 2025–26 | Skip (already decided) |
| **Deezer API/SDK** | Mainstream | API = 30s extracts; full track only Premium users via SDK/plugins; offline storage forbidden; stream URLs must never be exposed | No | App registration | — | Metadata only (current use) |
| **Tidal/Qobuz** | Mainstream/hi-res | Playback via own player module / partner integrations, subscriber-only | No | Developer account, partner approval for playback | — | Skip |
| **YouTube Data API + embed** (already in) | Mainstream everything | Official embed, ads may show, no background/download | No | User's key/OAuth (done) | Quota ~100 searches/day/project | Keep as mainstream fallback |

## Ranked recommendation
**v1.0.2 (now):**
1. **Deepen Audius** (already integrated): trending + genre shelves, verified artists, playlists, 320kbps stream, respect API opt-outs. Effort: low.
2. **Register Jamendo client_id** properly (free, non-commercial) + attribution/backlinks in UI. Effort: low. Flag: coffee-donation model may count as commercial — ask Jamendo or keep Jamendo optional/user-key.
3. **Tighten Internet Archive** to CC/PD license-filtered results only. Effort: low.
4. **Apply for Audiomack consumer keys** (email/partnership) — the only route to real Afrobeats full songs in native player. Effort: outreach + OAuth 1.0a signing in Flutter (medium) once granted.

**v1.1:**
5. Audiomack integration if keys granted (search/charts/Afrobeats genre/native playback, label source, confirm ad/offline terms in writing).
6. HearThis.at mixes shelf after terms check; ccMixter optional.
7. SoundCloud only if Artist Pro + terms accepted; otherwise oEmbed embeds for user-shared links.

**Never:** Boomplay/Mdundo/Bandcamp scraping or unofficial APIs, stream extraction, ad-blocking.

## Honest gap
Even with all of the above, official Olamide/Burna/Wizkid/Ayra recordings will mostly play via YouTube embed (ads may show) unless Audiomack grants API access or a label/platform partnership is signed. Ad-free native playback = indie/CC/Audius/Jamendo/Archive + user's own files/downloads. That is the legal ceiling for a free open-source app today.
