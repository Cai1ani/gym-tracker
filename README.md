# Gym Tracker

A small, free gym log. One shared log lives in your own Cloudflare account (Workers + D1, free plan). The website and the iPhone widget both read and write it.

## Features

**Website** (`https://gym-tracker.<your-name>.workers.dev`)
- Monthly calendar, Monday first. Tap a day to log **Push**, **Pull**, **Leg**, **Upper** or **Lower**.
- Logged days are filled with their workout's color.
- The header shows today's workout and your last session ("Last session: Pull · Oct 24 · 2 days ago").
- This month's totals: overall and per type.
- **Body weight**: log it on any day you weigh yourself (kg).
  - Days with a weight get a small dot in the calendar.
  - The Weight card shows your latest weight, the change over about 30 days, and a line chart (1M / 3M / 1Y / All).
- Works on iPhone. Use Safari → Share → **Add to Home Screen** for an app icon.
- Protected by your own API token, entered once per browser.

**iPhone widget** (free Scriptable app)
- Shows today's workout (or "Not yet"), your last session and how many times you went this month.
- Tap it to log today, remove today's entry, or open the website.

## Folders

| Folder | What it is |
| --- | --- |
| `server/` | Cloudflare Worker: the website (`public/`), the API (`src/`) and the database tables (`migrations/`). API details are in `server/README.md`. |
| `scriptable/` | The iPhone widget script |
| `GymTracker*`, `Shared/` | An earlier SwiftUI app (iCloud version), not in use |

## Setup (once, on a Mac)

You need Node.js (<https://nodejs.org>) and a free Cloudflare account. In Terminal, from `server/`:

```bash
npm install
npx wrangler login                                    # click Allow in the browser
npx wrangler d1 create gym-tracker                    # put the printed database_id in wrangler.jsonc
npx wrangler d1 migrations apply gym-tracker --remote
openssl rand -hex 32                                  # your token: save it in your password manager
npx wrangler secret put API_TOKEN                     # paste the token
npx wrangler deploy                                   # prints your website address
```

If Wrangler offers to add the database binding for you, say **no**: the binding must stay named `DB`.

## After pulling changes

From `server/`:

```bash
npx wrangler d1 migrations apply gym-tracker --remote   # does nothing if there's no new migration
npx wrangler deploy
```

If `scriptable/GymTracker.js` changed, paste it into Scriptable again.

## iPhone widget

1. Install **Scriptable** from the App Store, tap **+**, and paste in `scriptable/GymTracker.js`.
2. Set `SITE_URL` and `API_TOKEN` at the top. Do this on the phone only; never commit the real token.
3. Add a Scriptable widget to the home screen. Long-press it → **Edit Widget** → Script: `GymTracker`, **When Interacting: Run Script**.

iOS decides when widgets refresh (the script asks for every 15 minutes). The website is always up to date.

## Test locally (optional)

```bash
cp .dev.vars.example .dev.vars     # throwaway token: local-dev-token
npm run db:migrate:local
npm run dev                        # http://localhost:8787
```
