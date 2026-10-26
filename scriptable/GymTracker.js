// Gym Tracker — iPhone home-screen widget for the free Scriptable app.
// The widget shows today's workout, your last session and how many times you
// went this month. Tapping it (with "When Interacting" set to "Run Script")
// opens a menu to log today right away or open the website.
//
// Fill in the two values below on your iPhone only. Never commit a real token.
const SITE_URL = "https://gym-tracker.YOUR-SUBDOMAIN.workers.dev";
const API_TOKEN = "PASTE-YOUR-API-TOKEN-HERE";

const TYPES = ["push", "pull", "leg", "upper", "lower"];
const LABEL = { push: "Push", pull: "Pull", leg: "Leg", upper: "Upper", lower: "Lower" };
// Fill color + a lighter/darker shade of the same hue for text on it (matches the website).
const FILL = {
  push: new Color("#b46c72"),  // Rose Gold
  pull: new Color("#5e7b9b"),  // Rackley
  leg: new Color("#6e2e34"),   // Puce Red
  upper: new Color("#ffc8cb"), // Light Red
  lower: new Color("#f5e6d1"), // Champagne
};
const INK = {
  push: new Color("#fff1f2"),
  pull: new Color("#eef3f8"),
  leg: new Color("#f7d9dc"),
  upper: new Color("#7a2e35"),
  lower: new Color("#6b4f2a"),
};
const BG = Color.dynamic(new Color("#ffffff"), new Color("#191d23"));
const TEXT = Color.dynamic(new Color("#15181d"), new Color("#eef1f5"));
const MUTED = Color.dynamic(new Color("#6b7280"), new Color("#9aa3af"));
const MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const REFRESH_MINUTES = 15; // a hint only: iOS decides when widgets actually refresh
const CACHE_FILE = "gym-tracker-cache.json";
const BASE = SITE_URL.replace(/\/$/, "");

function dayKey(d) {
  return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
}

function daysAgo(key) {
  const [y, m, d] = key.split("-").map(Number);
  const now = new Date();
  const n = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(y, m - 1, d)) / 86400000);
  return n === 1 ? "yesterday" : n + " days ago";
}

// ---- API ------------------------------------------------------------------

// Fetch all workouts; fall back to the last good copy when offline.
async function loadWorkouts() {
  const fm = FileManager.local();
  const cachePath = fm.joinPath(fm.documentsDirectory(), CACHE_FILE);
  try {
    const req = new Request(BASE + "/api/workouts");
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

// type: one of TYPES, or null to remove.
async function logToday(type) {
  const req = new Request(BASE + "/api/workouts/" + dayKey(new Date()));
  req.method = "PUT";
  req.headers = { Authorization: "Bearer " + API_TOKEN, "Content-Type": "application/json" };
  req.body = JSON.stringify({ type, updatedAt: Date.now() });
  req.timeoutInterval = 15;
  await req.loadJSON();
  if (req.response.statusCode !== 200) throw new Error("HTTP " + req.response.statusCode);
}

function summarize(workouts) {
  const now = new Date();
  const today = dayKey(now);
  const monthPrefix = today.slice(0, 8); // "YYYY-MM-"
  const before = Object.keys(workouts).filter((k) => k < today).sort();
  const lastKey = before.length ? before[before.length - 1] : null;
  const monthCount = Object.keys(workouts).filter((k) => k.startsWith(monthPrefix)).length;
  return {
    todayType: workouts[today] || null,
    lastType: lastKey ? workouts[lastKey] : null,
    lastAgo: lastKey ? daysAgo(lastKey) : null,
    monthLine: MONTHS[now.getMonth()] + " · " + monthCount + (monthCount === 1 ? " time" : " times"),
  };
}

// ---- Widget ---------------------------------------------------------------

function addText(stack, text, font, color) {
  const t = stack.addText(text);
  t.font = font;
  t.textColor = color;
  t.lineLimit = 1;
  t.minimumScaleFactor = 0.6;
  return t;
}

function addPill(stack, type, text, size) {
  const pill = stack.addStack();
  pill.backgroundColor = FILL[type];
  pill.cornerRadius = 6;
  pill.setPadding(2, 7, 2, 7);
  addText(pill, text, Font.boldSystemFont(size), INK[type]);
}

function buildWidget(result) {
  const w = new ListWidget();
  w.backgroundColor = BG;
  w.setPadding(14, 14, 14, 14);
  w.refreshAfterDate = new Date(Date.now() + REFRESH_MINUTES * 60 * 1000);

  addText(w, "GYM TRACKER", Font.heavySystemFont(11), MUTED);
  w.addSpacer(6);

  if (result.error) {
    addText(w, result.error, Font.semiboldSystemFont(14), TEXT);
    w.addSpacer();
    addText(w, "Check URL and token", Font.systemFont(11), MUTED);
    return w;
  }

  const s = summarize(result.workouts);

  addText(w, "Today", Font.mediumSystemFont(11), MUTED);
  w.addSpacer(2);
  if (s.todayType) addPill(w, s.todayType, "✓ " + LABEL[s.todayType], 17);
  else addText(w, "Rest day", Font.boldSystemFont(17), TEXT);
  w.addSpacer();

  addText(w, "Last session", Font.mediumSystemFont(11), MUTED);
  w.addSpacer(2);
  if (s.lastType) {
    const row = w.addStack();
    row.centerAlignContent();
    addPill(row, s.lastType, LABEL[s.lastType], 12);
    row.addSpacer(6);
    addText(row, s.lastAgo, Font.mediumSystemFont(11), MUTED);
  } else {
    addText(w, "None yet", Font.mediumSystemFont(12), TEXT);
  }
  w.addSpacer(6);

  addText(w, s.monthLine + (result.offline ? " · offline" : ""), Font.semiboldSystemFont(11), TEXT);
  return w;
}

// ---- Menu (when the widget is tapped, or ▶ is pressed in Scriptable) -------

async function showMenu(result) {
  const a = new Alert();
  a.title = "Gym Tracker";
  const todayType = result.workouts ? result.workouts[dayKey(new Date())] : null;
  a.message = result.error ? result.error : todayType ? "Today: " + LABEL[todayType] : "Nothing logged today";
  const actions = [];
  for (const t of TYPES) {
    a.addAction((t === todayType ? "✓ " : "Log ") + LABEL[t]);
    actions.push(() => log(t));
  }
  if (todayType) {
    a.addDestructiveAction("Remove today's " + LABEL[todayType]);
    actions.push(() => log(null));
  }
  a.addAction("Open website");
  actions.push(() => Safari.open(SITE_URL));
  a.addAction("Preview widget");
  actions.push(async () => buildWidget(await loadWorkouts()).presentMedium());
  a.addCancelAction("Close");

  const i = await a.presentSheet();
  if (i >= 0) await actions[i]();
}

async function log(type) {
  const done = new Alert();
  try {
    await logToday(type);
    done.title = type ? "Logged " + LABEL[type] : "Removed";
    done.message = "The widget updates within about " + REFRESH_MINUTES + " minutes (iOS decides).";
  } catch (e) {
    done.title = "Couldn't save";
    done.message = "Check your connection, URL and token.";
  }
  done.addAction("OK");
  await done.present();
}

const result = await loadWorkouts();
if (config.runsInWidget) {
  Script.setWidget(buildWidget(result));
} else {
  await showMenu(result);
}
Script.complete();
