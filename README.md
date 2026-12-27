<div align="center">

<img src="docs/icon.png" alt="Pod Tracker icon" width="96" height="96">

# Pod Tracker

**Log, compare and perfect your pod setups — offline-first, synced with Supabase.**

[![CI](https://github.com/Jiiooo/pod-tracker/actions/workflows/ci.yml/badge.svg)](https://github.com/Jiiooo/pod-tracker/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.12-0175C2?logo=dart&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-Auth%20%7C%20DB%20%7C%20Storage-3ECF8E?logo=supabase&logoColor=white)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
![Last commit](https://img.shields.io/github/last-commit/Jiiooo/pod-tracker?logo=github)

[🎬 Demo](#-demo) · [📸 Screenshots](#-screenshots) · [🚀 Getting started](#-getting-started) · [🐞 Report a bug](https://github.com/Jiiooo/pod-tracker/issues/new)

<img src="docs/demo.gif" alt="Pod Tracker demo: vapour splash, tracker list, statistics and guide" width="280">

</div>

## 📑 Table of contents

- [Demo](#-demo)
- [Screenshots](#-screenshots)
- [Features](#-features)
- [How it works](#-how-it-works)
- [Tech stack](#-tech-stack)
- [Getting started](#-getting-started)
- [Project structure](#-project-structure)
- [Roadmap & known limitations](#-roadmap--known-limitations)
- [FAQ / troubleshooting](#-faq--troubleshooting)
- [Credits & license](#-credits--license)

A Flutter mobile app for logging and comparing pod setups: device, coil resistance, liquid, wattage, airflow, flavor rating and cost. Data is stored locally first (offline-first) and synced to the cloud through Supabase, so you can find the best setup for each liquid.

## 🎬 Demo

Recorded on an Android emulator: playing with the splash, scrolling and refreshing the tracker, then moving to Stats and sliding along the menu to Guide. The recording shows the English UI; the app is also fully available in Indonesian.

<div align="center"><img src="docs/demo.gif" alt="Demo GIF" width="280"></div>

<p align="right"><a href="#top">↑ back to top</a></p>

## 📸 Screenshots

| Tracker | Add setup | Statistics | Guide |
|:---:|:---:|:---:|:---:|
| ![Tracker](docs/screenshots/tracker.png) | ![Add setup](docs/screenshots/add-config.png) | ![Statistics](docs/screenshots/stats.png) | ![Guide](docs/screenshots/guide.png) |

<p align="right"><a href="#top">↑ back to top</a></p>

## ✨ Features

<details open>
<summary><b>📝 Logging & discovery</b></summary>

- 🧪 **Full setup logging:** device name, coil resistance, liquid, optimal wattage, airflow level, flavor notes (tags), remarks, a liquid photo, liquid price, and cartridge/coil price.
- 🏆 **Best-setup suggestions:** shows the highest-rated setup for each liquid, which you can reuse with one tap.
- 🔎 **Search, filter and sort:** filter by flavor tag, and sort by newest, highest rating, or lowest price.
- 🗄️ **Archive:** setups you no longer use can be archived and restored at any time.
</details>

<details>
<summary><b>📊 Insights</b></summary>

- 📈 **Statistics and cost forecast:** spending charts (fl_chart) and a prediction of next month's cost.
- 🖼️ **Share a setup poster:** turn a setup into a poster image you can share.
</details>

<details>
<summary><b>☁️ Sync & data</b></summary>

- 📴 **Offline-first with cloud sync:** data is stored in Hive, marked `pending` while offline, and pushed to Supabase once you are back online. Deletions use *tombstones* so they are not lost during sync.
- 🔄 **Pull to refresh:** pull any tab down from the top and the pod fills up while your data is refreshed.
- 🐢 **Honest loading states:** on a slow connection the app says so, and after 15 seconds offers a retry that really starts over. Data already on the phone always shows at once.
- 📤 **CSV import/export:** back up and move your data, with a report of any rows skipped during import.
</details>

<details>
<summary><b>🔐 Accounts & privacy</b></summary>

- 👤 **Accounts:** sign in or register with email or Google Sign-In, plus a user profile with a photo (with image cropping).
- 🔒 **Private photos:** photos are stored in Supabase Storage with Row Level Security, so each user can only access their own folder (via signed URLs).
- 💧 **Pod menu:** every tab is a small pod. Tap one and it fills with liquid while the last one drains; slide a finger along the menu and the liquid follows. It hides while you scroll down.
- 🌗 **Light, dark and system themes** with consistent design tokens (colors, spacing).
- 🌐 **Indonesian and English:** switch on the login screen or in Profile. The change applies at once and is remembered on the device; your own notes and the stored data stay as they are.
</details>

<details>
<summary><b>💨 Interactive splash</b></summary>

- The coil heats up, the pod fills and vapour rises while the app loads underneath. Swipe to part the vapour, tap to blow a ring, hold to heat a spot; then the logo flies to its place in the app.
- It takes about two seconds without a touch, and stays only as long as you play with it.
</details>

<p align="right"><a href="#top">↑ back to top</a></p>

## 🧭 How it works

### Offline-first sync

Every write goes to the local Hive box first; `PodProvider` pushes pending records and then pulls remote rows (`syncData` / `pushPending` in `lib/providers/pod_provider.dart`).

```mermaid
sequenceDiagram
    participant UI as Screens
    participant P as PodProvider
    participant H as Hive (local)
    participant S as Supabase
    UI->>P: add / update / delete setup
    P->>H: write record (syncStatus = pending, deletes = tombstone)
    P-->>UI: notify listeners (instant UI)
    P->>S: pushPending() (upsert pending, remove tombstones)
    S-->>P: ok -> mark synced
    P->>S: select pod_configs of current user
    S-->>P: remote rows
    P->>H: store remote rows (skip local pending)
    P->>H: drop synced rows missing remotely
    Note over P,S: On failure data stays local and a sync error is shown
```

### Startup & navigation flow

```mermaid
flowchart TD
    A[App start + splash overlay] --> B{Supabase session?}
    B -- no --> L[LoginScreen] <--> R[RegisterScreen]
    B -- yes --> C{Profile name set?}
    C -- no --> M[MandatoryProfileScreen]
    C -- yes --> H[HomeScreen - pod tab bar]
    M --> H
    H --> T[Tracker]
    H --> ST[Statistics]
    H --> AR[Archive]
    H --> G[Guide]
    H --> PR[Profile]
    T --> AD[Add / edit setup]
```

<p align="right"><a href="#top">↑ back to top</a></p>

## 🛠️ Tech stack

| Area | Technology |
|---|---|
| Framework | ![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white) ![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white) |
| State management | Provider |
| Local storage | Hive |
| Backend | ![Supabase](https://img.shields.io/badge/Supabase-3ECF8E?logo=supabase&logoColor=white) (Auth, Postgres, Storage + RLS) |
| Sign-in | Email/password, ![Google](https://img.shields.io/badge/Google_Sign--In-4285F4?logo=google&logoColor=white) |
| Charts | fl_chart |
| Other | csv, share_plus, image_picker, image_cropper, cached_network_image, screenshot |
| CI | ![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-2088FF?logo=githubactions&logoColor=white) (`flutter analyze` + `flutter test`) |

<p align="right"><a href="#top">↑ back to top</a></p>

## 🚀 Getting started

**Prerequisites:** the [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.x and an Android emulator or a physical device.

```bash
git clone https://github.com/Jiiooo/pod-tracker.git
cd pod-tracker
flutter pub get
flutter run
```

Build a release APK:

```bash
flutter build apk --release
```

Run the same checks as CI:

```bash
flutter analyze
flutter test
```

> [!NOTE]
> The app connects to the developer's own Supabase project. To use your own backend, replace `url` and `publishableKey` in `lib/main.dart`, then run the migrations in `supabase/migrations/`.

<details>
<summary><b>Using your own Supabase backend</b></summary>

1. Create a Supabase project and note its project URL and publishable (anon) key.
2. Put them in `Supabase.initialize(...)` in `lib/main.dart`.
3. Create the `pod_configs` table and a `pod_images` Storage bucket, then run `supabase/migrations/20261125_private_photos.sql` (makes the bucket private and limits each user to their own `<uid>/` folder).
4. For Google Sign-In, configure your own Google OAuth web client ID (used as `serverClientId` in `lib/providers/auth_provider.dart`).
</details>

> [!TIP]
> Without a signed-in session the app shows the login screen, so use your own Supabase project when running a fork.

> [!NOTE]
> The Android splash is a hand-written vector (`android/app/src/main/res/drawable/splash_dim.xml`) that matches the first Flutter frame. Do not run `flutter_native_splash`; it would overwrite it.

<p align="right"><a href="#top">↑ back to top</a></p>

## 🗂️ Project structure

<details>
<summary>Show tree</summary>

```
lib/
├── models/      # PodConfig data model (Hive)
├── providers/   # State: auth, pods (CRUD + sync), profile, catalog, theme, language
├── screens/     # Login, register, home, add setup, profile, info
│   ├── views/   # Tracker, statistics, archive
│   └── widgets/ # Reusable UI components
├── splash/      # Interactive vapour splash
├── theme/       # Design tokens: colors, spacing, theme
├── utils/       # Language (tr), CSV codec, photo storage
└── widgets/     # Shared widgets: loading states, pull to refresh, share poster
supabase/migrations/  # RLS policies for private photos
test/                 # Unit and regression tests
docs/                 # README assets (demo GIF, screenshots)
```
</details>

## 🗺️ Roadmap & known limitations

- [x] Offline-first storage with tombstone-based sync
- [x] Private photos with Row Level Security
- [x] CSV import/export, share poster, themes
- [x] Indonesian and English UI
- [ ] English guide texts from the server (known entries are translated in the app, new ones show in Indonesian)
- [ ] Load Supabase URL/key from build-time config instead of `lib/main.dart`
- [ ] Automatic background re-sync when connectivity returns (sync runs from the app, there is no connectivity listener yet)

## ❓ FAQ / troubleshooting

<details>
<summary><b>The app shows a sync error but my data is there</b></summary>

By design data stays on the device (`pending`) and is pushed on the next successful sync.
</details>

<details>
<summary><b>Sign-in does not work on my fork</b></summary>

The default build points at the author's Supabase project; configure your own (see above), including Google OAuth if you use Google Sign-In.
</details>

<details>
<summary><b>Photos do not load</b></summary>

Photos are private and served through signed URLs, so you must be signed in as the owner and the storage policies must be applied.
</details>

<p align="right"><a href="#top">↑ back to top</a></p>

## 👥 Credits & license

Built by [Jiiooo](https://github.com/Jiiooo). Released under the [MIT](LICENSE) license © Jiiooo.
