import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';

/// Satu tujuan di dok navigasi.
class DockItem {
  const DockItem({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

/// Dok navigasi melayang. Tab aktif melebar menjadi pil berisi cairan cyan:
/// saat berpindah ia meregang seperti tetesan, dan ikon yang dilewatinya ikut
/// terwarnai. Bisa diketuk atau digeser dengan jari. Gerakannya tidak dikurangi
/// oleh pengaturan "hapus animasi" Android.
class FloatingDock extends StatefulWidget {
  const FloatingDock({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const height = 64.0;
  static const bottomGap = 12.0;
  static const duration = Duration(milliseconds: 450);

  /// Sedikit memantul melewati target.
  static const spring = Cubic(.34, 1.56, .64, 1);

  static double sideMargin(double screenWidth) => screenWidth < 340 ? 10 : 16;

  @override
  State<FloatingDock> createState() => _FloatingDockState();
}

const _pad = 6.0;
const _iconSize = 23.0;
const _gap = 6.0;
const _pillHeight = 50.0;
const _minTab = 48.0;

/// Regangan paling panjang di luar lebar pil.
const _maxStretch = 40.0;

class _FloatingDockState extends State<FloatingDock>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: FloatingDock.duration,
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );

  /// Bobot lebar tiap tab (jumlahnya selalu 1) pada awal gerakan.
  late List<double> _fromWeights = _target(widget.selectedIndex);

  /// Tepi pil pada awal gerakan.
  double _fromLeft = 0, _fromRight = 0;

  /// Ukuran tata letak terakhir.
  double _inner = 0, _tab = 0, _active = 0;

  bool _towardsRight = true;

  /// Tarikan kecil pil ke arah jari.
  double _lean = 0;

  Offset _down = Offset.zero;
  bool _sliding = false;

  List<double> _target(int sel) => [
    for (var i = 0; i < widget.items.length; i++) i == sel ? 1.0 : 0.0,
  ];

  /// Lebar tidak memantul agar tab lain tidak pernah lebih sempit dari batas.
  List<double> _weights(int sel) {
    final p = Curves.easeOutCubic.transform(_c.value);
    final to = _target(sel);
    return [
      for (var i = 0; i < to.length; i++)
        _fromWeights[i] + (to[i] - _fromWeights[i]) * p,
    ];
  }

  /// Tepi pil sekarang. Tepi depan memimpin dengan pegas, tepi belakang
  /// menyusul, sehingga pil meregang selagi berjalan.
  (double, double) _edges(int sel) {
    final toLeft = sel * _tab;
    final toRight = toLeft + _active;
    if (_c.value >= 1) {
      return (toLeft + math.min(_lean, 0), toRight + math.max(_lean, 0));
    }
    final lead = FloatingDock.spring.transform(_c.value);
    final trail = Curves.easeInOutCubic.transform(_c.value);
    final right = toLeft + toRight >= _fromLeft + _fromRight;
    double l, r;
    if (right) {
      r = math.min(_fromRight + (toRight - _fromRight) * lead, toRight + 7);
      l = math.max(
        _fromLeft + (toLeft - _fromLeft) * trail,
        r - _active - _maxStretch,
      );
    } else {
      l = math.max(_fromLeft + (toLeft - _fromLeft) * lead, toLeft - 7);
      r = math.min(
        _fromRight + (toRight - _fromRight) * trail,
        l + _active + _maxStretch,
      );
    }
    l += math.min(_lean, 0);
    r += math.max(_lean, 0);
    // Mentok di dinding dok: tetesannya terjepit, tidak keluar.
    return (math.max(l, 0), math.min(r, _inner));
  }

  /// Mulai gerakan baru dari posisi sekarang, jadi ketukan beruntun mulus.
  void _restart(int from) {
    if (_tab == 0) return;
    final (l, r) = _edges(from);
    _fromWeights = _weights(from);
    _fromLeft = l;
    _fromRight = r;
    _towardsRight = widget.selectedIndex == from
        ? _lean >= 0
        : widget.selectedIndex > from;
    _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(FloatingDock old) {
    super.didUpdateWidget(old);
    if (old.selectedIndex != widget.selectedIndex) _restart(old.selectedIndex);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _select(int i) {
    if (i == widget.selectedIndex) return;
    HapticFeedback.selectionClick();
    widget.onSelected(i);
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
  }

  void _slide(DragUpdateDetails d) {
    if (!_sliding) return;
    // 1 = garis tepi dok.
    final x = d.localPosition.dx - _pad - 1;
    final sel = widget.selectedIndex;
    // Posisi tab saat [sel] aktif. Tab yang baru dipilih selalu tetap di bawah
    // jari, jadi pilihannya tidak bolak-balik di batas tab.
    final left = sel * _tab;
    var i = sel;
    if (x < left) {
      i = (x / _tab).floor();
    } else if (x >= left + _active) {
      i = sel + 1 + ((x - left - _active) / _tab).floor();
    }
    i = i.clamp(0, widget.items.length - 1);
    final centre = i * _tab + _active / 2;
    setState(() => _lean = ((x - centre) * 0.2).clamp(-9.0, 9.0));
    _select(i);
  }

  void _slideEnd() {
    if (_lean == 0) return;
    setState(() {
      _restart(widget.selectedIndex);
      _lean = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final scheme = context.scheme;
    // Huruf besar dibatasi; label penuhnya tetap dibaca TalkBack.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    final style = context.text.labelLarge!.copyWith(
      fontWeight: FontWeight.w700,
    );
    final labels = [
      for (final item in widget.items) _measure(item.label, style, scaler),
    ];

    return Semantics(
      container: true,
      explicitChildNodes: true,
      role: SemanticsRole.tabBar,
      child: GestureDetector(
        excludeFromSemantics: true,
        onHorizontalDragDown: (d) => _down = d.globalPosition,
        onHorizontalDragStart: _slideStart,
        onHorizontalDragUpdate: _slide,
        onHorizontalDragEnd: (_) => _slideEnd(),
        onHorizontalDragCancel: _slideEnd,
        child: Container(
          height: FloatingDock.height,
          padding: const EdgeInsets.symmetric(horizontal: _pad),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(FloatingDock.height / 2),
            border: Border.all(color: t.outline),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: t.isDark ? 0.5 : 0.12),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final n = widget.items.length;
              final inner = box.maxWidth;
              // Lebar pil sama untuk semua tab: seukuran label terpanjang,
              // selama tab lain masih selebar 48 dp.
              final want = _iconSize + _gap + labels.reduce(math.max) + 32;
              // Di layar lebar pil tidak boleh lebih sempit dari tab lain, supaya
              // tab yang dipilih lewat geseran tetap berada di bawah jari.
              final active = math.max(
                math.max(_minTab, inner / n),
                math.min(math.max(want, 104.0), inner - (n - 1) * _minTab),
              );
              if (inner != _inner || active != _active) {
                // Ukuran berubah (putar layar, ganti bahasa): langsung ke tempat.
                if (_c.isAnimating) _c.value = 1;
                _inner = inner;
                _active = active;
                _tab = (inner - active) / (n - 1);
              }
              return AnimatedBuilder(
                animation: _c,
                builder: (context, _) =>
                    _layers(context, style, scaler, labels),
              );
            },
          ),
        ),
      ),
    );
  }

  static double _measure(String text, TextStyle style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textScaler: scaler,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _layers(
    BuildContext context,
    TextStyle style,
    TextScaler scaler,
    List<double> labels,
  ) {
    final scheme = context.scheme;
    final sel = widget.selectedIndex;
    final weights = _weights(sel);
    final (left, right) = _edges(sel);
    final drop = _Drop(
      left,
      right,
      (right - left - _active) / _maxStretch,
      towardsRight: _lean != 0 ? _lean > 0 : _towardsRight,
    );
    final pop = 1 + 0.16 * math.sin(math.pi * _c.value);

    Widget slot(int i, Widget child) =>
        SizedBox(width: _tab + (_active - _tab) * weights[i], child: child);

    Widget icon(int i, Color color) {
      final w = weights[i];
      // Label yang terlalu panjang mengecil agar tetap utuh.
      final fit = math.min(1.0, (_active - _iconSize - _gap - 16) / labels[i]);
      return Center(
        child: Transform.translate(
          offset: Offset(-w * (_gap + labels[i] * fit) / 2, 0),
          child: Transform.scale(
            scale: i == sel ? pop : 1,
            child: Icon(widget.items[i].icon, size: _iconSize, color: color),
          ),
        ),
      );
    }

    return Stack(
      children: [
        // Ikon pudar; juga sasaran sentuh dan yang dibaca TalkBack.
        Row(
          children: [
            for (var i = 0; i < widget.items.length; i++)
              slot(
                i,
                Semantics(
                  key: ValueKey('dock-tab-$i'),
                  container: true,
                  role: SemanticsRole.tab,
                  button: true,
                  selected: i == sel,
                  label: widget.items[i].label,
                  excludeSemantics: true,
                  onTap: () => _select(i),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _select(i),
                    child: SizedBox.expand(
                      child: icon(i, context.tokens.textSecondary),
                    ),
                  ),
                ),
              ),
          ],
        ),
        // Tinta gelap dan label, hanya terlihat di dalam cairan.
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: ClipPath(
                clipper: _DropClipper(drop),
                child: ColoredBox(
                  // Cairannya; sekaligus menutup ikon pudar di bawahnya.
                  color: scheme.primary,
                  child: Row(
                    children: [
                      for (var i = 0; i < widget.items.length; i++)
                        slot(
                          i,
                          Stack(
                            fit: StackFit.expand,
                            children: [
                              icon(i, scheme.onPrimary),
                              _label(i, weights[i], labels[i], style, scaler),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _label(
    int i,
    double w,
    double width,
    TextStyle style,
    TextScaler scaler,
  ) {
    final fit = math.min(1.0, (_active - _iconSize - _gap - 16) / width);
    // Hanya tab terpilih, dan baru sesudah slotnya cukup terbuka: tanpa bayangan
    // teks lama selagi pil berjalan.
    final shown = i == widget.selectedIndex
        ? ((w - 0.35) / 0.65).clamp(0.0, 1.0)
        : 0.0;
    return Opacity(
      opacity: shown,
      child: Transform.translate(
        offset: Offset(w * (_iconSize + _gap) / 2 + 10 * (1 - shown), 0),
        child: Transform.scale(
          scale: fit,
          child: OverflowBox(
            minWidth: 0,
            minHeight: 0,
            maxWidth: double.infinity,
            child: Text(
              widget.items[i].label,
              maxLines: 1,
              softWrap: false,
              textScaler: scaler,
              style: style.copyWith(color: context.scheme.onPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bentuk cairan: kapsul saat diam, tetesan selagi meregang.
@immutable
class _Drop {
  const _Drop(
    this.left,
    this.right,
    double stretch, {
    required this.towardsRight,
  }) : stretch = stretch < 0 ? 0 : (stretch > 1 ? 1 : stretch);

  final double left, right, stretch;
  final bool towardsRight;

  Path path(Size size) {
    final cy = size.height / 2;
    final head = _pillHeight / 2 - 1.5 * stretch;
    final tail = head - 7 * stretch;
    final rl = towardsRight ? tail : head;
    final rr = towardsRight ? head : tail;
    final xl = left + rl;
    final xr = right - rr;
    // Lengkung mulus dari ekor ke kepala, tanpa sudut.
    final bend = (xr - xl) * 0.45;
    return Path()
      ..moveTo(xl, cy - rl)
      ..cubicTo(xl + bend, cy - rl, xr - bend, cy - rr, xr, cy - rr)
      ..arcToPoint(Offset(xr, cy + rr), radius: Radius.circular(rr))
      ..cubicTo(xr - bend, cy + rr, xl + bend, cy + rl, xl, cy + rl)
      ..arcToPoint(Offset(xl, cy - rl), radius: Radius.circular(rl))
      ..close();
  }

  @override
  bool operator ==(Object other) =>
      other is _Drop &&
      other.left == left &&
      other.right == right &&
      other.stretch == stretch &&
      other.towardsRight == towardsRight;

  @override
  int get hashCode => Object.hash(left, right, stretch, towardsRight);
}

class _DropClipper extends CustomClipper<Path> {
  const _DropClipper(this.drop);
  final _Drop drop;

  @override
  Path getClip(Size size) => drop.path(size);

  @override
  bool shouldReclip(_DropClipper old) => old.drop != drop;
}
