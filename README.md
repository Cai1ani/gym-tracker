# Gym Tracker (iPhone + Mac)

Mark gym days as **Push**, **Pull**, **Leg**, **Upper** or **Lower**, and log your body weight whenever you weigh yourself (the website shows it as a chart). Everything is free: one shared log lives in your own Cloudflare account (Workers + D1, free plan), and the website, the iPhone widget and the Mac app all read and write it.

## What's in here

| Folder | What it is |
| --- | --- |
| `server/` | Cloudflare Worker: the website at `/` and the sync API at `/api/...`, backed by a D1 database |
| `scriptable/` | iPhone home-screen widget for the free Scriptable app |
| `GymTracker/` | The SwiftUI app: calendar, stats, dropdown to log a day |
| `GymTrackerWidget/` | The app's widget (small, medium, large) with Leg / Push / Pull buttons |
| `Shared/` | Code used by both: the data model, store, colors, the "log today" action |
| `GymTracker.xcodeproj` | Open this in Xcode |

> **Status:** the website, API and Scriptable widget use Cloudflare. The SwiftUI app still uses iCloud and will be switched to the Cloudflare API next (see `HANDOFF.md`).

## A. Test on your Mac first (optional, no Cloudflare needed)

In Terminal:

```bash
cd ~/Desktop/Fun_Project/server
npm install
cp .dev.vars.example .dev.vars     # throwaway token: local-dev-token
npm run db:migrate:local           # type y if asked
npm run dev
```

Open <http://localhost:8787>, paste `local-dev-token`, and you should see Pull on Oct 24. Press **Control + C** in Terminal to stop.

If `npm` is not found, install Node.js (LTS) from <https://nodejs.org> first.

## B. Put it online (Cloudflare, free)

Run each line in Terminal, from `~/Desktop/Fun_Project/server`:

1. Log in (a browser window opens; click **Allow**). Use the Cloudflare account you already have, or make one at <https://dash.cloudflare.com/sign-up>.
   ```bash
   npx wrangler login
   ```
2. Create the database:
   ```bash
   npx wrangler d1 create gym-tracker
   ```
   Copy the `database_id` it prints into `server/wrangler.jsonc` (replacing the id that's there), and save. If Wrangler offers to add the binding for you, say **no**: the binding must stay named `DB`. (The id isn't secret; it's fine to commit.)
3. Create the tables and add the Oct 24 workout:
   ```bash
   npx wrangler d1 migrations apply gym-tracker --remote
   ```
4. Make your token and save it in your password manager:
   ```bash
   openssl rand -hex 32
   ```
   Then store it in Cloudflare (paste it when asked):
   ```bash
   npx wrangler secret put API_TOKEN
   ```
5. Deploy:
   ```bash
   npx wrangler deploy
   ```
   It prints your address, like `https://gym-tracker.<your-name>.workers.dev`. Open it, paste the token once, and log away. On iPhone, Safari → **Share** → **Add to Home Screen** gives it an app icon.

API details are in `server/README.md`.

### Updating after a change

After pulling new changes from GitHub, in `~/Desktop/Fun_Project/server`:

```bash
npx wrangler d1 migrations apply gym-tracker --remote   # only does something if there's a new migration
npx wrangler deploy
```

If `scriptable/GymTracker.js` changed, paste the new version into Scriptable again and fill in `SITE_URL` and `API_TOKEN` again.

## C. iPhone widget (Scriptable, free)

The widget shows today's workout, your last session and how many times you went this month. Tapping it opens a menu to log today (Push / Pull / Leg / Upper / Lower), remove today's entry, or open the website.

1. Install **Scriptable** from the App Store.
2. In Scriptable tap **+**, name it `GymTracker`, and paste in everything from `scriptable/GymTracker.js`.
3. Set `SITE_URL` and `API_TOKEN` at the top of the script to your address and token. Do this only on the phone; never commit the real token.
4. Tap ▶︎: the menu appears. Pick **Preview widget** to see it.
5. Home screen: long-press → **Edit** → **+** → **Scriptable** → pick a size → **Add Widget**. Long-press it → **Edit Widget** → Script: `GymTracker`, **When Interacting: Run Script**.

iOS decides when widgets refresh. The script asks for every 15 minutes, but after logging it can take a while for the widget to catch up; the website is always current.

## D. SwiftUI app (Xcode)

The steps below are for the current iCloud version of the app.

## 1. Install Xcode

Install **Xcode** from the Mac App Store (free, around 10 GB), open it once, and let it install its components. Then, in Terminal:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

## 2. Try it in the Simulator (no Apple account needed)

1. Double-click `GymTracker.xcodeproj`.
2. At the top of the window, pick the **GymTracker** scheme and an iPhone simulator.
3. Press **⌘R**.

Without a signing team, the app saves locally only (no iCloud), which is fine for testing. To add the widget, long-press the Simulator home screen → **Edit** → **Add Widget** → **Gym Tracker**.

## 3. Turn on iCloud sync and install on your iPhone

1. In Xcode, select the **GymTracker** project in the left sidebar → **Build Settings** of the project → search `GYM_BUNDLE_ID` and change `com.czzzzzz.GymTracker` to something unique to you (for example `com.yourname.GymTracker`). The App Group and iCloud container names follow from it automatically.
2. Select the **GymTracker** target → **Signing & Capabilities** → set **Team** to your Apple ID (Xcode → Settings → Accounts to add it). Do the same for the **GymTrackerWidgetExtension** target.
3. Still under Signing & Capabilities, confirm Xcode shows **iCloud** (CloudKit, with your container ticked), **App Groups**, and **Push Notifications / Background Modes → Remote notifications** with no red errors. If the iCloud container is missing, press the **+** under Containers and add `iCloud.<your bundle id>`.
4. Plug in your iPhone, choose it as the run destination, press **⌘R**. The first time, approve the developer on the phone under **Settings → General → VPN & Device Management**.
5. For the Mac: choose **My Mac** as the destination and press **⌘R**. Mac widgets are added from Notification Center (click the date in the menu bar → **Edit Widgets**) or by right-clicking the desktop.

Both devices must be signed in to the same iCloud account, with iCloud Drive turned on.

**Free Apple ID vs paid:** a free Apple ID works, but apps installed that way stop opening after 7 days until you run them from Xcode again. iCloud (CloudKit) also generally needs the paid Apple Developer Program ($99/year). Without it, use the app without iCloud: everything works, it just doesn't sync between devices. If Xcode shows a signing error about iCloud or Push Notifications with a free Apple ID, remove the **iCloud** and **Push Notifications** capabilities from the GymTracker target (the **×** on each capability) and run again; the app falls back to saving on the device.

## How syncing works

- The app and the widget share one database file in an App Group folder.
- The app mirrors that database to your private iCloud database (CloudKit), so it survives deleting the app and shows up on your other devices.
- Tapping a widget button writes straight to the shared database; the app uploads it to iCloud the next time it runs. Changes made on your other device reach the widget after the app has synced them in (opening the app once is enough).
