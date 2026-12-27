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
import '../widgets/pod_tab_bar.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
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

  /// Jarak turun tombol tambah saat menu sembunyi.
  static const _barSpace = PodTabBar.height;

  /// 0 = menu tampil, 1 = tersembunyi di bawah layar.
  late final _hide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    animationBehavior: AnimationBehavior.preserve,
  );
  bool _barShown = true;

  /// Geseran searah yang terkumpul, agar goyangan kecil tidak dihitung.
  double _scrolled = 0;

  void _showBar(bool show) {
    if (_barShown == show) return;
    setState(() => _barShown = show);
    show ? _hide.reverse() : _hide.forward();
  }

  /// Sembunyi saat daftar digulir turun; kembali saat naik atau di ujung.
  bool _onScroll(int page, ScrollNotification n) {
    final m = n.metrics;
    // Hanya daftar utama tab yang terlihat; baris rasa mendatar tidak dihitung.
    if (page != _selectedIndex || n.depth != 0 || m.axis != Axis.vertical) {
      return false;
    }
    if (n is ScrollUpdateNotification) {
      final d = n.scrollDelta ?? 0;
      if (d * _scrolled < 0) _scrolled = 0;
      _scrolled += d;
      if (_scrolled < -12 || m.extentBefore <= 0) {
        _showBar(true);
      } else if (_scrolled > 12 && m.extentAfter > 0) {
        // Dengan TalkBack, menu tidak boleh hilang karena menggulir.
        if (!MediaQuery.accessibleNavigationOf(context)) _showBar(false);
      }
    } else if (n is ScrollEndNotification) {
      _scrolled = 0;
      if (m.extentBefore <= 0 || m.extentAfter <= 0) _showBar(true);
    }
    return false;
  }

  /// Isi jadi terlalu pendek untuk digulir: menu kembali.
  bool _onMetrics(int page, ScrollMetricsNotification n) {
    if (page == _selectedIndex &&
        n.depth == 0 &&
        n.metrics.axis == Axis.vertical &&
        n.metrics.maxScrollExtent <= 0) {
      _showBar(true);
    }
    return false;
  }

  @override
  void dispose() {
    _hide.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<PodProvider>().syncData();
    });
  }

  void _select(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    _scrolled = 0;
    setState(() => _selectedIndex = index);
    _showBar(true);
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    // Back dari tab lain kembali ke Tracker dulu, baru keluar aplikasi.
    return PopScope(
      canPop: _selectedIndex == _trackerIndex,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(_trackerIndex);
      },
      child: Scaffold(
        // Isi lewat di belakang menu. Selagi papan ketik terbuka tidak, supaya
        // daftar tidak memanjang ke bawah papan ketik.
        extendBody: !keyboard,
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
        body: IndexedStack(index: _selectedIndex, children: [
          for (final (i, page) in _pages.indexed)
            NotificationListener<ScrollMetricsNotification>(
              onNotification: (n) => _onMetrics(i, n),
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) => _onScroll(i, n),
                child: page,
              ),
            ),
        ]),
        // Kotak tombol selalu setinggi ini dan posisinya tetap: hanya tombol di
        // dalamnya yang turun, jadi papan ketik tidak membuatnya meloncat. Di
        // tab lain kotaknya kosong (snackbar mengabaikannya).
        floatingActionButtonLocation: const _LowerFabLocation(_barSpace),
        floatingActionButton: _selectedIndex == _trackerIndex
            ? SizedBox(
                width: 56,
                height: 56 + _barSpace,
                child: AnimatedBuilder(
                  animation: _hide,
                  builder: (context, child) => Padding(
                    padding: EdgeInsets.only(
                        top: keyboard
                            ? 0
                            : _barSpace *
                                Curves.easeInOutCubic.transform(_hide.value)),
                    child: child,
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    // Muncul membesar dari tengah tombolnya sendiri.
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutBack,
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: FloatingActionButton(
                        tooltip: tr('Tambah pod', 'Add pod'),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const AddConfigScreen()));
                        },
                        child: const Icon(Icons.add_rounded, size: 28),
                      ),
                    ),
                  ),
                ),
              )
            // Tipe yang sama: Scaffold tidak menganimasikan pergantiannya.
            : const SizedBox.shrink(),
        bottomNavigationBar: IgnorePointer(
          ignoring: !_barShown,
          child: ExcludeSemantics(
            excluding: !_barShown,
            child: AnimatedBuilder(
              animation: _hide,
              builder: (context, child) => Transform.translate(
                offset: Offset(
                    0,
                    (_barSpace + safeBottom + 1) *
                        Curves.easeInOutCubic.transform(_hide.value)),
                child: child,
              ),
              child: PodTabBar(
                selectedIndex: _selectedIndex,
                onSelected: _select,
                tabs: [
                  for (var i = 0; i < _titles.length; i++)
                    PodTab(icon: _icons[i], label: _titles[i]),
                ],
              ),
            ),
          ),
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

/// Posisi tombol tambah biasa, diturunkan sejauh [drop].
@immutable
class _LowerFabLocation extends FloatingActionButtonLocation {
  const _LowerFabLocation(this.drop);
  final double drop;

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) =>
      FloatingActionButtonLocation.endFloat.getOffset(geometry) + Offset(0, drop);

  @override
  bool operator ==(Object other) =>
      other is _LowerFabLocation && other.drop == drop;

  @override
  int get hashCode => drop.hashCode;
}
