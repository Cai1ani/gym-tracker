// Gym Tracker — iPhone home-screen widget for the free Scriptable app.
// Shows today's status, the next workout in the Push → Pull → Leg rotation,
// and how many workouts you've logged this month. Tap it to open the website.
//
// Fill in the two values below on your iPhone only. Never commit a real token.
const SITE_URL = "https://gym-tracker.YOUR-SUBDOMAIN.workers.dev";
const API_TOKEN = "PASTE-YOUR-API-TOKEN-HERE";

const LABEL = { leg: "Leg", push: "Push", pull: "Pull" };
const NEXT = { push: "pull", pull: "leg", leg: "push" };
const COLOR = {
  leg: Color.dynamic(new Color("#2f5bd3"), new Color("#6f93ff")),
  push: Color.dynamic(new Color("#e0473b"), new Color("#ff7468")),
  pull: Color.dynamic(new Color("#16946f"), new Color("#3fcf9f")),
};
const BG = Color.dynamic(new Color("#ffffff"), new Color("#191d23"));
const INK = Color.dynamic(new Color("#15181d"), new Color("#eef1f5"));
const MUTED = Color.dynamic(new Color("#6b7280"), new Color("#9aa3af"));
const CACHE_FILE = "gym-tracker-cache.json";

function dayKey(d) {
  return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
}

// Fetch all workouts; fall back to the last good copy when offline.
async function loadWorkouts() {
  const fm = FileManager.local();
  const cachePath = fm.joinPath(fm.documentsDirectory(), CACHE_FILE);
  try {
    const req = new Request(SITE_URL.replace(/\/$/, "") + "/api/workouts");
    req.headers = { Authorization: "Bearer " + API_TOKEN };
    req.timeoutInterval = 15;
    const data = await req.loadJSON();
    if (req.response.statusCode === 401) return { error: "Token not accepted" };
    if (req.response.statusCode !== 200 || !data.workouts) throw new Error("HTTP " + req.response.statusCode);
    const map = {};
    for (const w of data.workouts) if (LABEL[w.type]) map[w.day] = w.type;
    fm.writeString(cachePath, JSON.stringify(map));
    return { workouts: map };
  } catch (e) {
    if (fm.fileExists(cachePath)) return { workouts: JSON.parse(fm.readString(cachePath)), offline: true };
    return { error: "Can't reach server" };
  }
}

function summarize(workouts) {
  const now = new Date();
  const today = dayKey(now);
  const monthPrefix = today.slice(0, 8); // "YYYY-MM-"
  const past = Object.keys(workouts).filter((k) => k <= today).sort();
  const last = past.length ? workouts[past[past.length - 1]] : null;
  return {
    todayType: workouts[today] || null,
    // If today is logged, "up next" is for the next session after today's.
    next: last ? NEXT[last] : "push",
    monthCount: Object.keys(workouts).filter((k) => k.startsWith(monthPrefix)).length,
    monthName: now.toLocaleDateString("en-US", { month: "long" }),
  };
}

function addText(stack, text, font, color) {
  const t = stack.addText(text);
  t.font = font;
  t.textColor = color;
  t.lineLimit = 1;
  t.minimumScaleFactor = 0.6;
  return t;
}

function buildWidget(result) {
  const w = new ListWidget();
  w.backgroundColor = BG;
  w.url = SITE_URL;
  w.setPadding(14, 14, 14, 14);
  // Ask iOS to refresh in about 30 minutes (iOS decides the exact time).
  w.refreshAfterDate = new Date(Date.now() + 30 * 60 * 1000);

  addText(w, "GYM TRACKER", Font.heavySystemFont(11), MUTED);
  w.addSpacer(6);

  if (result.error) {
    addText(w, result.error, Font.semiboldSystemFont(14), INK);
    w.addSpacer();
    addText(w, "Check URL and token", Font.systemFont(11), MUTED);
    return w;
  }

  const s = summarize(result.workouts);
  const large = config.widgetFamily !== "small";

  // Today
  addText(w, "Today", Font.mediumSystemFont(11), MUTED);
  if (s.todayType) {
    addText(w, "✓ " + LABEL[s.todayType], Font.boldSystemFont(large ? 24 : 20), COLOR[s.todayType]);
  } else {
    addText(w, "Rest day", Font.boldSystemFont(large ? 24 : 20), INK);
  }
  w.addSpacer();

  // Up next + month count
  const row = w.addStack();
  row.centerAlignContent();
  const left = row.addStack();
  left.layoutVertically();
  addText(left, "Up next", Font.mediumSystemFont(11), MUTED);
  addText(left, LABEL[s.next], Font.boldSystemFont(16), COLOR[s.next]);
  row.addSpacer();
  const right = row.addStack();
  right.layoutVertically();
  addText(right, large ? s.monthName : "Month", Font.mediumSystemFont(11), MUTED);
  addText(right, String(s.monthCount), Font.boldSystemFont(16), INK);

  if (result.offline) {
    w.addSpacer(4);
    addText(w, "Offline · last saved copy", Font.systemFont(9), MUTED);
  }
  return w;
}

const result = await loadWorkouts();
const widget = buildWidget(result);

if (config.runsInWidget) {
  Script.setWidget(widget);
} else {
  // Running inside the Scriptable app: show a preview.
  await widget.presentSmall();
}
Script.complete();
