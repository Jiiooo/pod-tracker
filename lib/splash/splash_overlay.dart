import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'splash_painter.dart';
import 'splash_target.dart';

/// Splash di atas isi aplikasi (bukan rute), sekali seumur State ini, yaitu
/// saat proses dimulai. Aplikasi dibangun dan memuat data di bawahnya.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.child});

  final Widget child;

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> with SingleTickerProviderStateMixin {
  final _covered = ValueNotifier(true);
  final _targets = SplashTargets();
  final _area = GlobalKey();
  SplashScene? _scene;
  SplashPainter? _painter;
  Ticker? _ticker;
  bool _landed = false;
  bool _aimed = false;
  Duration _last = Duration.zero;

  /// Langkah terpanjang satu frame: frame lambat menjeda pertunjukan, tidak melompatinya.
  static const _maxStep = Duration(milliseconds: 40);

  /// HP sangat lambat: tanpa sentuhan, keluar paling lambat sesudah waktu nyata ini.
  static const _patience = Duration(milliseconds: 3500);

  @override
  void initState() {
    super.initState();
    try {
      final scene = _scene = SplashScene(onHaptic: HapticFeedback.selectionClick);
      _painter = SplashPainter(scene, onError: _failed);
      _ticker = createTicker(_tick);
      // Frame pertama (pod redup) benar-benar tampil dulu, baru waktu berjalan:
      // build awal yang berat bukan bagian dari pertunjukan.
      _startAfter(2);
    } catch (_) {
      // Aplikasi harus tetap terjangkau walau splash gagal.
      _scene = null;
      _covered.value = false;
    }
  }

  void _startAfter(int frames) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted || _ticker == null) return;
        if (frames > 0) return _startAfter(frames - 1);
        _ticker!.start();
      })
      ..scheduleFrame();
  }

  void _tick(Duration elapsed) {
    final scene = _scene;
    if (scene == null) return;
    try {
      // Kotak sudah mendarat dan tergambar tepat di logonya pada frame sebelumnya.
      if (_landed) return _finish();
      if (scene.exiting) {
        final area = _area.currentContext?.findRenderObject();
        if (area is RenderBox && area.hasSize) {
          // Diputuskan saat keluar mulai: logo yang baru muncul di tengah jalan tidak
          // menarik kembali tanda yang sudah larut.
          final found = _targets.find(area);
          if (!_aimed || scene.target != null) scene.target = found ?? scene.target;
          _aimed = true;
        }
      }
      final gap = elapsed - _last;
      _last = elapsed;
      final step = gap < _maxStep ? gap : _maxStep;
      scene.advance(
        scene.clock + step.inMicroseconds / Duration.microsecondsPerSecond,
        late: elapsed >= _patience,
      );
      _landed = scene.done;
    } catch (_) {
      _finish();
    }
  }

  /// Galat saat menggambar: buang splash di frame berikutnya.
  void _failed() => WidgetsBinding.instance.addPostFrameCallback((_) => _finish());

  void _finish() {
    if (!mounted || _scene == null) return;
    _ticker
      ?..stop()
      ..dispose();
    _ticker = null;
    final scene = _scene!, painter = _painter;
    setState(() {
      _scene = null;
      _painter = null;
    });
    // Logo sungguhan baru ditampilkan sekarang.
    _covered.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      painter?.dispose();
      scene.dispose();
    });
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _painter?.dispose();
    _scene?.dispose();
    _covered.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    return SplashScope(
      targets: _targets,
      notifier: _covered,
      child: Stack(
        key: _area,
        fit: StackFit.expand,
        children: [
            widget.child,
            if (scene != null)
              ExcludeSemantics(
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                  value: SystemUiOverlayStyle.light.copyWith(
                    statusBarColor: Colors.transparent,
                    systemNavigationBarColor: splashBackground,
                  ),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      scene.resize(box.biggest);
                      return Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (e) => scene.touchDown(e.pointer, e.localPosition),
                        onPointerMove: (e) => scene.touchMove(e.pointer, e.localPosition),
                        onPointerUp: (e) => scene.touchUp(e.pointer),
                        onPointerCancel: (e) => scene.touchUp(e.pointer),
                        child: RepaintBoundary(
                          child: CustomPaint(
                            key: const Key('splash'),
                            size: Size.infinite,
                            painter: _painter,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
