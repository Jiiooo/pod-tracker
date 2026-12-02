import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/pod_provider.dart';
import '../theme/app_tokens.dart';
import 'add_config_screen.dart';
import 'info_screen.dart';
import 'profile_screen.dart';
import 'views/archive_view.dart';
import 'views/stats_view.dart';
import 'views/tracker_view.dart';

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
  static const _titles = [
    'Statistik',
    'Arsip',
    'Tracker',
    'Panduan',
    'Profil',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<PodProvider>().syncData();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: 72,
        title: Text(_titles[_selectedIndex],
            style: Theme.of(context)
                .textTheme
                .displayMedium
                ?.copyWith(fontSize: 28)),
      ),
      extendBody: true,
      // Scaffold memberi MediaQuery.padding.bottom = tinggi bar (+ safe area);
      // dipakai sebagai padding agar konten tidak tertutup bar.
      body: Builder(builder: (context) {
        final bottom = MediaQuery.of(context).padding.bottom;
        return MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottom),
            child: IndexedStack(index: _selectedIndex, children: _pages),
          ),
        );
      }),
      floatingActionButton: _selectedIndex == _trackerIndex
          ? FloatingActionButton(
              tooltip: 'Tambah pod',
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const AddConfigScreen()));
              },
              child: const Icon(Icons.add_rounded, size: 28),
            )
          : null,
      bottomNavigationBar: CurvedNavigationBar(
        index: _selectedIndex,
        height: 65,
        backgroundColor: Colors.transparent,
        color: scheme.surface,
        buttonBackgroundColor: scheme.primary,
        animationDuration: const Duration(milliseconds: 400),
        animationCurve: Curves.easeOutCubic,
        items: [
          for (var i = 0; i < _navItems.length; i++)
            _buildNavItem(context, _navItems[i].$1, _navItems[i].$2, i),
        ],
        onTap: (i) {
          HapticFeedback.lightImpact();
          setState(() => _selectedIndex = i);
        },
      ),
    );
  }

  static const _navItems = <(IconData, String)>[
    (Icons.insights_rounded, 'Statistik'),
    (Icons.archive_rounded, 'Arsip'),
    (Icons.list_alt_rounded, 'Tracker'),
    (Icons.menu_book_rounded, 'Panduan'),
    (Icons.person_rounded, 'Profil'),
  ];

  Widget _buildNavItem(
      BuildContext context, IconData icon, String label, int index) {
    final selected = _selectedIndex == index;
    final muted = context.tokens.textSecondary;
    return Container(
      padding: EdgeInsets.only(top: selected ? 0 : 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: selected ? 28 : 24,
              color: selected ? Theme.of(context).colorScheme.onPrimary : muted),
          if (!selected)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 10, color: muted, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }
}
