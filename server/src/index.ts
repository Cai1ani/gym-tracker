// Gym Tracker API on Cloudflare Workers + D1.
//
// Static files in public/ (the website) are served by the assets binding before
// this code runs, so this Worker only sees /api/* and unknown paths.
//
//   GET /api/workouts?since=<ms>   rows changed after `since` (all rows if omitted),
//                                  tombstones included as type: null
//   PUT /api/workouts/:day         body { type: "push"|"pull"|"leg"|"upper"|"lower"|null, updatedAt?: ms }
//                                  last-write-wins on updatedAt
//
// Every /api request needs `Authorization: Bearer <API_TOKEN>`.

export interface Env {
  DB: D1Database;
  API_TOKEN: string;
}

type WorkoutType = "push" | "pull" | "leg" | "upper" | "lower";
// Adding a type? Also add a migration that updates the CHECK on workouts.type.
const TYPES: readonly string[] = ["push", "pull", "leg", "upper", "lower"];

interface Row {
  day: string;
  type: WorkoutType | null;
  updated_at: number;
}

const DAY_RE = /^\d{4}-\d{2}-\d{2}$/;
// Reject timestamps far in the future so one device with a wrong clock can't
// make a day impossible to change from the others.
const MAX_CLOCK_SKEW_MS = 24 * 60 * 60 * 1000;

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (!url.pathname.startsWith("/api/")) return json({ error: "not_found" }, 404);

    if (!(await authorized(request, env))) return json({ error: "unauthorized" }, 401);

    try {
      if (url.pathname === "/api/workouts") {
        if (request.method !== "GET") return methodNotAllowed("GET");
        return await listWorkouts(url, env);
      }
      const m = url.pathname.match(/^\/api\/workouts\/([^/]+)$/);
      if (m) {
        if (request.method !== "PUT") return methodNotAllowed("PUT");
        return await putWorkout(decodeURIComponent(m[1]), request, env);
      }
      return json({ error: "not_found" }, 404);
    } catch (err) {
      console.error(err);
      return json({ error: "server_error" }, 500);
    }
  },
} satisfies ExportedHandler<Env>;

async function listWorkouts(url: URL, env: Env): Promise<Response> {
  const sinceParam = url.searchParams.get("since");
  const since = sinceParam === null ? -1 : Number(sinceParam);
  if (!Number.isFinite(since)) return json({ error: "bad_since" }, 400);

  const serverTime = Date.now();
  const { results } = await env.DB.prepare(
    "SELECT day, type, updated_at FROM workouts WHERE updated_at > ? ORDER BY day",
  )
    .bind(since)
    .all<Row>();

  return json({ workouts: results.map(toApi), serverTime });
}

async function putWorkout(day: string, request: Request, env: Env): Promise<Response> {
  if (!isValidDay(day)) return json({ error: "bad_day" }, 400);

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return json({ error: "bad_json" }, 400);
  }
  if (typeof body !== "object" || body === null || !("type" in body)) {
    return json({ error: "missing_type" }, 400);
  }
  const { type, updatedAt } = body as { type: unknown; updatedAt?: unknown };
  if (type !== null && !(typeof type === "string" && TYPES.includes(type))) {
    return json({ error: "bad_type" }, 400);
  }

  const now = Date.now();
  let ts = now;
  if (updatedAt !== undefined) {
    if (typeof updatedAt !== "number" || !Number.isInteger(updatedAt) || updatedAt < 0) {
      return json({ error: "bad_updated_at" }, 400);
    }
    if (updatedAt > now + MAX_CLOCK_SKEW_MS) return json({ error: "updated_at_in_future" }, 400);
    ts = updatedAt;
  }

  // Last write wins: only overwrite when the incoming change is newer.
  await env.DB.prepare(
    `INSERT INTO workouts (day, type, updated_at) VALUES (?1, ?2, ?3)
     ON CONFLICT(day) DO UPDATE SET type = excluded.type, updated_at = excluded.updated_at
     WHERE excluded.updated_at > workouts.updated_at`,
  )
    .bind(day, type, ts)
    .run();

  const row = await env.DB.prepare("SELECT day, type, updated_at FROM workouts WHERE day = ?")
    .bind(day)
    .first<Row>();

  // `applied: false` means a newer change was already stored; `workout` is the winner.
  return json({ workout: toApi(row!), applied: row!.updated_at === ts && row!.type === type });
}

function toApi(r: Row) {
  return { day: r.day, type: r.type, updatedAt: r.updated_at };
}

function isValidDay(day: string): boolean {
  if (!DAY_RE.test(day)) return false;
  const [y, m, d] = day.split("-").map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  return date.getUTCFullYear() === y && date.getUTCMonth() === m - 1 && date.getUTCDate() === d;
}

async function authorized(request: Request, env: Env): Promise<boolean> {
  if (!env.API_TOKEN) return false; // secret not set: refuse everything
  const header = request.headers.get("Authorization") ?? "";
  const match = header.match(/^Bearer\s+(.+)$/i);
  if (!match) return false;
  // Hash both sides so the comparison is constant-time and length-independent.
  const enc = new TextEncoder();
  const [a, b] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(match[1].trim())),
    crypto.subtle.digest("SHA-256", enc.encode(env.API_TOKEN)),
  ]);
  return crypto.subtle.timingSafeEqual(a, b);
}

function methodNotAllowed(allow: string): Response {
  return json({ error: "method_not_allowed" }, 405, { Allow: allow });
}

function json(data: unknown, status = 200, headers: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", ...headers },
  });
}
