/// Nilai tersimpan tetap apa adanya; di sini hanya cara menampilkannya.
library;

import 'language.dart';

/// Nilai airflow yang disimpan di Hive, Supabase, dan CSV.
const airflowValues = ['Tertutup Rapat', 'Setengah', 'Terbuka Penuh'];

String airflowName(String stored) => switch (stored) {
      'Tertutup Rapat' => tr('Tertutup Rapat', 'Fully closed'),
      'Setengah' => tr('Setengah', 'Half open'),
      'Terbuka Penuh' => tr('Terbuka Penuh', 'Fully open'),
      _ => stored,
    };

String deviceLabel(String stored) =>
    stored == 'Lainnya' ? tr('Lainnya', 'Other') : stored;

List<String> get _months => isEnglish
    ? const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
    : const ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Ags', 'Sep', 'Okt', 'Nov', 'Des'];

/// Indonesia "27/12/2026", Inggris "27 Dec 2026".
String formatDate(DateTime d) => isEnglish
    ? '${d.day} ${_months[d.month - 1]} ${d.year}'
    : '${d.day}/${d.month}/${d.year}';

/// "Mei '26" / "May '26".
String monthLabel(DateTime d) =>
    "${_months[d.month - 1]} '${d.year.toString().substring(2)}";

/// Katalog panduan datang dari Supabase dalam bahasa Indonesia. Hanya baris
/// yang dikenal persis yang diterjemahkan.
String guideText(String line) => isEnglish ? _guideEnglish[line] ?? line : line;

const _guideEnglish = {
  'Karakter: Asap tebal, butuh watt besar': 'Profile: Big clouds, needs high wattage',
  'Karakter: Rasa manis pas, throat hit menengah': 'Profile: Balanced sweetness, medium throat hit',
  'Karakter: Asap sedikit, nikotin tinggi (MTL)': 'Profile: Small clouds, high nicotine (MTL)',
  'Resistance: 0.6 Ohm (Terendah untuk Nexlim)': 'Resistance: 0.6 Ohm (lowest for Nexlim)',
  'Wattage: 22W - 25W (Maksimal)': 'Wattage: 22W - 25W (max)',
  'Airflow: Terbuka Penuh (Los)': 'Airflow: Fully open (loose draw)',
  'Airflow: Terbuka Penuh': 'Airflow: Fully open',
  'Alternatif: 0.6 Ohm (22W-25W, Airflow Setengah)': 'Alternative: 0.6 Ohm (22W-25W, airflow half open)',
  'Airflow: Setengah tertutup': 'Airflow: Half closed',
  'Resistance: 0.8 Ohm (Jika cartridge tersedia)': 'Resistance: 0.8 Ohm (if the cartridge is available)',
  'Airflow: Ditutup hampir rapat (Tight MTL)': 'Airflow: Almost closed (Tight MTL)',
  'Catatan: Kurang maksimal jika dipaksa pakai 0.6 Ohm': "Note: Won't perform well if forced onto 0.6 Ohm",
  'Airflow: Hampir tertutup rapat (Tight MTL)': 'Airflow: Almost fully closed (Tight MTL)',
  'Catatan: Jangan gunakan 0.4 Ohm atau 0.6 Ohm untuk Saltnic tinggi!': "Note: Don't use 0.4 Ohm or 0.6 Ohm with high-strength saltnic!",
  'Airflow: Hampir tertutup rapat': 'Airflow: Almost fully closed',
};
