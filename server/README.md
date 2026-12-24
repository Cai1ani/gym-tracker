# Gym Tracker server (Cloudflare Workers + D1)

One free Cloudflare Worker that:

- serves the website at `/` (from `public/`), and
- stores every workout in a D1 database behind a small API at `/api/...`.

The website and the Scriptable widget both read and write this one log. Setup and deploy steps are in the main `README.md`.

## API

Every request needs the header `Authorization: Bearer <API_TOKEN>`.

| Method | Path | Body | Returns |
| --- | --- | --- | --- |
| GET | `/api/workouts?since=<ms>` | — | `{ workouts: [{ day, type, updatedAt }], serverTime }`. Rows changed after `since` (all rows if left out). `type: null` means the workout was removed. |
| PUT | `/api/workouts/2026-10-24` | `{ "type": "push" \| "pull" \| "leg" \| "upper" \| "lower" \| null, "updatedAt": <ms> }` | `{ workout, applied }`. Last write wins: an older `updatedAt` is ignored (`applied: false`) and `workout` is what's stored. `updatedAt` defaults to the server's clock. |

| GET | `/api/weights?since=<ms>` | — | `{ weights: [{ day, kg, updatedAt }], serverTime }`. `kg: null` means the entry was removed. |
| PUT | `/api/weights/2026-10-24` | `{ "kg": 72.4 \| null, "updatedAt": <ms> }` | `{ weight, applied }`. Same last-write-wins rule. `kg` must be 20–400 and is stored to 0.1 kg. |

Tables (defined by the files in `migrations/`):

- `workouts(day TEXT PRIMARY KEY, type TEXT NULL, updated_at INTEGER)`; 0001 also adds the 2026-10-24 Pull workout
- `weights(day TEXT PRIMARY KEY, kg REAL NULL, updated_at INTEGER)`, at most one entry per day

## Adding a workout type

1. `TYPES` in `src/index.ts`
2. A new migration that rebuilds the table with the new `CHECK` list (copy `migrations/0002_upper_lower.sql`)
3. `LABEL`, the `<option>`s, the stat tile, the legend and the color variables in `public/index.html`
4. `TYPES`, `LABEL`, `FILL` and `INK` in `scriptable/GymTracker.js`

## Local testing

```sh
cp .dev.vars.example .dev.vars     # throwaway token: local-dev-token
npm run db:migrate:local
npm run dev                        # http://localhost:8787
```

`.dev.vars` and `.wrangler/` are gitignored. Never commit a real token.
