# Gym Tracker

A personal gym log that runs entirely on free infrastructure. Log each session as Push, Pull, Leg, Upper or Lower, track body weight over time, and check today's status from an iPhone home-screen widget. Everything syncs through one small API.

![Gym Tracker: calendar, weight chart and dark mode](docs/screenshots.png)

## Features

- **Monthly calendar.** Tap any day to log a workout type. Logged days take that type's color, and the month's totals appear above the calendar.
- **Last session at a glance.** The header shows today's workout and the most recent one before it, e.g. "Last session: Lower · Dec 26 · yesterday".
- **Body weight log.** Enter your weight on any day you weigh yourself.
  - The chart plots real dates, so gaps between weigh-ins stay visible.
  - Switch the range between 1M, 3M, 1Y and All.
  - The header shows your latest weight and the change over about 30 days.
- **iPhone widget** (free [Scriptable](https://scriptable.app) app).
  - Shows today's workout, your last session and this month's count.
  - Tap it to log today without opening the site.
- **Works offline.** The site and the widget show the last synced copy when there's no connection.
- **Mobile-first, light and dark mode.** Add it to the iPhone home screen as a web app.

## How it works

```mermaid
flowchart LR
  Site["Website<br/>(HTML + JS)"] -->|"fetch /api/*"| Worker
  Widget["iPhone widget<br/>(Scriptable)"] -->|HTTPS| Worker
  subgraph Cloudflare["Cloudflare (free plan)"]
    Worker["Worker<br/>TypeScript API +<br/>static assets"] --> D1[("D1<br/>SQLite")]
  end
```

- **One Worker serves both the website and the API.** Because they share an origin, there's no CORS to manage.
- **Sync is last-write-wins per day.**
  - Every change carries a client timestamp, and the server keeps the newest one.
  - Removing a workout stores a tombstone (`type = NULL`) instead of deleting the row, so the removal reaches every device.
  - Timestamps far in the future are rejected, so a device with a wrong clock can't lock a day.
- **Single-user auth.**
  - Every API call needs a bearer token stored as a Worker secret.
  - The server compares SHA-256 hashes of the two tokens with `timingSafeEqual`, so the check takes the same time whether the guess is close or not.
  - Each browser asks for the token once and keeps it in `localStorage`.
- **No frontend framework.** The site is a single HTML file with vanilla JS. The weight chart is drawn as hand-built SVG.
- **Schema changes go through D1 migrations.**
  - Example: adding Upper/Lower meant rebuilding the table, because SQLite can't alter a `CHECK` constraint in place.

## Tech stack

| Layer | Tools |
| --- | --- |
| API | Cloudflare Workers, TypeScript |
| Database | Cloudflare D1 (SQLite), SQL migrations |
| Website | HTML, CSS, vanilla JavaScript, SVG |
| Widget | Scriptable (JavaScript on iOS) |
| Tooling | Wrangler, npm |

## Project structure

```
server/
  src/index.ts        API: GET/PUT /api/workouts, GET/PUT /api/weights
  public/index.html   The website
  migrations/         D1 schema
  wrangler.jsonc      Worker and database config
scriptable/
  GymTracker.js       iPhone widget
GymTracker*, Shared/  Earlier SwiftUI prototype (iCloud), not in use
```

API details are in [`server/README.md`](server/README.md).

## Run it yourself

You need Node.js and a free Cloudflare account. From `server/`:

```bash
npm install
npx wrangler login
npx wrangler d1 create gym-tracker                    # put the printed database_id in wrangler.jsonc
npx wrangler d1 migrations apply gym-tracker --remote
openssl rand -hex 32                                  # generate a token and keep it safe
npx wrangler secret put API_TOKEN                     # paste the token
npx wrangler deploy                                   # prints your site's address
```

If Wrangler offers to add the database binding for you, decline: the binding must stay named `DB`.

**After pulling changes:** run `npx wrangler d1 migrations apply gym-tracker --remote`, then `npx wrangler deploy`.

**Local development:**

```bash
cp .dev.vars.example .dev.vars     # throwaway token: local-dev-token
npm run db:migrate:local
npm run dev                        # http://localhost:8787
```

### iPhone widget

1. In Scriptable, create a script and paste in `scriptable/GymTracker.js`.
2. Set `SITE_URL` and `API_TOKEN` at the top. Do this on the phone only; never commit a real token.
3. Add a Scriptable widget to the home screen. Then set Script to `GymTracker` and When Interacting to **Run Script**.
