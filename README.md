# Gym Tracker (iPhone + Mac)

A SwiftUI app for marking gym days as **Leg**, **Push** or **Pull**, with a home-screen / desktop widget that can log today in one tap. Your log syncs between iPhone and Mac through your own iCloud account.

## What's in here

| Folder | What it is |
| --- | --- |
| `GymTracker/` | The app: calendar, stats, dropdown to log a day |
| `GymTrackerWidget/` | The widget (small, medium, large) with Leg / Push / Pull buttons |
| `Shared/` | Code used by both: the data model, iCloud store, colors, the "log today" action |
| `GymTracker.xcodeproj` | Open this in Xcode |

The one workout already logged on the website (Pull, Oct 24 2026) is imported automatically the first time the app opens.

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
