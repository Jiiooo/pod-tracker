import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/pod_provider.dart';
import '../splash/splash_target.dart';
import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';
import '../utils/language.dart';
import 'app_widgets.dart';
import 'pod_mark.dart';

/// Layar yang digantikan skeleton.
enum LoadShape { tracker, stats, archive, guide, profile }

/// Muat pertama, saat belum ada apa pun untuk ditampilkan: garis 2 dp, lalu
/// kartu di atas skeleton yang makin terus terang selama data belum datang.
/// "Coba lagi" memanggil [onRetry]; provider yang mengabaikan jawaban lama.
class FirstLoad extends StatefulWidget {
  const FirstLoad({super.key, required this.shape, this.onRetry});

  final LoadShape shape;
  final VoidCallback? onRetry;

  static const fade = Duration(milliseconds: 250);

  @override
  State<FirstLoad> createState() => _FirstLoadState();
}

class _FirstLoadState extends State<FirstLoad> with SingleTickerProviderStateMixin {
  /// 0: skeleton polos, 1: memuat, 2: lambat, 3: tawarkan coba lagi.
  int _stage = 0;
  Timer? _timer;
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    lowerBound: 0.45,
    animationBehavior: AnimationBehavior.preserve,
  )..repeat(reverse: true);

  static List<String> get _messages => [
        tr('Memuat data…', 'Loading data…'),
        tr('Koneksinya lambat. Masih memuat…', 'Slow connection. Still loading…'),
        tr('Belum berhasil juga. Periksa internetmu.',
            'Still not working. Check your internet.'),
      ];

  @override
  void initState() {
    super.initState();
    // Waktu dihitung sejak terlihat, bukan selagi tertutup splash.
    if (!afterReveal(context, _start)) _start();
  }

  void _start() {
    if (mounted) _after(const Duration(milliseconds: 800), 1);
  }

  void _after(Duration wait, int stage) {
    _timer?.cancel();
    _timer = Timer(wait, () {
      setState(() => _stage = stage);
      // Lambat pada detik ke-5, menyerah pada detik ke-15.
      if (stage == 1) _after(const Duration(milliseconds: 4200), 2);
      if (stage == 2) _after(const Duration(seconds: 10), 3);
    });
  }

  void _retry() {
    widget.onRetry!();
    setState(() => _stage = 1);
    _after(const Duration(seconds: 5), 2);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = _stage == 0 ? null : _card(context);
    final list = ListView(
      // Kartu dengan huruf besar di layar pendek harus tetap bisa digulir ke tombolnya.
      physics: card == null
          ? const NeverScrollableScrollPhysics()
          : const ClampingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
          Sp.l, Sp.m, Sp.l, Sp.l + MediaQuery.paddingOf(context).bottom),
      children: _blocks(context, card),
    );
    return Column(children: [
      const LinearProgressIndicator(minHeight: 2),
      Expanded(
        child: MaxWidth(
          width: 640,
          // Sesudah ada kartu, teksnya yang dibacakan.
          child: Semantics(
              label: card == null ? tr('Memuat data', 'Loading data') : null,
              child: list),
        ),
      ),
    ]);
  }

  /// Blok abu berdenyut.
  Widget _bone(BuildContext context, double height,
          {double width = double.infinity, double radius = Rd.chip}) =>
      FadeTransition(
        opacity: _pulse,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
                // Di tema terang surfaceRaised nyaris sama dengan latar.
                color: context.tokens.isDark
                    ? context.tokens.surfaceRaised
                    : context.tokens.outline,
                borderRadius: BorderRadius.circular(radius)),
          ),
        ),
      );

  /// Susunan yang menyerupai layar aslinya; [card] menggantikan blok besarnya.
  List<Widget> _blocks(BuildContext context, Widget? card) {
    Widget bone(double h, {double width = double.infinity, double r = Rd.chip}) =>
        _bone(context, h, width: width, radius: r);
    Widget hero(double height) => AnimatedSwitcher(
          duration: FirstLoad.fade,
          child: card ?? bone(height, r: Rd.card),
        );
    Widget pair(double height) => Row(children: [
          Expanded(child: bone(height, r: Rd.card)),
          const SizedBox(width: Sp.m),
          Expanded(child: bone(height, r: Rd.card)),
        ]);
    const gap = SizedBox(height: Sp.m);
    return switch (widget.shape) {
      LoadShape.tracker => [
          Row(children: [
            Expanded(child: bone(52, r: Rd.field)),
            const SizedBox(width: Sp.s),
            bone(52, width: 52, r: Rd.field),
          ]),
          gap,
          hero(232),
          gap,
          bone(232, r: Rd.card),
        ],
      LoadShape.stats => [
          pair(108),
          gap,
          pair(108),
          gap,
          hero(232),
          gap,
          bone(232, r: Rd.card),
        ],
      LoadShape.archive => [
          hero(184),
          for (var i = 0; i < 5; i++) ...[
            const SizedBox(height: Sp.s),
            bone(84, r: Rd.card),
          ],
        ],
      LoadShape.guide => [
          bone(14),
          const SizedBox(height: Sp.s),
          bone(14, width: 220),
          const SizedBox(height: Sp.l),
          hero(184),
          for (var i = 0; i < 4; i++) ...[gap, bone(76, r: Rd.card)],
        ],
      LoadShape.profile => [
          if (card == null)
            Center(child: SizedBox(width: 112, child: bone(112, r: 56)))
          else
            hero(184),
          const SizedBox(height: Sp.l),
          Center(child: SizedBox(width: 160, child: bone(20))),
          const SizedBox(height: Sp.s),
          Center(child: SizedBox(width: 220, child: bone(14))),
          const SizedBox(height: Sp.xxxl),
          bone(72, r: Rd.card),
          gap,
          bone(72, r: Rd.card),
          gap,
          bone(144, r: Rd.card),
        ],
    };
  }

  Widget _card(BuildContext context) {
    final message = _messages[_stage - 1];
    return Container(
      key: const Key('first-load-card'),
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 184),
      padding: const EdgeInsets.all(Sp.xxl),
      decoration: BoxDecoration(
        color: context.scheme.surface,
        borderRadius: Rd.cardR,
        border: Border.all(color: context.tokens.outline),
        boxShadow: context.tokens.cardShadow,
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const ExcludeSemantics(child: WorkingPod()),
        const SizedBox(height: Sp.m),
        Semantics(
          container: true,
          liveRegion: true,
          label: message,
          child: ExcludeSemantics(
            child: AnimatedSwitcher(
              duration: FirstLoad.fade,
              child: Text(message,
                  key: ValueKey(message),
                  style: context.text.titleSmall,
                  textAlign: TextAlign.center),
            ),
          ),
        ),
        if (_stage == 3 && widget.onRetry != null) ...[
          const SizedBox(height: Sp.l),
          FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
              onPressed: _retry,
              child: Text(tr('Coba lagi', 'Try again'))),
        ],
      ]),
    );
  }
}

/// Sinkron pertama gagal dan tidak ada apa pun untuk ditampilkan.
class SyncFailedState extends StatelessWidget {
  const SyncFailedState({super.key});

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: tr('Data belum termuat', "Data didn't load"),
        // Belum ada data di HP, jadi teks banner sinkron tidak cocok di sini.
        message: tr('Periksa internetmu, lalu coba lagi.',
            'Check your internet, then try again.'),
        actionLabel: tr('Coba lagi', 'Try again'),
        actionIcon: Icons.refresh_rounded,
        onAction: context.read<PodProvider>().retry,
      );
}
