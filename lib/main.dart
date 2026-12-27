import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'theme/app_theme.dart';

import 'models/pod_config.dart';

import 'providers/language_provider.dart';
import 'providers/pod_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/profile_provider.dart';
import 'providers/catalog_provider.dart';
import 'providers/auth_provider.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/mandatory_profile_screen.dart';
import 'splash/motion_binding.dart';
import 'splash/splash_overlay.dart';
import 'utils/language.dart';
import 'widgets/first_load.dart';

Future<void> _initLocal() async {
  await Hive.initFlutter();
  Hive.registerAdapter(PodConfigAdapter());
  await Future.wait([
    Hive.openBox<PodConfig>('podBox'),
    Hive.openBox(ThemeProvider.boxName),
  ]);
}

void main() async {
  AppBinding.ensureInitialized();
  // Sejak frame pertama, agar pusat Flutter sama dengan pusat splash sistem.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // Hive (lokal) dan Supabase diinisialisasi bersamaan.
  await Future.wait([
    _initLocal(),
    Supabase.initialize(
      url: 'https://ljwvsgcvmbndidedrqwt.supabase.co',
      publishableKey: 'sb_publishable_J2_mN79g9W5-AYRDyR98QQ_QWypXhOq',
    ),
  ]);

  // Bahasa dibaca sebelum frame pertama.
  final language = LanguageProvider();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: language),
        ChangeNotifierProvider(create: (context) => AuthProvider()),
        ChangeNotifierProvider(create: (context) => PodProvider()),
        ChangeNotifierProvider(create: (context) => ThemeProvider()),
        ChangeNotifierProvider(create: (context) => ProfileProvider()),
        ChangeNotifierProvider(create: (context) => CatalogProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

// ==========================================
// KELAS UTAMA APLIKASI (MY APP)
// ==========================================
class MyApp extends StatelessWidget {
  const MyApp({Key? key})
      : this.withHome(key: key, home: const SplashOverlay(child: AuthWrapper()));

  /// Hanya untuk pengujian: mengganti layar pertama.
  const MyApp.withHome({super.key, required this.home});

  final Widget home;

  /// Bingkai semua layar. Ikon status dan navigation bar mengikuti tema, dan
  /// widget tidak boleh memotong animasi (keputusan pengguna, lihat AppBinding).
  static Widget frame(BuildContext context, Widget? child) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (theme.brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark)
          .copyWith(
        statusBarColor: Colors.transparent,
        // Gaya bawaan memberi ikon terang pada navigation bar di kedua tema.
        systemNavigationBarIconBrightness:
            theme.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
        // Sewarna dengan menu bawah, yang menempel di tepi layar.
        systemNavigationBarColor: theme.colorScheme.surface,
      ),
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: false),
        child: child!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mode = context.select<ThemeProvider, ThemeMode>((t) => t.themeMode);
    return LanguageRebuild(
      builder: (_) => MaterialApp(
        title: 'Pod Tracker',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        builder: frame,
        // en_GB: urutan hari-bulan dan minggu mulai Senin, seperti Indonesia.
        locale: isEnglish ? const Locale('en', 'GB') : const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID'), Locale('en', 'GB')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        // Splash hanya saat proses dimulai: masuk dan keluar akun mendorong
        // AuthWrapper / LoginScreen sendiri.
        home: home,
      ),
    );
  }
}

// ==========================================
// AUTH WRAPPER (Pengatur Arah: masuk, profil, atau beranda)
// ==========================================
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          // Tampilkan loading screen saat sedang memeriksa session
          return const _LoadingScaffold();
        }

        // Jika ada sesi login yang aktif
        if (snapshot.hasData && snapshot.data!.session != null) {

          // 👇 INI ADALAH LOGIKA "SATPAM" YANG TERLEWAT 👇
          return Consumer<ProfileProvider>(
            builder: (context, profile, child) {

              // 1. Tunggu provider mengambil data profil dari Supabase
              if (profile.firstLoad) {
                return const _LoadingScaffold();
              }

              // 2. CEGAT! Jika nama kosong, paksa arahkan ke halaman form profil
              if (profile.mustCompleteProfile) {
                return const MandatoryProfileScreen();
              }

              // 3. Jika nama sudah ada (profil lengkap), izinkan masuk Home
              return const HomeScreen();
            },
          );
        }

        // --- USER LOGOUT ATAU BELUM LOGIN ---
        return const LoginScreen();
      },
    );
  }
}

class _LoadingScaffold extends StatelessWidget {
  const _LoadingScaffold();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: FirstLoad(
            shape: LoadShape.profile,
            onRetry: () => context.read<ProfileProvider>().loadProfile(fresh: true),
          ),
        ),
      );
}
