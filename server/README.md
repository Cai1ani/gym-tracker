# Gym Tracker server (Cloudflare Workers + D1)

One free Cloudflare Worker that:

- serves the website at `/` (from `public/`), and
- stores every workout in a D1 database behind a small API at `/api/...`.

The Mac app, the iPhone app, the website and the Scriptable widget all read and write this one log.

## API

Every request needs the header `Authorization: Bearer <API_TOKEN>`.

| Method | Path | Body | Returns |
| --- | --- | --- | --- |
| GET | `/api/workouts?since=<ms>` | — | `{ workouts: [{ day, type, updatedAt }], serverTime }`. Rows changed after `since` (all rows if left out). `type: null` means the workout was removed. |
| PUT | `/api/workouts/2026-10-24` | `{ "type": "pull" \| "push" \| "leg" \| null, "updatedAt": <ms> }` | `{ workout, applied }`. Last write wins: an older `updatedAt` is ignored (`applied: false`) and `workout` is what's stored. `updatedAt` defaults to the server's clock. |

Table: `workouts(day TEXT PRIMARY KEY, type TEXT NULL, updated_at INTEGER)` — see `migrations/0001_init.sql` (it also adds the 2026-10-24 Pull workout).

## First-time setup on your Mac

Run these in Terminal. You only do this once.

1. **Make a free Cloudflare account** at <https://dash.cloudflare.com/sign-up> and confirm your email.
2. **Install the tools** (needs Node.js; if `node -v` fails, install it from <https://nodejs.org> first):
   ```sh
   cd ~/Desktop/Fun_Project/server
   npm install
   ```
3. **Log in** (a browser window opens; click *Allow*):
   ```sh
   npx wrangler login
   ```
4. **Create the database:**
   ```sh
   npx wrangler d1 create gym-tracker
   ```
   It prints a `database_id` like `1a2b3c4d-....`. Open `wrangler.jsonc` and replace `REPLACE_WITH_YOUR_DATABASE_ID` with it. Save.
5. **Create the table** in the online database:
   ```sh
   npx wrangler d1 migrations apply gym-tracker --remote
   ```
   Type `y` if asked.
6. **Make your secret token** and store it in Cloudflare:
   ```sh
   openssl rand -hex 32
   ```
   Copy the 64-character result and keep it in your password manager (Apple Passwords). Then:
   ```sh
   npx wrangler secret put API_TOKEN
   ```
   Paste the token when asked and press Enter. (If it asks to create the Worker first, say yes.)
7. **Deploy:**
   ```sh
   npx wrangler deploy
   ```
   It prints your address, e.g. `https://gym-tracker.<your-name>.workers.dev`.
8. **Open that address** in Safari, paste the token once, and you're in. On iPhone: Share → *Add to Home Screen* for an app-style icon.

To publish later changes to the website or API, run `npx wrangler deploy` again.

## iPhone widget (Scriptable, free)

1. Install **Scriptable** from the App Store.
2. In Scriptable tap **+**, name the script `GymTracker`, and paste in all of `scriptable/GymTracker.js`.
3. At the top of the script, set `SITE_URL` to your workers.dev address and `API_TOKEN` to your token. (Only on the phone — don't put the real token back into the repo.)
4. Tap ▶︎ to check the preview.
5. On the home screen: long-press → **Edit** → **+** → **Scriptable** → pick a size → **Add Widget**. Long-press the new widget → **Edit Widget** → *Script*: `GymTracker`. Tapping the widget opens your website.

## Local testing (optional)

```sh
cp .dev.vars.example .dev.vars     # throwaway token: local-dev-token
npm run db:migrate:local
npm run dev                        # http://localhost:8787
```

`.dev.vars` and `.wrangler/` are gitignored. Never commit a real token.
