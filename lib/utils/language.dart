/// Bahasa aplikasi. Indonesia bawaan: pengguna lama tetap berbahasa Indonesia.
enum AppLanguage { id, en }

/// Bahasa yang sedang dipakai.
AppLanguage appLanguage = AppLanguage.id;

bool get isEnglish => appLanguage == AppLanguage.en;

/// Teks sesuai bahasa sekarang. Keduanya ditulis di tempat pemakaian.
String tr(String id, String en) => isEnglish ? en : id;

/// "1 change", "3 changes". Hanya untuk teks bahasa Inggris.
String plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';

AppLanguage parseLanguage(Object? name) =>
    AppLanguage.values.asNameMap()[name] ?? AppLanguage.id;
