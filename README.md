# Neatly: Clean & Reminder

A GrowWWW app. Frees up phone storage safely and keeps reminders on time.
Android 8.0+ (API 26). Everything runs on the phone — no server, no VPS, no login.

## Features

**Home** – storage ring (used / free), health tip, what is using your space.

**Clean** – scans photos & videos and groups junk:
- Duplicate photos (exact copies; the oldest copy is always kept)
- Screenshots older than 30 days
- WhatsApp / Telegram media older than 90 days
- Videos larger than 100 MB

Safe delete, in three steps:
1. Neatly dialog: shows file count + size, with **Move to Trash (recoverable 30 days)** on by default (Android 11+).
2. If the user turns Trash off: red **"Permanently delete?"** warning — Delete stays disabled until they tick
   *"I understand these files will be gone forever"*.
3. Android's own system confirmation.

**Apps** – needs "Usage access" (user grants it in Settings):
- Cache size of every app, sorted. "Clear" opens that app's page → Storage → Clear cache.
  (Android does not allow any app to wipe other apps' caches by itself.)
- Biggest apps.
- Apps not opened in 30+ days, with Uninstall.

**Reminders** – stored on the phone (SQLite), rung by Android's alarm system even when the app is closed.
- Repeat: once, every 1/2/3/4/6/8/12 hours, daily, selected weekdays, weekly, monthly, yearly
- Notification buttons: Snooze 10 min, Snooze 1 hour, Done
- Survives phone restart; re-arms all reminders on every app open
- "Make reminders reliable" card: notification permission, exact-alarm permission,
  battery settings (important on Xiaomi, Oppo, Vivo, Realme, Samsung)

## Build on your PC

Needs Flutter (stable) and Android Studio / Android SDK.

```bash
cd neatly
flutter create --platforms=android --org com.growwww --project-name neatly .   # adds gradle wrapper etc., keeps our files
flutter pub get
flutter run                 # phone connected with USB debugging
flutter build apk --release # APK at build/app/outputs/flutter-apk/app-release.apk
```

## Build on GitHub (no PC setup)

The workflow in `.github/workflows/build.yml` runs on every push to `main` (or manually from the Actions tab)
and produces two downloads under the run's **Artifacts**:
- `neatly-play-bundle` — the signed `.aab` to upload to Google Play
- `neatly-apk` — an APK to install directly on a phone for testing

Release signing uses four repository secrets (Settings → Secrets and variables → Actions):
`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD`, `KEY_ALIAS`.
The keystore itself is never committed. Without the secrets the build falls back to the debug key,
which Google Play will not accept.

## Privacy policy & support page

`docs/` is served by GitHub Pages (Settings → Pages → Branch `main`, folder `/docs`):
- https://richstud.github.io/Neatly/privacy.html
- https://richstud.github.io/Neatly/

Store listing text, graphics and Play Console answers: `store/`.

## Before publishing on Google Play

- **Photo & video permission declaration:** Play Console asks why the app needs broad photo/video access.
  Answer: the core feature is finding and removing duplicate / unwanted photos and videos (gallery cleaning).
- **Exact alarms:** declare that reminders are a core feature (uses `SCHEDULE_EXACT_ALARM`, user-granted).
- **Usage access:** explain it is used only to show app storage and last-used dates on the device.
- **Listing wording:** say "free up space" / "keep your phone running smoothly". Avoid "2x faster",
  "RAM booster" or "battery doubler" — Google treats those as misleading claims.
- **Data safety form:** no data collected or shared (everything stays on the device), unless you add ads/analytics later.

## Project layout

```
lib/
  main.dart                     app shell, theme, bottom navigation
  services/native.dart          bridge to Android (MediaStore, storage stats, settings)
  services/scan_store.dart      scan results + junk categories
  screens/                      home, clean, review, apps, reminders, reminder editor
  reminders/                    model + repeat maths, SQLite store, notification scheduling
  widgets/delete_dialogs.dart   the two-step delete warnings
android/app/src/main/kotlin/com/growwww/neatly/MainActivity.kt   native cleaner engine
```
