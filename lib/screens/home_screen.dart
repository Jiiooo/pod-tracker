import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/pod_provider.dart';
import '../splash/splash_target.dart';
import '../theme/app_spacing.dart';
import 'add_config_screen.dart';
import 'info_screen.dart';
import 'profile_screen.dart';
import 'views/archive_view.dart';
import 'views/stats_view.dart';
import 'views/tracker_view.dart';
import '../utils/language.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const int _trackerIndex = 2;
  int _selectedIndex = _trackerIndex;

  static const _pages = <Widget>[
    StatsView(),
    ArchiveView(),
    TrackerView(),
    InfoScreen(),
    ProfileScreen(),
  ];
  static List<String> get _titles => [
        tr('Statistik', 'Stats'),
        tr('Arsip', 'Archive'),
        'Tracker',
        tr('Panduan', 'Guide'),
        tr('Profil', 'Profile'),
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<PodProvider>().syncData();
    });
  }

  void _select(int index) {
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    // Back dari tab lain kembali ke Tracker dulu, baru keluar aplikasi.
    return PopScope(
      canPop: _selectedIndex == _trackerIndex,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(_trackerIndex);
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 72,
          title: Row(
            children: [
              // Logo hiasan; splash mendarat di sini.
              ExcludeSemantics(
                child: SplashTarget(
                  child: Image.asset('assets/logo_foreground.png', width: 42, height: 42),
                ),
              ),
              const SizedBox(width: Sp.xs),
              Flexible(
                child: Text(_titles[_selectedIndex],
                    style: Theme.of(context).textTheme.displaySmall),
              ),
            ],
          ),
        ),
        body: IndexedStack(index: _selectedIndex, children: _pages),
        floatingActionButton: _selectedIndex == _trackerIndex
            ? FloatingActionButton(
                tooltip: tr('Tambah pod', 'Add pod'),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const AddConfigScreen()));
                },
                child: const Icon(Icons.add_rounded, size: 28),
              )
            : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _select,
          destinations: [
            for (var i = 0; i < _titles.length; i++)
              NavigationDestination(icon: Icon(_icons[i]), label: _titles[i]),
          ],
        ),
      ),
    );
  }

  static const _icons = <IconData>[
    Icons.insights_rounded,
    Icons.archive_rounded,
    Icons.list_alt_rounded,
    Icons.menu_book_rounded,
    Icons.person_rounded,
  ];
}
