import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_tokens.dart';
import '../../utils/language.dart';
import '../../utils/photo_storage.dart';

/// Avatar profil 88px dengan tombol kamera saat mode edit.
class ProfileAvatar extends StatelessWidget {
  final String? avatarUrl;
  final bool isEditing;
  final bool isUploading;
  final VoidCallback onUpload;

  const ProfileAvatar({
    super.key,
    required this.avatarUrl,
    required this.isEditing,
    required this.isUploading,
    required this.onUpload,
  });

  static const double size = 88;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final scheme = context.scheme;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Semantics(
            button: avatarUrl != null,
            label: avatarUrl == null
                ? tr('Belum ada foto profil', 'No profile photo yet')
                : tr('Lihat foto profil', 'View profile photo'),
            child: GestureDetector(
            onTap: avatarUrl == null
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                FullScreenAvatarView(imageUrl: avatarUrl!)));
                  },
            child: Hero(
              tag: 'profile_avatar_hero',
              child: Container(
                width: size,
                height: size,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: t.surfaceRaised,
                  border: Border.all(
                      color: isEditing ? scheme.primary : t.outline,
                      width: isEditing ? 2 : 1),
                ),
                child: avatarUrl == null
                    ? Icon(Icons.person_rounded,
                        size: 44, color: t.textSecondary)
                    : StoragePhoto(
                        value: avatarUrl!,
                        fit: BoxFit.cover,
                        width: size,
                        height: size),
              ),
            ),
          ),
          ),
          if (isEditing)
            Positioned(
              // Di dalam batas Stack: bagian di luar batas tidak bisa disentuh.
              bottom: 0,
              right: 0,
              child: Semantics(
                button: true,
                label: tr('Ganti foto profil', 'Change profile photo'),
                child: InkResponse(
                  onTap: isUploading ? null : onUpload,
                  radius: 24,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: Container(
                        padding: const EdgeInsets.all(Sp.s),
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: scheme.surface, width: 3),
                        ),
                        child: isUploading
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    color: scheme.onPrimary, strokeWidth: 2))
                            : Icon(Icons.camera_alt_rounded,
                                color: scheme.onPrimary, size: 18),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class FullScreenAvatarView extends StatelessWidget {
  final String imageUrl;
  const FullScreenAvatarView({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.dark.textPrimary,
        iconTheme: IconThemeData(color: AppColors.dark.textPrimary),
      ),
      body: Center(
        child: Hero(
          tag: 'profile_avatar_hero',
          child: InteractiveViewer(
              child: StoragePhoto(value: imageUrl, fit: BoxFit.contain)),
        ),
      ),
    );
  }
}
