# SabiPlay Music — Optional Supabase Sync

**There is no live SabiPlay backend.** Nobody is hosting sync for you, and
the app does not phone home to a SabiPlay server. Sync is an optional,
bring-your-own-backend feature: if you want your playlists, liked tracks
and history to follow you between your phone and your PC, you create your
own free Supabase project, run the schema in this folder, and paste your
project URL + anon key into the app. If you skip all of this, the app
still works fully — your library just stays on each device.

## What syncs (and what does not)

- Syncs: playlist names and track metadata, liked tracks, play history —
  one JSON document per sync ID.
- Does **not** sync: audio files, local music files, your YouTube API key,
  Google sign-in tokens, or any password. Never put secrets in synced data.

## Step-by-step setup (about 5 minutes)

1. Go to <https://supabase.com> and sign up for a free account.
2. Click **New project**. Pick any name (e.g. `sabiplay-sync`), set a
   database password (store it somewhere safe — you rarely need it), and
   choose the region closest to you. The free tier is plenty for this.
3. Wait for the project to finish provisioning.
4. In the left sidebar open **SQL Editor** → **New query**.
5. Open [`schema.sql`](schema.sql) from this folder, copy the whole file,
   paste it into the editor, and click **Run**. You should see
   "Success. No rows returned". The script is safe to re-run if you ever
   need to.
6. In the left sidebar open **Project Settings** (gear icon) → **API**
   (in newer dashboards: **Data API** / **API Keys**). Copy:
   - **Project URL** — looks like `https://abcdefghijkl.supabase.co`
   - **anon public** key — the long key labelled `anon` / `public`.
     Do **not** use the `service_role` key; it bypasses all security and
     must never go into an app.
7. In SabiPlay Music go to **Settings > Sync**, paste the Project URL and
   anon key, then generate a sync ID (the app creates a long random one).
8. On your second device, enter the **same** URL, anon key and sync ID.
   Your library should now pull down, and changes push back up.

## Security caveats — please actually read these

This setup is convenient, not strongly secure. Be clear-eyed about it:

- **The sync ID is a password.** The app authenticates to Supabase with the
  project's anon key, which is not a secret (it lives in the app). Row
  Level Security is enabled in the schema, but the v1 policies allow the
  anon role to read/write rows, so the only thing protecting your library
  is that your sync ID is long, random and unguessable. Anyone who learns
  your sync ID **and** your project URL + anon key can read and overwrite
  your synced library. Don't share your sync ID publicly, and generate a
  new one if you think it leaked (your old row will be orphaned, which is
  fine).
- **Metadata only.** Because of the above, sync is designed for playlist /
  track metadata. Never store API keys, tokens or anything sensitive in
  synced data.
- **Your project, your responsibility.** Data lives in *your* Supabase
  project under *your* account. Free-tier projects may pause after a
  period of inactivity (you can un-pause them from the dashboard), and
  Supabase's own terms and limits apply.
- **Stronger option:** if you ever share one project with other people,
  switch to Supabase Auth so policies check `auth.uid()` (the real signed-in
  user) instead of trusting a sync ID. `schema.sql` contains a commented
  example of those owner-only policies at the bottom. That requires app
  changes to sign users in, so it is not the default.

## Troubleshooting

- **"relation public.library_sync does not exist"** — the schema hasn't
  been run yet, or was run in a different project. Re-run step 5.
- **401 / permission errors** — you probably pasted the wrong key. Use the
  `anon` `public` key, not `service_role`, and check the URL has no
  trailing path.
- **Second device shows an empty library** — the sync ID must match
  character-for-character on both devices, and the first device must have
  pushed at least once (make a change, e.g. like a track, then check again).
- **Project paused** — open the Supabase dashboard and restore/unpause the
  project, then retry sync in the app.
