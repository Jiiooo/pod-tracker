import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/profile_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_tokens.dart';
import '../utils/language.dart';
import '../../utils/ui_helpers.dart';
import '../../widgets/auth_scaffold.dart';
import 'widgets/profile_avatar.dart';

class MandatoryProfileScreen extends StatefulWidget {
  const MandatoryProfileScreen({super.key});

  @override
  State<MandatoryProfileScreen> createState() => _MandatoryProfileScreenState();
}

class _MandatoryProfileScreenState extends State<MandatoryProfileScreen> {
  final _nicknameController = TextEditingController();
  final _bioController = TextEditingController();

  @override
  void dispose() {
    _nicknameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _popup(String title, String message, IconData icon, Color color) {
    showMessageDialog(context,
        title: title, message: message, icon: icon, color: color);
  }

  Future<void> _uploadAvatar(ProfileProvider p) async {
    HapticFeedback.lightImpact();
    final error = await p.uploadAvatar();
    if (error != null && mounted) {
      _popup(tr('Gagal mengunggah', 'Upload failed'), error, Icons.error_outline_rounded,
          context.tokens.danger);
    }
  }

  Future<void> _save(ProfileProvider p) async {
    final t = context.tokens;
    if (_nicknameController.text.trim().isEmpty ||
        _bioController.text.trim().isEmpty) {
      _popup(tr('Form tidak lengkap', 'Missing details'), tr('Nama panggilan dan deskripsi wajib diisi ya.', 'Add a nickname and a short bio.'),
          Icons.warning_amber_rounded, t.warning);
      return;
    }
    final error = await p.saveProfile(
        _nicknameController.text.trim(), _bioController.text.trim());
    if (error != null && mounted) {
      _popup(tr('Gagal menyimpan', "Couldn't save"), error, Icons.error_outline_rounded, t.danger);
    }
    // Jika sukses, AuthWrapper mendeteksi nama terisi dan membuka HomeScreen.
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>();
    final busy = profile.isLoading && !profile.isUploading;

    return PopScope(
      canPop: false,
      child: AuthScaffold(
        showLogo: false,
        title: tr('Selamat datang!', 'Welcome'),
        subtitle: tr('Lengkapi profilmu sebelum memulai.', 'Complete your profile before you start.'),
        children: [
          Center(
            child: ProfileAvatar(
              avatarUrl: profile.avatarUrl,
              isEditing: true,
              isUploading: profile.isUploading,
              onUpload: () => _uploadAvatar(profile),
            ),
          ),
          const SizedBox(height: Sp.s),
          Center(
              child: Text(tr('Foto profil (opsional)', 'Profile photo (optional)'),
                  style: context.text.bodySmall)),
          const SizedBox(height: Sp.xxl),
          TextField(
            controller: _nicknameController,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
                labelText: tr('Nama panggilan (wajib)', 'Nickname (required)'),
                prefixIcon: const Icon(Icons.badge_rounded)),
          ),
          const SizedBox(height: Sp.m),
          TextField(
            controller: _bioController,
            maxLines: 3,
            decoration: InputDecoration(
                labelText: tr('Deskripsi singkat (wajib)', 'Short bio (required)'),
                prefixIcon: const Icon(Icons.description_rounded)),
          ),
          const SizedBox(height: Sp.xxl),
          FilledButton(
            onPressed: busy ? null : () => _save(profile),
            child: busy
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: context.tokens.textSecondary))
                : Text(tr('Simpan & mulai', 'Save and start')),
          ),
        ],
      ),
    );
  }
}
