import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../utils/csv_codec.dart';
import '../providers/language_provider.dart';
import '../providers/pod_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/theme_provider.dart';
import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';
import '../utils/ui_helpers.dart';
import '../widgets/app_widgets.dart';
import '../widgets/first_load.dart';
import '../widgets/pod_refresh.dart';
import 'login_screen.dart';
import 'widgets/profile_avatar.dart';
import 'widgets/profile_sections.dart';
import '../utils/language.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nicknameController = TextEditingController();
  final _bioController = TextEditingController();

  bool _isEditing = false;
  bool _isInit = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInit) {
      final profileProvider = Provider.of<ProfileProvider>(context, listen: false);
      _nicknameController.text = profileProvider.nickname;
      _bioController.text = profileProvider.bio;
      if (_nicknameController.text.isEmpty && !profileProvider.isLoading) {
        _isEditing = true;
      }
      _isInit = false;
    }
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _showPopup(String title, String message, IconData icon, Color color) {
    showMessageDialog(context,
        title: title, message: message, icon: icon, color: color);
  }

  Future<void> _handleSave(ProfileProvider provider) async {
    HapticFeedback.lightImpact();
    final error = await provider.saveProfile(_nicknameController.text, _bioController.text);

    if (mounted) {
      if (error == null) {
        setState(() => _isEditing = false);
        _showPopup(tr('Berhasil', 'Done'), tr('Profil kamu berhasil disimpan ke awan.', 'Your profile is saved to the cloud.'), Icons.check_circle_outline_rounded, context.tokens.success);
      } else {
        _showPopup(tr('Gagal menyimpan', "Couldn't save"), error, Icons.error_outline_rounded, context.tokens.danger);
      }
    }
  }

  Future<void> _handleUpload(ProfileProvider provider) async {
    final error = await provider.uploadAvatar();
    if (mounted && error != null) {
      _showPopup(tr('Gagal mengunggah', 'Upload failed'), error, Icons.error_outline_rounded, context.tokens.danger);
    } else if (mounted && error == null && provider.avatarUrl != null) {
      _showPopup(tr('Berhasil', 'Done'), tr('Foto profil berhasil diperbarui.', 'Profile photo updated.'), Icons.check_circle_outline_rounded, context.tokens.success);
    }
  }

  Future<void> _handleLogout(BuildContext context) async {
    HapticFeedback.lightImpact();

    // 1. Bersihkan data Pod Lokal
    Provider.of<PodProvider>(context, listen: false).clearData();
    // 2. Bersihkan State Profil
    await Provider.of<ProfileProvider>(context, listen: false).logout();

    // 3. (Opsional tapi disarankan) Panggil AuthProvider jika kamu menaruh fungsi signout di sana
    // await Provider.of<AuthProvider>(context, listen: false).signOut();

    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
            (Route<dynamic> route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final provider = context.watch<ProfileProvider>();
    // Selagi mengedit, isian tidak pernah diganti tampilan memuat.
    if (!_isEditing && provider.firstLoad) {
      return FirstLoad(
          shape: LoadShape.profile,
          onRetry: () => provider.loadProfile(fresh: true));
    }

    return PodRefresh(
      enabled: !_isEditing,
      onRefresh: () async {
        final pods = context.read<PodProvider>();
        final results = await Future.wait(
            [provider.loadProfile(fresh: true), pods.syncData(fresh: true)]);
        return !results.contains(false);
      },
      child: MaxWidth(
      width: 560,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
            Sp.l, Sp.s, Sp.l, Sp.xxl + MediaQuery.paddingOf(context).bottom),
        children: [
          Center(
            child: ProfileAvatar(
              avatarUrl: provider.avatarUrl,
              isEditing: _isEditing,
              isUploading: provider.isUploading,
              onUpload: () => _handleUpload(provider),
            ),
          ),
          const SizedBox(height: Sp.l),
          AnimatedSwitcher(
            duration: Motion.normal,
            switchInCurve: Motion.curve,
            switchOutCurve: Motion.curve,
            child: _isEditing
                ? ProfileEditMode(
                    nicknameController: _nicknameController,
                    bioController: _bioController,
                    isLoading: provider.isLoading,
                    onCancel: () => setState(() => _isEditing = false),
                    onSave: () => _handleSave(provider),
                  )
                : ProfileViewMode(
                    nickname: provider.nickname,
                    bio: provider.bio,
                    onEdit: () {
                      _nicknameController.text = provider.nickname;
                      _bioController.text = provider.bio;
                      setState(() => _isEditing = true);
                    },
                  ),
          ),
          if (!_isEditing) ...[
            const SizedBox(height: Sp.xxxl),
            SettingsGroup(label: tr('Tampilan', 'Appearance'), children: const [_ThemeModeTile()]),
            const SizedBox(height: Sp.xl),
            SettingsGroup(
                label: tr('Bahasa (Language)', 'Language (Bahasa)'),
                children: const [_LanguageTile()]),
            const SizedBox(height: Sp.xl),
            SettingsGroup(label: tr('Manajemen data', 'Your data'), children: [
              SettingsTile(
                title: tr('Cadangkan & ekspor data', 'Back up and export'),
                subtitle: tr('Simpan semua catatan ke file CSV', 'Save all your entries to a CSV file'),
                icon: Icons.download_rounded,
                onTap: () async {
                  HapticFeedback.lightImpact();
                  try {
                    await context.read<PodProvider>().exportToCSV();
                  } catch (e) {
                    if (context.mounted) {
                      _showPopup(tr('Gagal mengekspor', 'Export failed'), e.toString(),
                          Icons.error_outline_rounded, t.danger);
                    }
                  }
                },
              ),
              SettingsTile(
                title: tr('Impor dari CSV', 'Import from CSV'),
                subtitle: tr('Tambahkan catatan dari file CSV hasil cadangan', 'Add entries from a CSV backup'),
                icon: Icons.upload_file_rounded,
                onTap: () async {
                  HapticFeedback.lightImpact();
                  try {
                    final result =
                        await context.read<PodProvider>().importFromCSV();
                    if (result != null && context.mounted) {
                      _showImportSummary(result);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      _showPopup(tr('Gagal mengimpor', 'Import failed'),
                          e is StateError ? e.message : e.toString(),
                          Icons.error_outline_rounded, t.danger);
                    }
                  }
                },
              ),
            ]),
            const SizedBox(height: Sp.xl),
            Center(child: LogoutButton(onConfirmed: () => _handleLogout(context))),
          ],
        ],
      ),
      ),
    );
  }

  void _showImportSummary(CsvImportResult r) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Hasil impor', 'Import results')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${tr('Berhasil diimpor', 'Imported')}: ${r.configs.length}'),
              Text('${tr('Dilewati', 'Skipped')}: ${r.skipped.length}'),
              if (r.skipped.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final s in r.skipped.take(20)) Text('• ${tr('Baris', 'Row')} ${s.row}: ${s.reason}', style: context.text.bodySmall),
                if (r.skipped.length > 20) Text(
                    tr('…dan ${r.skipped.length - 20} lainnya',
                        '…and ${r.skipped.length - 20} more'),
                    style: context.text.bodySmall),
              ],
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }
}


/// Satu baris: pada huruf besar mengecil, tidak patah di tengah kata.
class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
      fit: BoxFit.scaleDown, child: Text(text, softWrap: false));
}

class _LanguageTile extends StatelessWidget {
  const _LanguageTile();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Sp.l),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<AppLanguage>(
          showSelectedIcon: false,
          // Nama bahasa tidak diterjemahkan.
          segments: const [
            ButtonSegment(value: AppLanguage.id, label: _SegmentLabel('Indonesia')),
            ButtonSegment(value: AppLanguage.en, label: _SegmentLabel('English')),
          ],
          selected: {appLanguage},
          onSelectionChanged: (s) {
            HapticFeedback.selectionClick();
            // Snackbar yang masih tampil teksnya sudah beku di bahasa lama.
            ScaffoldMessenger.of(context).clearSnackBars();
            context.read<LanguageProvider>().setLanguage(s.first);
          },
        ),
      ),
    );
  }
}

class _ThemeModeTile extends StatelessWidget {
  const _ThemeModeTile();

  @override
  Widget build(BuildContext context) {
    final mode = context.select<ThemeProvider, ThemeMode>((t) => t.themeMode);
    return Padding(
      padding: const EdgeInsets.all(Sp.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Tema', 'Theme'), style: context.text.titleSmall),
          const SizedBox(height: Sp.m),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              // Tanpa ikon: di 360 dp dengan font besar label terpotong.
              segments: [
                ButtonSegment(value: ThemeMode.system, label: _SegmentLabel(tr('Sistem', 'System'))),
                ButtonSegment(value: ThemeMode.light, label: _SegmentLabel(tr('Terang', 'Light'))),
                ButtonSegment(value: ThemeMode.dark, label: _SegmentLabel(tr('Gelap', 'Dark'))),
              ],
              selected: {mode},
              onSelectionChanged: (s) {
                HapticFeedback.selectionClick();
                context.read<ThemeProvider>().setThemeMode(s.first);
              },
            ),
          ),
        ],
      ),
    );
  }
}
