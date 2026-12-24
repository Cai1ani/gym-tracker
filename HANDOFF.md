# Gym Tracker：交接文件

給接手的 Claude Code 雲端 session。先讀完這份，再開始動手。

## 1. 專案簡介

一個記錄「哪天有去健身房」的工具，每次標記為 **Leg / Push / Pull** 其中一種（PPL 分化，輪替順序 Push → Pull → Leg → Push）。

使用者：一個人自用。裝置：**Mac** 和 **iPhone 14**（iOS 17 以上）。
**最重要的限制：全部要免費。** 不訂閱 Apple Developer Program（$99/年），所以**不能用 iCloud / CloudKit**，也不能依賴付費帳號才有的功能。

### 技術架構（目前在 repo 裡的）

| 部分 | 技術 | 位置 |
| --- | --- | --- |
| App（iPhone + Mac 同一個 multiplatform target） | SwiftUI + SwiftData，iOS 17 / macOS 14 | `GymTracker/` |
| Widget（small / medium / large，可按的按鈕） | WidgetKit + AppIntents | `GymTrackerWidget/` |
| 共用程式碼（兩個 target 都編譯） | 資料模型、儲存、顏色、日期、「記錄今天」的 AppIntent | `Shared/` |
| Xcode 專案 | 手寫的 `project.pbxproj`（objectVersion 77，資料夾是 synchronized groups：在資料夾裡新增 .swift 檔會自動加進 target，不用改 pbxproj） | `GymTracker.xcodeproj/` |
| 舊網站（claude.ai artifact 版） | 單一 HTML，資料存在 claude.ai 的 artifact 資料庫 | `web/claude-artifact-version.html`（參考用的副本） |

重點檔案：
- `Shared/WorkoutStore.swift`：建立 `ModelContainer`（App Group 共用，app 端目前開 CloudKit）、讀寫、`upNext`、`counts`、一次性匯入舊網站紀錄
- `Shared/Workout.swift`：`@Model Workout { day: "YYYY-MM-DD", typeRaw, updatedAt }`
- `Shared/LogWorkoutIntent.swift`：widget 按鈕觸發，記錄今天；按已記錄的同一種會清除
- `Shared/Day.swift`：日期 key（本地時區 `YYYY-MM-DD`）、月曆格子（星期一開頭）
- `GymTracker/ContentView.swift`：主畫面（月曆、統計、下拉選單、記錄 / 更新 / 刪除）
- `GymTrackerWidget/GymTrackerWidget.swift`：Timeline provider 和三種尺寸的 widget
- Build setting `GYM_BUNDLE_ID`（預設 `com.czzzzzz.GymTracker`），App Group = `group.$(GYM_BUNDLE_ID)`，透過 Info.plist 的 `GymAppGroup` 給程式讀

## 2. 新計畫（已決定）

1. **Cloudflare 存資料**，取代 iCloud。Cloudflare Worker + D1（免費方案）。
2. **網站放在同一個 Worker 上**（例如 `https://gym-tracker.<subdomain>.workers.dev/`）。claude.ai artifact 的 CSP 禁止對外 fetch，所以網站不能留在 claude.ai。Worker 在 `/` 回傳 HTML，在 `/api/*` 提供 API，同源就不用處理 CORS。
3. **Mac app + Mac widget 改成讀寫 Cloudflare**，拿掉 CloudKit。本地保留 SwiftData 當快取（離線也能用），背景和 Cloudflare 同步。
4. **iPhone 用 Scriptable widget**（App Store 免費 app），用 JavaScript 讀 Cloudflare API 顯示狀態，點 widget 打開網站記錄。不會有免費 Apple ID 的 7 天過期問題。
   - iPhone 版 SwiftUI app 保留在 repo 裡（同一個 target），使用者之後若想裝、能接受每 7 天重裝也可以用，但不是主要方案。

### 建議的 API 設計（還沒實作，可以調整）

D1 table：
```sql
CREATE TABLE workouts (
  day TEXT PRIMARY KEY,          -- 'YYYY-MM-DD'
  type TEXT,                     -- 'leg' | 'push' | 'pull'；NULL 表示已刪除（tombstone，讓刪除也能同步）
  updated_at INTEGER NOT NULL    -- Unix ms，last-write-wins
);
```
需要的種子資料：`('2026-10-24', 'pull', ...)`（舊網站上唯一一筆紀錄）。

Endpoints（全部要 `Authorization: Bearer <API_TOKEN>`，token 用 `wrangler secret put API_TOKEN` 設定）：
- `GET /api/workouts?since=<ms>`：回傳 `updated_at > since` 的所有列（含 tombstone）；不帶 `since` 就回傳全部
- `PUT /api/workouts/:day`，body `{ "type": "push" | null, "updatedAt": <ms> }`：只有 `updatedAt` 比現有的新才寫入
- `GET /`：網站 HTML。網站第一次打開時請使用者輸入 token，存在 localStorage

Swift 端：
- `Workout` 改成 `type` 可為 nil（tombstone）+ `needsUpload: Bool`；不用 CloudKit 之後可以加 `@Attribute(.unique) day`
- 新增 `Shared/SyncClient.swift`：先上傳 `needsUpload` 的列，再用 `since` 拉下來合併（`updatedAt` 新的贏）
- API 網址和 token 放在 **`Shared/Secrets.swift`（已在 .gitignore）**，repo 裡放 `Shared/Secrets.example.swift` 當範本。注意：兩個檔不能同時存在於 `Shared/`，否則重複定義；範本可以放在別的資料夾或用註解包起來
- Widget 的 Timeline provider 先同步再讀本地；`LogWorkoutIntent` 寫入本地後立刻嘗試上傳
- Entitlements：拿掉 iCloud（`icloud-container-identifiers`、`icloud-services`）、`aps-environment`、`com.apple.developer.aps-environment`；`GymTracker/Info.plist` 拿掉 `UIBackgroundModes`。保留 App Groups。`GymTrackerWidget/GymTrackerWidget-macOS.entitlements` 要加 `com.apple.security.network.client`（Mac widget 在 sandbox 裡要連網）
- `WorkoutStore.makeContainer` 拿掉 `.private(...)` CloudKit 設定
- `WorkoutStore.importWebsiteLogOnce` 可以刪掉，改由 D1 種子資料提供

### 2026-10-26 更新的決定

- 已上線：`https://gym-tracker.tcjyn0128.workers.dev`（使用者可能會改 workers.dev subdomain）。
- 種類改成 Push / Pull / Leg / Upper / Lower。拿掉 Up next 輪替，改顯示 Today + Last session（今天以前最近一次）。
- 顏色用使用者給的色票（Rose Gold / Rackley / Puce Red / Light Red / Champagne），格子塗滿，字用同色系深淺；空的日子維持黑白。深色模式先不管。
- Scriptable widget：點擊執行腳本，跳出記錄選單；refresh hint 15 分鐘。
- Mac：先不做。候選方案是 Übersicht 桌面 widget（每分鐘更新、可按），加上 macOS 內建的「iPhone widget 放 Mac 桌面」。Swift App 暫時保留不動，之後可能刪掉。

### 體重紀錄（新增）

- 網站：在選取日期的卡片裡記錄體重（kg，一天一筆，可刪除）；有體重的日子在月曆角落有小點；新的 Weight 卡片有折線圖（1M / 3M / 1Y / All，橫軸照真實日期）。
- 後台：`weights` 資料表（migration 0003），`GET/PUT /api/weights`，同步規則跟 workouts 一樣。
- 小工具不顯示體重。小工具沒有記錄時改顯示 `Not yet`。

## 3. 目前進度

| 部分 | 狀態 | 說明 |
| --- | --- | --- |
| claude.ai 網站（英文版） | 完成 | https://claude.ai/artifact/7J421q8Rc3F4qbiRRDBZEc ，資料庫有 1 筆：2026-10-24 Pull。之後會被 Cloudflare 版取代 |
| SwiftUI app + widget（iCloud 版） | 部分完成 | 程式碼完成。iPhone Simulator（iPhone 14, iOS 26.5）和 macOS 都 **BUILD SUCCEEDED**，0 warning（Mac 是用 `CODE_SIGNING_ALLOWED=NO` 編的）。**還沒實際在 Simulator 執行過**，widget 也還沒測 |
| Cloudflare Worker + D1 | 完成（未部署） | `server/`，`wrangler dev` 本地測過 API（auth、LWW、tombstone、輸入驗證）。部署要使用者在 Mac 上做 |
| Cloudflare 上的網站 | 完成（未部署） | `server/public/index.html`，iPhone 寬度、深淺色都用 Playwright 測過 |
| App / widget 改用 Cloudflare 同步 | 還沒開始 | 見上面的 Swift 端設計 |
| Scriptable iPhone widget | 完成（未在 iPhone 上測） | `scriptable/GymTracker.js` |

### 這次對話建立 / 修改的檔案

全部都是新建的：`GymTracker.xcodeproj/project.pbxproj`、`GymTracker/`（`GymTrackerApp.swift`、`ContentView.swift`、`Info.plist`、兩個 entitlements、`Assets.xcassets` 含產生的 app icon）、`GymTrackerWidget/`（`GymTrackerWidget.swift`、`Info.plist`、兩個 entitlements）、`Shared/` 六個 .swift 檔、`README.md`（iCloud 版的安裝說明，改完 Cloudflare 要更新）、`HANDOFF.md`、`.gitignore`、`web/claude-artifact-version.html`。

## 4. 建議的下一步（依序）

1. **Cloudflare Worker + D1**（雲端可完整完成）：在 `server/` 建立 `wrangler.jsonc`、`src/index.ts`、`migrations/0001_init.sql`（含種子資料）。用 `wrangler dev` 在本地測 API。
2. **網站**（雲端可完整完成）：Worker 在 `/` 回傳網站；功能和 `web/claude-artifact-version.html` 一樣（英文介面、月曆、Leg/Push/Pull 下拉選單、統計、Up next）。手機寬度要好用，加 `apple-touch-icon` 方便加入 iPhone 主畫面。
3. **Scriptable 腳本**（雲端可完整完成）：`scriptable/GymTracker.js`。顯示今天狀態、下次輪到哪個、本月次數；點擊打開網站。網址和 token 放在腳本最上面讓使用者自己填，不要 commit 真的 token。
4. **Swift 改用 Cloudflare**（雲端只能寫程式碼，不能編譯）：照第 2 節的 Swift 端設計改。
5. **更新 `README.md`**：改成 Cloudflare 版的設定步驟（部署、填 token、Xcode 免費簽章、Scriptable 設定）。
6. **回到使用者的 Mac**：部署 Worker、編譯並測試 app 和 widget（見第 6 節）。

## 5. 雲端環境的限制

- 雲端是 **Linux，沒有 Xcode**，不能編譯或執行 Swift / SwiftUI / WidgetKit，也沒有 iOS Simulator。Swift 的部分只能寫程式碼，**編譯和測試要回到使用者的 Mac 上做**。寫 Swift 時請特別小心型別和 API 版本（iOS 17 / macOS 14），並在交接時列出「未編譯驗證」的檔案。
- **Cloudflare Worker、網站、Scriptable 腳本可以在雲端完整完成**：`npm`、`wrangler dev`、型別檢查、本地 API 測試都可以跑。
- 雲端**沒有使用者的 Cloudflare 登入**，所以**不能部署**（`wrangler deploy`、`wrangler d1 create`、`wrangler secret put` 都要在 Mac 上由使用者做）。

## 6. 需要使用者手動處理的事

- **Cloudflare 帳號**：到 https://dash.cloudflare.com/sign-up 註冊免費帳號，然後在 Mac 上跑 `npx wrangler login`，在瀏覽器按 Allow。
- **部署**：在 Mac 上 `wrangler d1 create`（把產生的 `database_id` 填進 `wrangler.jsonc`）、套用 migration、`wrangler secret put API_TOKEN`、`wrangler deploy`。
- **API token**：自己產生一串長的隨機字串（例如 `openssl rand -hex 32`），填到：Cloudflare secret、`Shared/Secrets.swift`、Scriptable 腳本、網站第一次打開時的輸入框。
- **Xcode 簽章**：兩個 target 的 Signing & Capabilities 都選自己的 Personal Team（免費 Apple ID）。`GYM_BUNDLE_ID` 可能要改成獨一無二的值。
- **`xcode-select`**：目前系統還指向 Command Line Tools，要跑 `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`（需要密碼）。

### 絕對不能 commit 的東西

- `API_TOKEN` 的真實值（不論在 `.dev.vars`、`.env`、`Shared/Secrets.swift`、`scriptable/config.local.js` 或任何地方）
- `.wrangler/`、`node_modules/`、`xcuserdata/`、`DerivedData/`
- 以上都已經在 `.gitignore` 裡。`wrangler.jsonc` 裡的 `database_id` 不是密鑰，可以 commit。
