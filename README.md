# Pod Tracker

[![CI](https://github.com/Jiiooo/pod-tracker/actions/workflows/ci.yml/badge.svg)](https://github.com/Jiiooo/pod-tracker/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)
![Supabase](https://img.shields.io/badge/Supabase-Auth%20%7C%20DB%20%7C%20Storage-3ECF8E?logo=supabase)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Aplikasi mobile Flutter untuk mencatat dan membandingkan setup pod: device, resistansi coil, liquid, wattage, airflow, rating rasa, dan biaya. Data tersimpan lokal (offline-first) lalu tersinkron ke cloud lewat Supabase, sehingga kamu bisa menemukan setup terbaik untuk tiap liquid.

## Screenshot

| Tracker | Tambah setup | Statistik | Panduan |
|:---:|:---:|:---:|:---:|
| ![Tracker](docs/screenshots/tracker.png) | ![Tambah setup](docs/screenshots/add-config.png) | ![Statistik](docs/screenshots/stats.png) | ![Panduan](docs/screenshots/guide.png) |

## Fitur

- **Catat setup lengkap:** nama device, resistansi coil, liquid, wattage optimal, level airflow, karakter rasa (tag), catatan, foto liquid, harga liquid, dan harga cartridge/coil.
- **Rekomendasi setup terbaik:** saran setup dengan rating tertinggi untuk tiap liquid, bisa langsung dipakai dengan satu ketukan.
- **Statistik & prediksi biaya:** grafik pengeluaran (fl_chart) dan prediksi biaya bulan depan.
- **Arsip:** setup yang sudah tidak dipakai bisa diarsipkan lalu dipulihkan kapan saja.
- **Pencarian, filter & urutan:** filter berdasarkan tag rasa, urutkan berdasarkan terbaru, rating tertinggi, atau harga termurah.
- **Offline-first + sinkronisasi cloud:** data disimpan di Hive, ditandai `pending` saat offline, lalu dikirim ke Supabase begitu online. Penghapusan memakai *tombstone* agar tidak hilang saat sinkron.
- **Akun:** login/daftar dengan email atau Google Sign-In, plus profil pengguna dengan foto (crop gambar).
- **Foto privat:** foto disimpan di Supabase Storage dengan Row Level Security, sehingga setiap user hanya bisa mengakses foldernya sendiri (lewat signed URL).
- **Import/Export CSV:** backup dan pindahkan data, dengan laporan baris yang dilewati saat import.
- **Bagikan poster setup:** ubah setup menjadi gambar poster untuk dibagikan.
- **Tema terang/gelap/sistem** dengan design tokens (warna, spacing) yang konsisten.

## Tech Stack

| Bagian | Teknologi |
|---|---|
| Framework | Flutter (Dart) |
| State management | Provider |
| Penyimpanan lokal | Hive |
| Backend | Supabase (Auth, Postgres, Storage + RLS) |
| Login | Email/password, Google Sign-In |
| Grafik | fl_chart |
| Lainnya | csv, share_plus, image_picker, image_cropper, cached_network_image, screenshot |
| CI | GitHub Actions (`flutter analyze` + `flutter test`) |

## Struktur Project

```
lib/
├── models/      # Model data PodConfig (Hive)
├── providers/   # State: auth, pod (CRUD + sinkronisasi), profil, katalog, tema
├── screens/     # Login, register, home, tambah setup, profil, info
│   ├── views/   # Tracker, statistik, arsip
│   └── widgets/ # Komponen UI yang dipakai ulang
├── theme/       # Design tokens: warna, spacing, tema
└── utils/       # CSV codec, penyimpanan foto
supabase/migrations/  # Kebijakan RLS untuk foto privat
test/                 # Unit & regression test
```

## Menjalankan

Prasyarat: [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.x dan emulator Android atau perangkat fisik.

```bash
git clone https://github.com/Jiiooo/pod-tracker.git
cd pod-tracker
flutter pub get
flutter run
```

Menjalankan pemeriksaan yang sama dengan CI:

```bash
flutter analyze
flutter test
```

> Aplikasi terhubung ke project Supabase milik pengembang. Untuk memakai backend sendiri, ganti `url` dan `publishableKey` di `lib/main.dart`, lalu jalankan migration di `supabase/migrations/`.

## Lisensi

[MIT](LICENSE) © Jiiooo
