# Pod Tracker

[![CI](https://github.com/Jiiooo/pod-tracker/actions/workflows/ci.yml/badge.svg)](https://github.com/Jiiooo/pod-tracker/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)
![Supabase](https://img.shields.io/badge/Supabase-Auth%20%7C%20DB%20%7C%20Storage-3ECF8E?logo=supabase)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A Flutter mobile app for logging and comparing pod setups: device, coil resistance, liquid, wattage, airflow, flavor rating and cost. Data is stored locally first (offline-first) and synced to the cloud through Supabase, so you can find the best setup for each liquid.

## Screenshots

| Tracker | Add setup | Statistics | Guide |
|:---:|:---:|:---:|:---:|
| ![Tracker](docs/screenshots/tracker.png) | ![Add setup](docs/screenshots/add-config.png) | ![Statistics](docs/screenshots/stats.png) | ![Guide](docs/screenshots/guide.png) |

## Features

- **Full setup logging:** device name, coil resistance, liquid, optimal wattage, airflow level, flavor notes (tags), remarks, a liquid photo, liquid price, and cartridge/coil price.
- **Best-setup suggestions:** shows the highest-rated setup for each liquid, which you can reuse with one tap.
- **Statistics and cost forecast:** spending charts (fl_chart) and a prediction of next month's cost.
- **Archive:** setups you no longer use can be archived and restored at any time.
- **Search, filter and sort:** filter by flavor tag, and sort by newest, highest rating, or lowest price.
- **Offline-first with cloud sync:** data is stored in Hive, marked `pending` while offline, and pushed to Supabase once you are back online. Deletions use *tombstones* so they are not lost during sync.
- **Accounts:** sign in or register with email or Google Sign-In, plus a user profile with a photo (with image cropping).
- **Private photos:** photos are stored in Supabase Storage with Row Level Security, so each user can only access their own folder (via signed URLs).
- **CSV import/export:** back up and move your data, with a report of any rows skipped during import.
- **Share a setup poster:** turn a setup into a poster image you can share.
- **Light, dark and system themes** with consistent design tokens (colors, spacing).

## Tech stack

| Area | Technology |
|---|---|
| Framework | Flutter (Dart) |
| State management | Provider |
| Local storage | Hive |
| Backend | Supabase (Auth, Postgres, Storage + RLS) |
| Sign-in | Email/password, Google Sign-In |
| Charts | fl_chart |
| Other | csv, share_plus, image_picker, image_cropper, cached_network_image, screenshot |
| CI | GitHub Actions (`flutter analyze` + `flutter test`) |

## Project structure

```
lib/
├── models/      # PodConfig data model (Hive)
├── providers/   # State: auth, pods (CRUD + sync), profile, catalog, theme
├── screens/     # Login, register, home, add setup, profile, info
│   ├── views/   # Tracker, statistics, archive
│   └── widgets/ # Reusable UI components
├── theme/       # Design tokens: colors, spacing, theme
└── utils/       # CSV codec, photo storage
supabase/migrations/  # RLS policies for private photos
test/                 # Unit and regression tests
```

## Running the app

Prerequisites: the [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.x and an Android emulator or a physical device.

```bash
git clone https://github.com/Jiiooo/pod-tracker.git
cd pod-tracker
flutter pub get
flutter run
```

To run the same checks as CI:

```bash
flutter analyze
flutter test
```

> The app connects to the developer's own Supabase project. To use your own backend, replace `url` and `publishableKey` in `lib/main.dart`, then run the migrations in `supabase/migrations/`.

## License

[MIT](LICENSE) © Jiiooo
