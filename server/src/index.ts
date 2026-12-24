// Gym Tracker API on Cloudflare Workers + D1.
//
// Static files in public/ (the website) are served by the assets binding before
// this code runs, so this Worker only sees /api/* and unknown paths.
//
//   GET /api/workouts?since=<ms>   rows changed after `since` (all rows if omitted),
//                                  tombstones included as type: null
//   PUT /api/workouts/:day         body { type: "push"|"pull"|"leg"|"upper"|"lower"|null, updatedAt?: ms }
//   GET /api/weights?since=<ms>    same, tombstones included as kg: null
//   PUT /api/weights/:day          body { kg: number|null, updatedAt?: ms }
//
// Both logs keep one row per day with last-write-wins on updatedAt.
// Every /api request needs `Authorization: Bearer <API_TOKEN>`.

export interface Env {
  DB: D1Database;
  API_TOKEN: string;
}

// Adding a type? Also add a migration that updates the CHECK on workouts.type.
const TYPES: readonly string[] = ["push", "pull", "leg", "upper", "lower"];
const MIN_KG = 20;
const MAX_KG = 400;

type Value = string | number | null;

// One per-day log. `table` and `column` are constants, never user input, so
// they are safe to put into SQL.
interface Log {
  table: string;
  column: string;   // value column in D1
  field: string;    // name of the value in the JSON body and responses
  list: string;     // key of the array in GET responses
  item: string;     // key of the row in PUT responses
  parse(v: unknown): { ok: true; value: Value } | { ok: false };
}

const LOGS: Record<string, Log> = {
  workouts: {
    table: "workouts",
    column: "type",
    field: "type",
    list: "workouts",
    item: "workout",
    parse: (v) => (v === null || (typeof v === "string" && TYPES.includes(v)) ? { ok: true, value: v } : { ok: false }),
  },
  weights: {
    table: "weights",
    column: "kg",
    field: "kg",
    list: "weights",
    item: "weight",
    parse: (v) =>
      v === null
        ? { ok: true, value: null }
        : typeof v === "number" && Number.isFinite(v) && v >= MIN_KG && v <= MAX_KG
          ? { ok: true, value: Math.round(v * 10) / 10 } // stored to 0.1 kg
          : { ok: false },
  },
};

interface Row {
  day: string;
  value: Value;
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
      const m = url.pathname.match(/^\/api\/(workouts|weights)(?:\/([^/]+))?$/);
      if (!m) return json({ error: "not_found" }, 404);
      const log = LOGS[m[1]];
      if (m[2] === undefined) {
        if (request.method !== "GET") return methodNotAllowed("GET");
        return await listRows(log, url, env);
      }
      if (request.method !== "PUT") return methodNotAllowed("PUT");
      return await putRow(log, decodeURIComponent(m[2]), request, env);
    } catch (err) {
      console.error(err);
      return json({ error: "server_error" }, 500);
    }
  },
} satisfies ExportedHandler<Env>;

async function listRows(log: Log, url: URL, env: Env): Promise<Response> {
  const sinceParam = url.searchParams.get("since");
  const since = sinceParam === null ? -1 : Number(sinceParam);
  if (!Number.isFinite(since)) return json({ error: "bad_since" }, 400);

  const serverTime = Date.now();
  const { results } = await env.DB.prepare(
    `SELECT day, ${log.column} AS value, updated_at FROM ${log.table} WHERE updated_at > ? ORDER BY day`,
  )
    .bind(since)
    .all<Row>();

  return json({ [log.list]: results.map((r) => toApi(log, r)), serverTime });
}

async function putRow(log: Log, day: string, request: Request, env: Env): Promise<Response> {
  if (!isValidDay(day)) return json({ error: "bad_day" }, 400);

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return json({ error: "bad_json" }, 400);
  }
  if (typeof body !== "object" || body === null || !(log.field in body)) {
    return json({ error: "missing_" + log.field }, 400);
  }
  const fields = body as Record<string, unknown>;
  const parsed = log.parse(fields[log.field]);
  if (!parsed.ok) return json({ error: "bad_" + log.field }, 400);
  const value = parsed.value;

  const now = Date.now();
  let ts = now;
  const updatedAt = fields.updatedAt;
  if (updatedAt !== undefined) {
    if (typeof updatedAt !== "number" || !Number.isInteger(updatedAt) || updatedAt < 0) {
      return json({ error: "bad_updated_at" }, 400);
    }
    if (updatedAt > now + MAX_CLOCK_SKEW_MS) return json({ error: "updated_at_in_future" }, 400);
    ts = updatedAt;
  }

  // Last write wins: only overwrite when the incoming change is newer.
  await env.DB.prepare(
    `INSERT INTO ${log.table} (day, ${log.column}, updated_at) VALUES (?1, ?2, ?3)
     ON CONFLICT(day) DO UPDATE SET ${log.column} = excluded.${log.column}, updated_at = excluded.updated_at
     WHERE excluded.updated_at > ${log.table}.updated_at`,
  )
    .bind(day, value, ts)
    .run();

  const row = await env.DB.prepare(`SELECT day, ${log.column} AS value, updated_at FROM ${log.table} WHERE day = ?`)
    .bind(day)
    .first<Row>();

  // `applied: false` means a newer change was already stored; the returned row is the winner.
  return json({ [log.item]: toApi(log, row!), applied: row!.updated_at === ts && row!.value === value });
}

function toApi(log: Log, r: Row) {
  return { day: r.day, [log.field]: r.value, updatedAt: r.updated_at };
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
