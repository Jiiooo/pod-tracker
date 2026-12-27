import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../theme/app_tokens.dart';
import '../utils/ui_helpers.dart';
import '../widgets/auth_scaffold.dart';
import 'set_password_screen.dart';
import '../utils/language.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  Future<void> _register(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final error = await auth.authenticateWithGoogle(isLogin: false);
    if (error == 'SILENT_CANCEL' || !context.mounted) return;
    if (error == null) {
      Navigator.pushReplacement(context,
          MaterialPageRoute(builder: (_) => const SetPasswordScreen()));
    } else {
      showMessageDialog(context,
          title: tr('Pendaftaran ditolak', 'Sign-up declined'),
          message: error,
          icon: Icons.warning_amber_rounded,
          color: context.tokens.warning);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.select<AuthProvider, bool>((a) => a.isLoading);
    return AuthScaffold(
      title: tr('Daftar akun baru', 'Create an account'),
      subtitle:
          tr('Cukup satu ketukan dengan akun Google untuk mengaktifkan sinkronisasi awan.', 'One tap with your Google account turns on cloud sync.'),
      leading: IconButton(
        tooltip: tr('Kembali', 'Back'),
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => Navigator.pop(context),
      ),
      children: [
        isLoading
            ? const Center(child: CircularProgressIndicator())
            : GoogleButton(
                label: tr('Daftar dengan Google', 'Sign up with Google'),
                onPressed: () => _register(context)),
      ],
    );
  }
}
