import 'dart:io';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart'; // <-- Import package cropper
import '../utils/photo_storage.dart';
import '../utils/language.dart';

class ProfileProvider extends ChangeNotifier {
  final SupabaseClient _supabase;
  final Box? _settingsOverride;
  final String? Function()? _userIdOverride;

  String? get _uid =>
      (_userIdOverride ?? () => _supabase.auth.currentUser?.id)();

  String _nickname = '';
  String _bio = '';
  String? _avatarUrl;

  bool _saving = false;
  int _attempt = 0;
  Future<bool>? _running;
  String? _runningUid;
  bool _isUploading = false;

  /// Akun pemilik isian di memori, dan akun yang muat pertamanya sudah selesai.
  String? _ownerUid;
  String? _settledUid;

  /// True hanya selagi muat pertama akun ini belum berujung (berhasil atau
  /// gagal). Menyegarkan dan menyimpan tidak pernah mengganti layar.
  bool get firstLoad =>
      _running != null && !_profileKnown && _settledUid != _uid;

  /// True when the server answered (profile known), false when offline with
  /// no cached profile. Only a known-empty profile should force the
  /// mandatory profile screen.
  bool _profileKnown = false;
  bool get profileKnown => _profileKnown;

  // Last profile from the server, cached per user in the `settings` box so
  // the app opens normally offline.
  Box get _settings => _settingsOverride ?? Hive.box('settings');
  String _cacheKey(String uid) => 'profile_$uid';

  void _writeCache() {
    final uid = _uid;
    if (uid == null) return;
    _settings.put(_cacheKey(uid),
        {'nickname': _nickname, 'bio': _bio, 'avatar_url': _avatarUrl});
  }

  bool _readCache(String uid) {
    final c = _settings.get(_cacheKey(uid));
    if (c is! Map) return false;
    _nickname = (c['nickname'] as String?) ?? '';
    _bio = (c['bio'] as String?) ?? '';
    _avatarUrl = c['avatar_url'] as String?;
    return true;
  }

  String get nickname => _nickname;
  String get bio => _bio;
  String? get avatarUrl => _avatarUrl;
  bool get isLoading => _running != null || _saving;
  bool get isUploading => _isUploading;

  /// True hanya bila server mengonfirmasi profil kosong: saat itulah layar
  /// profil wajib dipaksakan. Offline tanpa cache tidak memaksa apa pun.
  bool get mustCompleteProfile => _profileKnown && _nickname.isEmpty;

  /// Parameter opsional hanya untuk pengujian; default-nya global aplikasi.
  ProfileProvider({
    SupabaseClient? client,
    Box? settings,
    String? Function()? currentUserId,
  })  : _supabase = client ?? Supabase.instance.client,
        _settingsOverride = settings,
        _userIdOverride = currentUserId {
    loadProfile();
  }

  /// Panggilan otomatis menumpang yang sedang berjalan; [fresh] menggantikannya.
  /// True bila berhasil atau sudah digantikan.
  Future<bool> loadProfile({bool fresh = false}) {
    final running = _running;
    if (!fresh && running != null && _runningUid == _uid) return running;
    final attempt = ++_attempt;
    final userId = _runningUid = _uid;
    if (userId == null) {
      _running = null;
      notifyListeners();
      return Future.value(true);
    }
    // Ganti akun tanpa logout: isian akun sebelumnya dibuang.
    if (_ownerUid != userId) {
      _ownerUid = userId;
      _nickname = _bio = '';
      _avatarUrl = null;
    }
    // Tampilkan profil tersimpan dulu, baru segarkan dari server.
    _profileKnown = _readCache(userId);
    final future = _load(attempt, userId);
    _running = future;
    notifyListeners();
    return future;
  }

  Future<bool> _load(int attempt, String userId) async {
    bool stale() => attempt != _attempt || _uid != userId;
    var ok = true;
    try {
      final data = await _supabase.from('profiles').select().eq('id', userId).maybeSingle();
      if (!stale()) {
        _nickname = data?['nickname'] ?? '';
        _bio = data?['bio'] ?? '';
        _avatarUrl = data?['avatar_url'];
        _profileKnown = true;
        _writeCache();
      }
    } catch (e) {
      debugPrint('Gagal memuat profil (pakai cache bila ada): $e');
      ok = stale();
    }
    if (attempt == _attempt) {
      _settledUid = userId;
      _running = null;
      notifyListeners();
    }
    return ok;
  }

  /// Simpan dan unggah menggantikan muat yang sedang berjalan, agar jawaban
  /// lamanya tidak menimpa hasil baru.
  void _supersede() {
    _attempt++;
    _running = null;
  }

  // --- FUNGSI UPLOAD YANG SUDAH DILENGKAPI FITUR CROP ---
  Future<String?> uploadAvatar() async {
    final picker = ImagePicker();
    // 1. Pilih foto dari galeri
    final pickedFile = await picker.pickImage(
        source: ImageSource.gallery, imageQuality: 85, maxWidth: 1024, maxHeight: 1024);

    if (pickedFile == null) return null; // Batal pilih foto

    // 2. Tampilkan layar potong (Crop & Move)
    CroppedFile? croppedFile = await ImageCropper().cropImage(
      sourcePath: pickedFile.path,
      // Kunci rasio 1:1 agar potongannya selalu berbentuk kotak/lingkaran sempurna
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: tr('Sesuaikan foto', 'Adjust photo'),
          toolbarColor: const Color(0xFF1E1E1E), // Warna gelap elegan
          toolbarWidgetColor: Colors.white,
          initAspectRatio: CropAspectRatioPreset.square,
          lockAspectRatio: true,
          hideBottomControls: false, // Tampilkan tombol putar/rotate
        ),
        IOSUiSettings(
          title: tr('Sesuaikan foto', 'Adjust photo'),
          aspectRatioLockEnabled: true,
          resetAspectRatioEnabled: false,
        ),
      ],
    );

    if (croppedFile == null) return null; // Jika user menekan tombol 'Batal' saat mau potong

    // 3. Mulai proses upload
    _isUploading = true;
    notifyListeners();
    try {
      final file = File(croppedFile.path); // <-- Gunakan hasil foto yang SUDAH dipotong
      final fileExt = croppedFile.path.split('.').last;
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.$fileExt';
      final userId = _supabase.auth.currentUser!.id;
      final filePath = '$userId/$fileName';

      final oldPath = storagePathFromValue(_avatarUrl);

      // Upload foto baru
      await _supabase.storage.from('pod_images').upload(filePath, file);

      await _supabase.from('profiles').upsert({
        'id': userId,
        'avatar_url': filePath,
      });

      _supersede();
      _avatarUrl = filePath;
      _writeCache();

      // Hapus foto lama setelah yang baru tersimpan; gagal hanya dicatat.
      if (oldPath != null && oldPath != filePath) {
        try {
          await _supabase.storage.from('pod_images').remove([oldPath]);
        } catch (e) {
          debugPrint('Gagal hapus avatar lama ($oldPath): $e');
        }
      }
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      _isUploading = false;
      notifyListeners();
    }
  }

  Future<String?> saveProfile(String newNickname, String newBio) async {
    _supersede();
    _saving = true;
    notifyListeners();
    try {
      final userId = _supabase.auth.currentUser!.id;
      await _supabase.from('profiles').upsert({
        'id': userId,
        'nickname': newNickname,
        'bio': newBio,
      });
      _nickname = newNickname;
      _bio = newBio;
      _profileKnown = true;
      _writeCache();
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

// 4. Fungsi Keluar Akun (Logout)
  Future<void> logout() async {
    _supersede();
    await _supabase.auth.signOut();

    // --- TAMBAHKAN KODE INI UNTUK "CUCI OTAK" ---
    _nickname = '';
    _bio = '';
    _avatarUrl = null;
    _profileKnown = false;
    _ownerUid = _settledUid = null;
    notifyListeners(); // Beritahu layar untuk mereset tampilannya
  }
}