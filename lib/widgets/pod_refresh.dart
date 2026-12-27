import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../utils/language.dart';
import 'pod_mark.dart';

/// Tarik-untuk-segarkan: isi mengikuti jari, pod terisi seiring tarikan, lalu
/// cairannya bergoyang dan beruap selama [onRefresh] berjalan.
class PodRefresh extends StatefulWidget {
  const PodRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.enabled = true,
    this.reportsFailure,
  });

  /// True bila data berhasil disegarkan.
  final Future<bool> Function() onRefresh;
  final Widget child;
  final bool enabled;

  /// False bila layar sudah menampilkan kegagalannya sendiri.
  final bool Function()? reportsFailure;

  static const threshold = 72.0;

  /// Indikator menunggu paling lama segini; permintaannya boleh terus jalan.
  static const patience = Duration(seconds: 15);

  @override
  State<PodRefresh> createState() => _PodRefreshState();
}

class _PodRefreshState extends State<PodRefresh> with TickerProviderStateMixin {
  /// Jarak indikator, dalam piksel.
  late final _pull = AnimationController.unbounded(
      vsync: this, animationBehavior: AnimationBehavior.preserve);
  late final _loop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
      animationBehavior: AnimationBehavior.preserve);
  bool _refreshing = false;

  /// Geseran ini dimulai di puncak daftar.
  bool _fromTop = false;
  Timer? _limit;

  @override
  void dispose() {
    _limit?.cancel();
    _pull.dispose();
    _loop.dispose();
    super.dispose();
  }

  void _drag(double delta) {
    final before = _pull.value;
    _pull.value = (before + delta).clamp(0.0, PodRefresh.threshold * 1.6);
    if (before < PodRefresh.threshold && _pull.value >= PodRefresh.threshold) {
      HapticFeedback.mediumImpact();
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (!widget.enabled || _refreshing || n.depth != 0 || n.metrics.axis != Axis.vertical) {
      return false;
    }
    if (n is ScrollStartNotification) {
      _fromTop = n.metrics.pixels <= n.metrics.minScrollExtent;
    } else if (n is OverscrollNotification &&
        _fromTop &&
        n.overscroll < 0 &&
        n.dragDetails != null) {
      _drag(-n.overscroll * 0.5);
    } else if (n is ScrollUpdateNotification && _pull.value > 0 && n.dragDetails != null) {
      _drag(-(n.scrollDelta ?? 0));
    } else if (n is ScrollEndNotification && _pull.value > 0) {
      if (_pull.value < PodRefresh.threshold) {
        _settle(0);
      } else {
        _run();
      }
    }
    return false;
  }

  Future<void> _run() async {
    if (_refreshing || !widget.enabled) return;
    setState(() => _refreshing = true);
    _settle(PodRefresh.threshold);
    _loop.repeat();
    final done = Completer<bool>();
    void finish(bool ok) {
      if (!done.isCompleted) done.complete(ok);
    }

    _limit = Timer(PodRefresh.patience, () => finish(false));
    widget.onRefresh().then(finish, onError: (Object e) {
      debugPrint('Refresh Error: $e');
      finish(false);
    });
    final ok = await done.future;
    _limit?.cancel();
    if (!mounted) return;
    _loop.stop();
    setState(() => _refreshing = false);
    _settle(0);
    if (!ok && (widget.reportsFailure?.call() ?? true)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(tr('Belum bisa menyegarkan. Periksa internetmu.',
                "Couldn't refresh. Check your internet."))));
    }
  }

  void _settle(double to) =>
      _pull.animateTo(to, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    // Pohon tetap sama saat dimatikan, agar isinya (kolom ketik) tidak dibuat ulang.
    final content = NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ScrollConfiguration(
        behavior: widget.enabled
            ? ScrollConfiguration.of(context).copyWith(
                overscroll: false,
                physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()))
            : ScrollConfiguration.of(context),
        child: AnimatedBuilder(
          animation: Listenable.merge([_pull, _loop]),
          child: widget.child,
          builder: (context, child) {
            final pull = _pull.value.clamp(0.0, double.infinity);
            return ClipRect(
              child: Stack(fit: StackFit.passthrough, children: [
                Transform.translate(offset: Offset(0, pull), child: child),
                if (pull > 0)
                  Positioned(
                    top: pull - 66,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Semantics(
                        container: true,
                        liveRegion: _refreshing,
                        label: _refreshing
                            ? tr('Menyegarkan', 'Refreshing')
                            : tr('Tarik untuk segarkan', 'Pull to refresh'),
                        child: ExcludeSemantics(
                          // Kecil di awal tarikan agar utuh di celah yang sempit.
                          child: Transform.scale(
                            scale: (pull / PodRefresh.threshold).clamp(0.45, 1.0),
                            alignment: Alignment.bottomCenter,
                            child: PodMark(
                              height: 64,
                              level: _refreshing
                                  ? 0.62 + 0.12 * math.sin(_loop.value * 2 * math.pi)
                                  : pull / PodRefresh.threshold,
                              wave: _loop.value,
                              vapour: _refreshing ? _loop.value : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ]),
            );
          },
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      customSemanticsActions: widget.enabled
          ? {CustomSemanticsAction(label: tr('Segarkan', 'Refresh')): _run}
          : null,
      child: content,
    );
  }
}
