import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../splash/vape_mark.dart';
import '../theme/app_tokens.dart';

/// Satu tab: ikon di dalam pod dan label di bawahnya.
class PodTab {
  const PodTab({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

/// Menu bawah "pod terisi": tiap tab sebuah pod kecil berbentuk seperti logo.
/// Pod aktif berisi cairan cyan dan tutupnya menyala. Ketuk: pod lama surut,
/// pod baru terisi. Geser jari: cairannya ikut mengalir. Gerakannya tidak
/// dikurangi oleh pengaturan "hapus animasi" Android.
class PodTabBar extends StatefulWidget {
  const PodTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<PodTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Tinggi tanpa safe area.
  static const height = 76.0;

  /// Lama isi/surut saat diketuk.
  static const fill = Duration(milliseconds: 500);

  @override
  State<PodTabBar> createState() => PodTabBarState();
}

class PodTabBarState extends State<PodTabBar>
    with SingleTickerProviderStateMixin {
  late final liquid = PodLiquid(widget.tabs.length, widget.selectedIndex);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  final _art = _PodArt();

  Offset _down = Offset.zero;
  bool _sliding = false;
  int _slideFrom = 0;

  /// Tab terakhir yang dipilih geseran ini.
  int _slideTo = 0;
  double _lastX = 0;
  Duration? _lastStamp;

  /// Lebar isi terakhir, untuk mengubah posisi jari menjadi tab.
  double _width = 1;

  @visibleForTesting
  bool get ticking => _ticker.isActive;

  void _wake() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (!liquid.step(dt)) _ticker.stop();
  }

  @override
  void didUpdateWidget(PodTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Tab diganti dari luar (tombol Kembali) saat menggeser: geseran batal.
    if (_sliding &&
        oldWidget.selectedIndex != widget.selectedIndex &&
        widget.selectedIndex != _slideTo) {
      _sliding = false;
    }
    if (oldWidget.selectedIndex != widget.selectedIndex && !_sliding) {
      liquid.pourTo(widget.selectedIndex);
      _wake();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    liquid.dispose();
    _art.dispose();
    super.dispose();
  }

  void _tap(int i) {
    if (i == widget.selectedIndex) {
      // Pod aktif diketuk lagi: diguncang sedikit, itu saja.
      HapticFeedback.lightImpact();
      liquid.shake(i);
    } else {
      HapticFeedback.selectionClick();
      liquid.puffWhenFull(i);
      widget.onSelected(i);
    }
    _wake();
  }

  /// Geseran mendatar saja, dan bukan dari tepi layar (gestur Kembali).
  void _slideStart(DragStartDetails d) {
    final moved = d.globalPosition - _down;
    final insets = MediaQuery.systemGestureInsetsOf(context);
    final width = MediaQuery.sizeOf(context).width;
    _sliding =
        moved.dx.abs() >= moved.dy.abs() &&
        _down.dx >= insets.left &&
        _down.dx <= width - insets.right;
    _lastX = d.localPosition.dx;
    _lastStamp = d.sourceTimeStamp;
    _slideFrom = _slideTo = widget.selectedIndex;
  }

  void _slide(DragUpdateDetails d, double left) {
    if (!_sliding) return;
    final x = d.localPosition.dx - left;
    final slot = _width / widget.tabs.length;
    final stamp = d.sourceTimeStamp;
    final gap = stamp != null && _lastStamp != null
        ? (stamp - _lastStamp!).inMicroseconds / 1e6
        : 0.0;
    final speed = (d.localPosition.dx - _lastX) / math.max(gap, 0.016);
    _lastX = d.localPosition.dx;
    _lastStamp = stamp;
    liquid.follow(x / slot - 0.5, speed);
    _wake();
    final i = (x / slot).floor().clamp(0, widget.tabs.length - 1);
    if (i != widget.selectedIndex) {
      HapticFeedback.selectionClick();
      _slideTo = i;
      widget.onSelected(i);
    }
  }

  void _slideEnd() {
    if (!_sliding) return;
    _sliding = false;
    liquid.pourTo(widget.selectedIndex);
    // Berhenti di tab baru: satu uap kecil dari tutupnya.
    if (widget.selectedIndex != _slideFrom) {
      liquid.puffWhenFull(widget.selectedIndex, puffs: 1);
    }
    _wake();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final scheme = context.scheme;
    // Huruf besar dibatasi; yang masih tidak muat mengecil, tidak dipotong.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    _art.update(
      icons: [for (final tab in widget.tabs) tab.icon],
      grey: t.textSecondary,
      ink: scheme.onPrimary,
      liquid: scheme.primary,
      surface: scheme.surface,
      // Uap pucat di tema gelap; di tema terang warna aksen supaya terlihat.
      vapour: scheme.brightness == Brightness.dark
          ? const Color(0xFFCFF6FD)
          : scheme.primary,
    );
    final label = context.text.labelSmall!.copyWith(
      fontSize: 11.5,
      height: 1.2,
    );

    return Material(
      color: scheme.surface,
      // Garis di belakang isi, supaya tidak memotong uap.
      borderOnForeground: false,
      shape: Border(top: BorderSide(color: t.outline)),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: SizedBox(
          height: PodTabBar.height,
          child: LayoutBuilder(
            builder: (context, box) {
              _width = math.min(box.maxWidth, 520);
              final left = (box.maxWidth - _width) / 2;
              return Semantics(
                container: true,
                explicitChildNodes: true,
                role: SemanticsRole.tabBar,
                child: GestureDetector(
                  excludeFromSemantics: true,
                  onHorizontalDragDown: (d) => _down = d.globalPosition,
                  onHorizontalDragStart: _slideStart,
                  onHorizontalDragUpdate: (d) => _slide(d, left),
                  onHorizontalDragEnd: (_) => _slideEnd(),
                  onHorizontalDragCancel: _slideEnd,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: left),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _PodTabPainter(liquid, _art),
                        child: Row(
                          children: [
                            for (final (i, tab) in widget.tabs.indexed)
                              Expanded(child: _slot(i, tab, label, scaler)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _slot(int i, PodTab tab, TextStyle style, TextScaler scaler) {
    final selected = i == widget.selectedIndex;
    return Semantics(
      key: ValueKey(tab.icon),
      container: true,
      role: SemanticsRole.tab,
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      onTap: () => _tap(i),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tap(i),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(1, 0, 1, 4),
            child: SizedBox(
              height: 17,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tab.label,
                  maxLines: 1,
                  softWrap: false,
                  textScaler: scaler,
                  style: style.copyWith(
                    color: selected
                        ? context.scheme.primary
                        : context.tokens.textSecondary,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keadaan cairan semua pod. Hanya pelukisnya yang diberi tahu tiap frame.
class PodLiquid extends ChangeNotifier {
  PodLiquid(this.count, int selected)
    : levels = List.generate(count, (i) => i == selected ? 1.0 : 0.0),
      slosh = List.filled(count, 0.0),
      shaking = List.filled(count, 0.0),
      puffAge = List.filled(count, -1.0),
      puffCount = List.filled(count, 0),
      _from = List.filled(count, 0.0),
      _to = List.filled(count, 0.0);

  static const puffLife = 0.75;

  /// Jeda antar gumpalan dalam satu semburan, detik.
  static const puffStagger = 0.07;

  final int count;

  /// Isi tiap pod, 0..1.
  final List<double> levels;

  /// Tinggi gelombang tiap pod, dalam piksel; mereda sendiri.
  final List<double> slosh;

  /// Sisa waktu guncangan, detik.
  final List<double> shaking;

  /// Umur uap tiap pod, detik; negatif = tidak ada.
  final List<double> puffAge;

  /// Banyak gumpalan pada semburan itu.
  final List<int> puffCount;

  final List<double> _from;
  final List<double> _to;
  double _progress = 1;
  bool _following = false;
  int _awaiting = -1;
  int _awaitingCount = 4;

  /// Kemiringan permukaan (piksel di tepi pod) akibat kecepatan jari.
  double tilt = 0;
  double _tiltSpeed = 0;
  double _tiltGoal = 0;

  /// Fase gelombang.
  double phase = 0;

  /// Tuang dari tinggi sekarang ke pod [i], jadi ketukan beruntun mulus.
  void pourTo(int i) {
    _following = false;
    _tiltGoal = 0;
    for (var p = 0; p < count; p++) {
      _from[p] = levels[p];
      _to[p] = p == i ? 1 : 0;
      if (_from[p] != _to[p]) slosh[p] = 3.2;
    }
    _progress = 0;
    if (_awaiting != i) _awaiting = -1;
  }

  /// Cairan mengikuti jari di posisi [at] (0 = tengah pod pertama).
  void follow(double at, double speed) {
    _following = true;
    _awaiting = -1;
    final x = at.clamp(0.0, count - 1.0);
    for (var p = 0; p < count; p++) {
      _to[p] = math.max(0.0, 1 - (x - p).abs());
      if (_to[p] > 0) slosh[p] = math.max(slosh[p], 1.6);
    }
    _tiltGoal = (speed * 0.006).clamp(-6.0, 6.0);
  }

  void shake(int i) {
    shaking[i] = 0.45;
    slosh[i] = 4;
    puffAge[i] = 0;
    puffCount[i] = 4;
  }

  /// Uap keluar begitu cairannya sampai.
  void puffWhenFull(int i, {int puffs = 4}) {
    _awaiting = i;
    _awaitingCount = puffs;
  }

  /// Maju [dt] detik. False bila cairan sudah tenang.
  bool step(double dt) {
    var busy = false;
    phase += dt * 14;
    if (_following) {
      final k = 1 - math.exp(-dt * 22);
      for (var p = 0; p < count; p++) {
        levels[p] += (_to[p] - levels[p]) * k;
        if ((_to[p] - levels[p]).abs() < 0.004) {
          levels[p] = _to[p];
        } else {
          busy = true;
        }
      }
      // Jari diam: kemiringan kembali datar.
      _tiltGoal *= math.exp(-dt * 12);
    } else if (_progress < 1) {
      _progress = math.min(
        1,
        _progress + dt * 1000 / PodTabBar.fill.inMilliseconds,
      );
      final eased = Curves.easeInOutCubic.transform(_progress);
      for (var p = 0; p < count; p++) {
        levels[p] = _from[p] + (_to[p] - _from[p]) * eased;
      }
      busy = true;
    }
    if (_awaiting >= 0 && levels[_awaiting] > 0.8) {
      puffAge[_awaiting] = 0;
      puffCount[_awaiting] = _awaitingCount;
      _awaiting = -1;
    }
    // Pegas teredam, dalam langkah kecil supaya stabil di frame yang lambat.
    for (var left = math.min(dt, 0.1); left > 0; left -= 0.016) {
      final h = math.min(left, 0.016);
      _tiltSpeed += ((_tiltGoal - tilt) * 220 - _tiltSpeed * 11) * h;
      tilt += _tiltSpeed * h;
    }
    if (tilt.abs() < 0.08 && _tiltSpeed.abs() < 1 && _tiltGoal.abs() < 0.08) {
      tilt = _tiltSpeed = _tiltGoal = 0;
    } else {
      busy = true;
    }
    final calm = math.exp(-dt * 5);
    for (var p = 0; p < count; p++) {
      slosh[p] *= calm;
      if (slosh[p] < 0.12) {
        slosh[p] = 0;
      } else {
        busy = true;
      }
      if (shaking[p] > 0) {
        shaking[p] = math.max(0, shaking[p] - dt);
        busy = true;
      }
      if (puffAge[p] >= 0) {
        puffAge[p] += dt;
        if (puffAge[p] >= puffLife) puffAge[p] = -1;
        busy = true;
      }
    }
    notifyListeners();
    return busy;
  }
}

/// Bentuk, cat, dan glyph ikon yang dipakai ulang tiap frame.
class _PodArt {
  static const bodyWidth = 40.0, bodyHeight = 36.0;
  static const capWidth = 24.0, capHeight = 8.5;
  static const capTop = 6.0, bodyTop = 16.5;
  static const iconSize = 20.0;

  /// Sudut kurva kuadrat, sebanding dengan logo.
  static Path _rounded(double w, double h, Size corner) {
    final sx = w / VapeMark.bodyRect.width;
    final r = Rect.fromLTWH(-w / 2, 0, w, h);
    final cx = corner.width * sx, cy = corner.height * sx;
    return Path()
      ..moveTo(r.left + cx, r.top)
      ..lineTo(r.right - cx, r.top)
      ..quadraticBezierTo(r.right, r.top, r.right, r.top + cy)
      ..lineTo(r.right, r.bottom - cy)
      ..quadraticBezierTo(r.right, r.bottom, r.right - cx, r.bottom)
      ..lineTo(r.left + cx, r.bottom)
      ..quadraticBezierTo(r.left, r.bottom, r.left, r.bottom - cy)
      ..lineTo(r.left, r.top + cy)
      ..quadraticBezierTo(r.left, r.top, r.left + cx, r.top)
      ..close();
  }

  /// Berpusat di x = 0, atasnya di y = 0.
  final body = _rounded(bodyWidth, bodyHeight, VapeMark.bodyRadius);
  final cap = _rounded(capWidth, capHeight, VapeMark.capRadius);
  final wave = Path();

  final fill = Paint();
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;

  List<IconData> _icons = const [];
  final greyIcons = <TextPainter>[];
  final inkIcons = <TextPainter>[];
  Color grey = Colors.grey,
      ink = Colors.black,
      liquid = Colors.cyan,
      surface = Colors.black;
  Color outline = Colors.grey, capOff = Colors.grey, vapour = Colors.white;

  /// Naik tiap tampilan berubah, supaya pelukis tahu harus melukis ulang.
  int version = 0;

  void update({
    required List<IconData> icons,
    required Color grey,
    required Color ink,
    required Color liquid,
    required Color surface,
    required Color vapour,
  }) {
    if (grey == this.grey &&
        ink == this.ink &&
        liquid == this.liquid &&
        surface == this.surface &&
        vapour == this.vapour &&
        _same(icons)) {
      return;
    }
    this.grey = grey;
    this.ink = ink;
    this.liquid = liquid;
    this.surface = surface;
    this.vapour = vapour;
    _icons = icons;
    outline = grey.withValues(alpha: 0.45);
    capOff = Color.alphaBlend(grey.withValues(alpha: 0.35), surface);
    _disposeGlyphs();
    for (final icon in icons) {
      greyIcons.add(_glyph(icon, grey));
      inkIcons.add(_glyph(icon, ink));
    }
    version++;
  }

  bool _same(List<IconData> other) {
    if (other.length != _icons.length) return false;
    for (var i = 0; i < other.length; i++) {
      if (other[i] != _icons[i]) {
        return false;
      }
    }
    return true;
  }

  static TextPainter _glyph(IconData icon, Color color) => TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        fontSize: iconSize,
        height: 1,
        color: color,
      ),
    ),
  )..layout();

  void _disposeGlyphs() {
    for (final painter in greyIcons.followedBy(inkIcons)) {
      painter.dispose();
    }
    greyIcons.clear();
    inkIcons.clear();
  }

  void dispose() => _disposeGlyphs();
}

/// Satu pelukis untuk semua pod dan uapnya. Tanpa blur dan `saveLayer`.
class _PodTabPainter extends CustomPainter {
  _PodTabPainter(this.state, this._art)
    : _version = _art.version,
      super(repaint: state);

  final PodLiquid state;
  final _PodArt _art;
  final int _version;

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / state.count;
    for (var i = 0; i < state.count; i++) {
      final shake = state.shaking[i];
      final dx = shake > 0 ? math.sin(shake * 42) * 2.8 * (shake / 0.45) : 0.0;
      canvas
        ..save()
        ..translate(slot * (i + 0.5) + dx, 0);
      _pod(canvas, i);
      canvas.restore();
    }
    // Uap paling atas, boleh keluar sedikit di atas menu.
    for (var i = 0; i < state.count; i++) {
      if (state.puffAge[i] >= 0) {
        _puffs(canvas, slot * (i + 0.5), state.puffAge[i], state.puffCount[i]);
      }
    }
  }

  void _pod(Canvas canvas, int i) {
    final art = _art;
    final level = state.levels[i];
    final lit = ((level - 0.55) / 0.45).clamp(0.0, 1.0);

    canvas
      ..save()
      ..translate(0, _PodArt.capTop)
      ..drawPath(
        art.cap,
        art.fill..color = Color.lerp(art.capOff, VapeMark.cap, lit)!,
      )
      ..restore()
      ..save()
      ..translate(0, _PodArt.bodyTop)
      ..drawPath(
        art.body,
        art.line..color = Color.lerp(art.outline, art.liquid, level)!,
      );

    final glyph = art.greyIcons[i];
    final at = Offset(
      -glyph.width / 2,
      (_PodArt.bodyHeight - glyph.height) / 2,
    );
    glyph.paint(canvas, at);

    if (level > 0.001) {
      _surface(i, level);
      canvas
        ..clipPath(art.body)
        ..clipPath(art.wave)
        ..drawPath(art.wave, art.fill..color = art.liquid);
      // Tinta hanya di bawah permukaan.
      art.inkIcons[i].paint(canvas, at);
    }
    canvas.restore();
  }

  /// Daerah cairan: permukaan bergelombang dan miring, sampai dasar pod.
  void _surface(int i, double level) {
    const half = _PodArt.bodyWidth / 2 + 1;
    const bottom = _PodArt.bodyHeight + 1;
    final wave = state.slosh[i];
    // Penuh dan tenang: melewati tepi atas sedikit, tanpa garis sisa.
    final top =
        _PodArt.bodyHeight -
        (_PodArt.bodyHeight + 1) * level +
        wave * math.sin(math.pi * level.clamp(0.0, 1.0)).abs() * 0.3 +
        (level > 0.98 ? wave * 1.4 : 0);
    final tilt = state.tilt * (level < 0.02 ? 0 : 1);
    final path = _art.wave
      ..reset()
      ..moveTo(-half, bottom);
    for (var x = -half; x <= half; x += 3) {
      path.lineTo(
        x,
        top + tilt * x / half + wave * math.sin(x * 0.2 + state.phase + i),
      );
    }
    path
      ..lineTo(half, top + tilt + wave * math.sin(half * 0.2 + state.phase + i))
      ..lineTo(half, bottom)
      ..close();
  }

  /// Uap lembut: keluar sempit dari tutup, naik sambil melebar dan hanyut.
  void _puffs(Canvas canvas, double x, double age, int count) {
    final art = _art;
    const life = PodLiquid.puffLife - PodLiquid.puffStagger * 3;
    for (var k = 0; k < count; k++) {
      final p = (age - k * PodLiquid.puffStagger) / life;
      if (p <= 0 || p >= 1) continue;
      final drift =
          (k.isEven ? -1 : 1) * p * (3 + k * 1.5) + math.sin(p * 4 + k * 2) * 2;
      final centre = Offset(x + drift, _PodArt.capTop - p * (30 - k * 3));
      final radius = 3 + p * (8.5 - k * 0.5);
      // Cepat muncul, lalu memudar. Empat lingkaran bertumpuk: di tengah
      // jadi sekitar 0.48, tepinya lembut, tanpa blur.
      art.fill.color = art.vapour.withValues(
        alpha: 0.15 * math.min(1, p * 6) * math.min(1, (1 - p) * 1.8),
      );
      for (var ring = 0; ring < 4; ring++) {
        canvas.drawCircle(centre, radius * (1 - ring * 0.2), art.fill);
      }
    }
  }

  @override
  bool shouldRepaint(_PodTabPainter old) =>
      old.state != state || old._version != _version;
}
