import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'splash_physics.dart';
import 'vape_mark.dart';
import 'vapour_atlas.dart';

/// Latar splash: selalu gelap, sama dengan `launch_background`.
final splashBackground = AppColors.dark.background;

/// Kanvas logo di tengah splash; muat dalam lingkaran 192 dp milik Android 12.
const splashMarkSide = 224.0;

double _span(double t, double from, double length) =>
    ((t - from) / length).clamp(0.0, 1.0).toDouble();

/// Lini masa dan keadaan yang digambar; dimajukan sekali per frame.
class SplashScene extends ChangeNotifier {
  SplashScene({this.onHaptic});

  /// Paling cepat keluar; keluar selesai 0,6 detik kemudian.
  static const exitFrom = 1.40;
  static const exitLength = 0.60;

  /// Jeda setelah jari terakhir diangkat.
  static const rest = 0.7;

  /// Hanya getar dari sentuhan.
  final void Function()? onHaptic;

  final physics = SplashPhysics();
  double clock = 0;
  double? exitAt;
  double _lastLift = double.negativeInfinity;
  bool _touched = false;

  /// Saat kumparan terakhir disentuh lewat pod.
  double flaredAt = double.negativeInfinity;

  /// Tempat logo sungguhan, dalam koordinat splash; null = larut jadi uap.
  Rect? target;

  /// Kotak logo yang terakhir digambar.
  Rect? mark;
  bool _dissolved = false;

  Size size = Size.zero;
  double get exit => exitAt == null ? 0 : _span(clock, exitAt!, exitLength);
  bool get exiting => exitAt != null;
  bool get done => exit >= 1;

  Rect get markRect => Rect.fromCenter(
      center: size.center(Offset.zero), width: splashMarkSide, height: splashMarkSide);

  /// Titik di layar untuk koordinat [p] kanvas logo (posisi tengah).
  Offset onMark(Offset p) => markRect.topLeft + p * (splashMarkSide / VapeMark.canvas);
  Offset get mouth => onMark(VapeMark.capRect.topCenter);

  void resize(Size value) {
    size = value;
    physics.resize(value);
  }

  bool _onPod(Offset p) {
    final topLeft = onMark(Offset(VapeMark.bodyRect.left, VapeMark.capRect.top));
    return Rect.fromPoints(topLeft, onMark(VapeMark.bodyRect.bottomRight)).contains(p);
  }

  final _podFingers = <int>{};

  void touchDown(int id, Offset p) {
    if (exiting) return;
    _touched = true;
    physics.down(id, p);
    if (_onPod(p)) {
      _podFingers.add(id);
      flaredAt = clock;
      physics.burst(mouth, 9);
      onHaptic?.call();
    }
  }

  void touchMove(int id, Offset p) {
    if (!exiting) physics.move(id, p);
  }

  void touchUp(int id) {
    if (exiting) return;
    final at = physics.fingers[id]?.position;
    final tap = physics.up(id);
    if (tap && !_podFingers.contains(id)) {
      physics.ring(at!);
      onHaptic?.call();
    }
    _podFingers.remove(id);
    if (physics.fingers.isEmpty) _lastLift = clock;
  }

  /// [late]: sudah terlalu lama; bila layar tidak pernah disentuh, keluar sekarang.
  void advance(double now, {bool late = false}) {
    final dt = now - clock;
    clock = now;
    if (size.isEmpty) return;
    // Uap mengalir dari mulut pod sesudah kumparan panas.
    if (clock >= 0.3 && !exiting) {
      physics.pour(mouth, clock < 1.3 ? 44 : 12, dt);
    }
    physics.step(dt);
    if (exitAt == null &&
        ((late && !_touched) ||
            (clock >= exitFrom && physics.fingers.isEmpty && clock - _lastLift >= rest))) {
      exitAt = clock;
    }
    if (exiting && target == null && !_dissolved && exit >= 0.12) {
      _dissolved = true;
      physics.burst(markRect.center, 18, spread: 60, size: 24);
    }
    notifyListeners();
  }
}

/// Seluruh splash dalam satu lapisan: penutup, uap, logo, dan kata.
/// Tanpa blur, `saveLayer`, atau shader per frame.
class SplashPainter extends CustomPainter {
  SplashPainter(this.scene, {required this.onError}) : super(repaint: scene) {
    _atlas = VapourAtlas.build();
    _renderWord();
  }

  final SplashScene scene;
  final VoidCallback onError;

  static const word = 'Pod Tracker';
  static const _wordScale = 3.0;
  static const _cool = Color(0xFFB9CBDC);
  static const _fresh = Color(0xFFE4F6FA);
  static const _warm = Color(0xFFFFA726);
  static const _fringe = 22;
  static const _ringPuffs = 40;
  static const _max = SplashPhysics.count + SplashPhysics.maxRings * _ringPuffs * 3 ~/ 2 + _fringe * 4 + 24;

  late final ui.Image _atlas;
  late final ui.Image _word;
  Size _wordSize = Size.zero;
  final _letters = <Rect>[];

  final _transforms = Float32List(_max * 4);
  final _rects = Float32List(_max * 4);
  final _colors = Int32List(_max);
  int _sprites = 0;

  final _fill = Paint();
  final _atlasPaint = Paint()..filterQuality = FilterQuality.low;
  final _wordPaint = Paint()..filterQuality = FilterQuality.medium;
  final _cover = Path();
  final _liquid = Path();
  final _pop = List.filled(3, 0.0);

  // Tepi penutup: pita segitiga dari padat ke tembus pandang di bawah lengkung.
  static const _edgeSteps = 36;
  static const _fade = [(-2.0, 1.0), (24.0, 0.84), (52.0, 0.5), (80.0, 0.17), (108.0, 0.0)];
  final _edgeY = Float32List(_edgeSteps + 1);
  final _edgePoints = Float32List((_edgeSteps + 1) * _fade.length * 2);
  final _edgeColors = Int32List.fromList([
    for (var i = 0; i <= _edgeSteps; i++)
      for (final (_, alpha) in _fade) _argb(splashBackground, alpha),
  ]);
  final _edgeIndices = Uint16List.fromList([
    for (var i = 0; i < _edgeSteps; i++)
      for (var row = 0; row < _fade.length - 1; row++)
        for (final corner in [0, 1, _fade.length, 1, _fade.length + 1, _fade.length])
          i * _fade.length + row + corner,
  ]);

  void _renderWord() {
    final text = TextPainter(
      text: const TextSpan(
        text: word,
        style: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 30,
          fontWeight: FontWeight.w800,
          fontVariations: [FontVariation('wght', 800)],
          letterSpacing: -0.4,
          color: Color(0xFFF2F4F7),
          height: 1.3,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _wordSize = text.size;
    for (var i = 0; i < word.length; i++) {
      final box =
          text.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).first;
      _letters.add(Rect.fromLTRB(box.left, 0, box.right, _wordSize.height));
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_wordScale);
    text.paint(canvas, Offset.zero);
    final picture = recorder.endRecording();
    _word = picture.toImageSync(
        (_wordSize.width * _wordScale).ceil(), (_wordSize.height * _wordScale).ceil());
    picture.dispose();
    text.dispose();
  }

  void dispose() {
    _atlas.dispose();
    _word.dispose();
  }

  /// Tambah satu sprite uap: pusat, jari-jari, putaran, warna.
  void _sprite(int variant, double x, double y, double radius, double angle, int argb) {
    // Puff yang nyaris tak terlihat dilewati agar tidak menambah overdraw.
    if (_sprites >= _max || argb >>> 24 < 6) return;
    final source = VapourAtlas.rects[variant];
    final scale = radius * 2 / VapourAtlas.cell;
    final cos = math.cos(angle) * scale, sin = math.sin(angle) * scale;
    const half = VapourAtlas.cell / 2;
    final i = _sprites * 4;
    _transforms[i] = cos;
    _transforms[i + 1] = sin;
    _transforms[i + 2] = x - cos * half + sin * half;
    _transforms[i + 3] = y - sin * half - cos * half;
    _rects[i] = source.left;
    _rects[i + 1] = source.top;
    _rects[i + 2] = source.right;
    _rects[i + 3] = source.bottom;
    _colors[_sprites++] = argb;
  }

  static int _argb(Color color, double alpha) =>
      ((alpha.clamp(0.0, 1.0) * 255).round() << 24) | (color.toARGB32() & 0xFFFFFF);

  void _flush(Canvas canvas) {
    if (_sprites == 0) return;
    canvas.drawRawAtlas(
      _atlas,
      Float32List.sublistView(_transforms, 0, _sprites * 4),
      Float32List.sublistView(_rects, 0, _sprites * 4),
      Int32List.sublistView(_colors, 0, _sprites),
      BlendMode.modulate,
      null,
      _atlasPaint,
    );
    _sprites = 0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final saves = canvas.getSaveCount();
    try {
      _paint(canvas, size);
    } catch (_) {
      _sprites = 0;
      canvas.restoreToCount(saves);
      onError();
    }
  }

  void _paint(Canvas canvas, Size size) {
    final e = scene.exit;
    final thinning = 1 - _span(e, 0.05, 0.75);
    _paintCover(canvas, size, e);
    _addPuffs(0, SplashPhysics.ambient, _span(scene.clock, 0, 0.28) * thinning);
    _addHeat();
    _flush(canvas);
    _paintMark(canvas, e);
    _addPuffs(SplashPhysics.ambient, SplashPhysics.count, thinning);
    _addRings(thinning);
    _paintRibbon(canvas, thinning);
    _flush(canvas);
    _paintWord(canvas, size, e);
  }

  /// Penutup gelap; saat keluar tepi bawahnya naik seperti menguap.
  void _paintCover(Canvas canvas, Size size, double e) {
    _fill.color = splashBackground;
    if (e == 0) {
      canvas.drawRect(Offset.zero & size, _fill);
      return;
    }
    final rise = Curves.easeInOutSine.transform(_span(e, 0.06, 0.9));
    final base = size.height + 90 - (size.height + 200) * rise;
    double edge(double x) =>
        base +
        math.sin(math.pi * rise) *
            (26 * math.sin(x * 0.019 + scene.clock * 5) +
                15 * math.sin(x * 0.047 - scene.clock * 7) +
                // Tengah tertinggal sedikit di belakang logo yang terbang.
                30 * math.sin(math.pi * x / size.width));
    _cover
      ..reset()
      ..moveTo(0, -1)
      ..lineTo(size.width, -1);
    var point = 0;
    for (var i = 0; i <= _edgeSteps; i++) {
      final x = size.width * i / _edgeSteps;
      _edgeY[i] = edge(x);
      for (final (drop, _) in _fade) {
        _edgePoints[point++] = x;
        _edgePoints[point++] = _edgeY[i] + drop;
      }
    }
    for (var i = _edgeSteps; i >= 0; i--) {
      _cover.lineTo(size.width * i / _edgeSteps, math.max(-1, _edgeY[i]));
    }
    canvas.drawPath(_cover..close(), _fill);
    final strip = ui.Vertices.raw(VertexMode.triangles, _edgePoints,
        colors: _edgeColors, indices: _edgeIndices);
    canvas.drawVertices(strip, BlendMode.dst, _fill);
    strip.dispose();
    // Sobekan awan sewarna penutup di atas pudarnya.
    for (var row = 0; row < 2; row++) {
      for (var i = 0; i < _fringe; i++) {
        final x = size.width * (i + row * 0.5) / (_fringe - 1);
        final wobble = math.sin(i * 2.7 + row * 1.9 + scene.clock * 3);
        _sprite(
          (i + row * 2) % VapourAtlas.wisps,
          x,
          edge(x) + 14 + row * 30 + wobble * 18,
          44 + 14 * wobble,
          i * 1.3 + scene.clock * (i.isEven ? 1.4 : -1.1),
          _argb(splashBackground, row == 0 ? 0.9 : 0.6),
        );
      }
    }
    // Sedikit uap terang ikut naik di tepi, agar tepinya terbaca di atas tema gelap.
    for (var i = 0; i < 11; i++) {
      final x = size.width * (i + 0.4) / 11;
      _sprite(i % VapourAtlas.wisps, x, edge(x) + 12 * math.sin(i * 4.1),
          46 + 16 * math.sin(i * 1.7), i + scene.clock * 2,
          _argb(_cool, 0.16 * math.sin(math.pi * rise)));
    }
    _flush(canvas);
  }

  void _addPuffs(int from, int to, double global) {
    if (global <= 0) return;
    final p = scene.physics;
    final mouth = scene.mouth;
    for (var i = from; i < to; i++) {
      final fade = p.fade(i);
      if (fade <= 0) continue;
      final emitted = i >= SplashPhysics.ambient;
      final trail = i >= SplashPhysics.trailStart;
      final t = p.age[i] / p.life[i];
      // Puff pancar mengembang sambil menipis.
      final radius = p.radius[i] * (emitted ? 1 + (trail ? 1.3 : 2.6) * t : 1 + 0.25 * t);
      var color = emitted ? Color.lerp(_fresh, _cool, t)! : _cool;
      var alpha = p.strength[i] * fade * global;
      // Kepulan paling terang di dekat mulut pod.
      if (emitted && !trail) alpha *= 1 + 0.6 * (1 - t) * (1 - t);
      // Tepat di bawah jari yang menyapu, uap tersibak.
      for (final f in p.fingers.values) {
        if (f.travelled < 18 || f.warmth >= 1) continue;
        final dx = p.x[i] - f.position.dx, dy = p.y[i] - f.position.dy;
        final reach = 34 + radius * 0.6;
        final d2 = dx * dx + dy * dy;
        if (d2 >= reach * reach) continue;
        alpha *= 1 - (1 - f.warmth) * (1 - d2 / (reach * reach));
      }
      // Uap sekitar pod sedikit mengambil warna cairannya.
      final near = 1 - ((Offset(p.x[i], p.y[i]) - mouth).distance / 210).clamp(0.0, 1.0);
      color = Color.lerp(color, VapeMark.body, near * 0.22)!;
      final hot = p.heat[i];
      if (hot > 0.02) {
        color = Color.lerp(color, _warm, math.min(1.0, hot))!;
        alpha *= 1 + hot * 1.1;
      }
      _sprite(p.variant[i], p.x[i], p.y[i], radius, p.angle[i], _argb(color, alpha));
    }
  }

  // Pita uap di belakang jari: dua untai yang menggulung menjauh, tiap ruas
  // berupa tiga titik melintang (tembus, pekat, tembus).
  static const _ribbonMax = SplashPhysics.trailPoints * 2 * 3;
  final _ribbonPoints = Float32List(_ribbonMax * 2);
  final _ribbonColors = Int32List(_ribbonMax);
  final _ribbonIndices = Uint16List(SplashPhysics.trailPoints * 2 * 12);
  final _ribbonPaint = Paint();

  // Kerja sementara: nomor titik satu sapuan (urut waktu) dan jarak tempuhnya.
  final _run = Int32List(SplashPhysics.trailPoints);
  final _runAt = Float32List(SplashPhysics.trailPoints);
  final _taken = Uint8List(SplashPhysics.trailPoints);
  static const _taper = 65.0;
  int _ribbonVertices = 0, _ribbonCorners = 0;

  /// Warna titik pita terakhir yang disusun: per untai, per sapuan, 3 per titik.
  @visibleForTesting
  Int32List get ribbonColors => Int32List.sublistView(_ribbonColors, 0, _ribbonVertices);

  void _paintRibbon(Canvas canvas, double global) {
    buildRibbon(global);
    if (_ribbonCorners == 0) return;
    final ribbon = ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_ribbonPoints, 0, _ribbonVertices * 2),
      colors: ribbonColors,
      indices: Uint16List.sublistView(_ribbonIndices, 0, _ribbonCorners),
    );
    canvas.drawVertices(ribbon, BlendMode.dst, _ribbonPaint);
    ribbon.dispose();
  }

  /// Menyusun segitiga pita; sapuan dua jari yang berselang-seling tetap utuh.
  @visibleForTesting
  void buildRibbon(double global) {
    final p = scene.physics;
    const slots = SplashPhysics.trailPoints;
    _ribbonVertices = _ribbonCorners = 0;
    if (global <= 0) return;
    final first = math.max(0, p.trailHead - slots);
    bool alive(int i) => p.time - p.trailBorn[i] < SplashPhysics.trailLife;
    for (final side in const [1.0, -1.0]) {
      _taken.fillRange(0, slots, 0);
      for (var n = first; n < p.trailHead; n++) {
        final start = n % slots;
        if (_taken[start] == 1 || !alive(start)) continue;
        var length = 0;
        var total = 0.0;
        for (var m = n; m < p.trailHead; m++) {
          final i = m % slots;
          if (p.trailFinger[i] != p.trailFinger[start] || !alive(i)) continue;
          _taken[i] = 1;
          if (length > 0) {
            final last = _run[length - 1] % slots;
            final dx = p.trailX[i] - p.trailX[last], dy = p.trailY[i] - p.trailY[last];
            total += math.sqrt(dx * dx + dy * dy);
          }
          _run[length] = m;
          _runAt[length++] = total;
        }
        // Belokan tajam (bolak-balik) memutus pita: tiap arah punya ujung lembut
        // sendiri, tanpa segitiga terlipat.
        var from = 0;
        for (var k = 2; k < length - 2; k++) {
          if (k - from < 2 || !_turnsBack(k)) continue;
          _strand(side, from, k, global);
          from = k + 1;
        }
        _strand(side, from, length - 1, global);
      }
    }
  }

  bool _turnsBack(int k) {
    final p = scene.physics;
    const slots = SplashPhysics.trailPoints;
    final a = _run[k - 2] % slots, b = _run[k] % slots, c = _run[k + 2] % slots;
    final ux = p.trailX[b] - p.trailX[a], uy = p.trailY[b] - p.trailY[a];
    final vx = p.trailX[c] - p.trailX[b], vy = p.trailY[c] - p.trailY[b];
    final dot = ux * vx + uy * vy;
    // Sudut belok di atas sekitar 75 derajat.
    return dot <= 0 || dot * dot < 0.07 * (ux * ux + uy * uy) * (vx * vx + vy * vy);
  }

  /// Satu untai dari titik [from]..[to] di [_run]; meruncing ke kedua ujungnya.
  void _strand(double side, int from, int to, double global) {
    final p = scene.physics;
    final begin = _runAt[from], total = _runAt[to] - begin;
    if (to <= from || total <= 0) return;
    final taper = math.min(_taper, total / 2);
    // Sapuan pendek: pitanya nyaris tak terlihat (puff yang bicara), bukan bentuk geometris.
    final long = math.min(1.0, total / 130);
    final width = 0.85 + 0.15 * long, body = long * long;
    var lastX = 0.0, lastY = 0.0;
    for (var k = from; k <= to; k++) {
      final n = _run[k], i = n % SplashPhysics.trailPoints;
      // Arah dirata-rata beberapa titik agar sisi pita berbelok halus.
      final a = _run[math.max(from, k - 3)] % SplashPhysics.trailPoints;
      final b = _run[math.min(to, k + 3)] % SplashPhysics.trailPoints;
      var nx = p.trailY[a] - p.trailY[b], ny = p.trailX[b] - p.trailX[a];
      final norm = math.sqrt(nx * nx + ny * ny);
      if (norm > 0.5) {
        nx /= norm;
        ny /= norm;
        // Saat jari berbalik arah, sisi pita jangan ikut terpelintir.
        if (nx * lastX + ny * lastY < 0) {
          nx = -nx;
          ny = -ny;
        }
      } else {
        nx = lastX;
        ny = lastY;
      }
      lastX = nx;
      lastY = ny;
      final near = (math.min(_runAt[k] - begin, _runAt[to] - _runAt[k]) / taper).clamp(0.0, 1.0);
      final soft = near * near * (3 - 2 * near);
      final age = p.time - p.trailBorn[i];
      final t = age / SplashPhysics.trailLife;
      // Nomor titik, bukan slot: kelokan tidak melompat saat pool berputar.
      final phase = n.toDouble();
      // Makin tua makin jauh dari lintasan, berkelok, dan melebar.
      final curl = width *
          (side * (4 + 30 * age) +
              (5 + 18 * age) * math.sin(phase * 0.55 + side * 2 + age * 7));
      final cx = p.trailX[i] + nx * curl, cy = p.trailY[i] + ny * curl - 26 * age * age;
      final half = (17 + 24 * age + 6 * math.sin(phase * 0.9 + side * 3 + age * 5)) *
          width *
          (0.2 + 0.8 * soft);
      // Nol tepat di bawah jari dan di kedua ujung.
      final alpha = global * 0.3 * body * soft * math.min(1.0, age / 0.09) * (1 - t);
      final vertex = _ribbonVertices;
      for (var row = -1; row <= 1; row++) {
        final v = vertex + row + 1;
        _ribbonPoints[v * 2] = cx + nx * half * row;
        _ribbonPoints[v * 2 + 1] = cy + ny * half * row;
        _ribbonColors[v] = _argb(_fresh, row == 0 ? alpha : 0);
      }
      if (k > from) {
        for (final corner in const [0, 1, 3, 1, 4, 3, 1, 2, 4, 2, 5, 4]) {
          _ribbonIndices[_ribbonCorners++] = vertex - 3 + corner;
        }
      }
      _ribbonVertices += 3;
    }
  }

  /// Cahaya amber di bawah jari yang menahan.
  void _addHeat() {
    for (final f in scene.physics.fingers.values) {
      if (f.warmth <= 0) continue;
      final breathe = 1 + 0.07 * math.sin(scene.physics.time * 7);
      _sprite(VapourAtlas.glow, f.position.dx, f.position.dy, 115 * breathe, 0,
          _argb(_warm, 0.3 * f.warmth));
      _sprite(VapourAtlas.glow, f.position.dx, f.position.dy, 52 * breathe, 0,
          _argb(VapeMark.cap, 0.42 * f.warmth));
    }
  }

  /// Cincin asap: deretan puff pada lingkaran yang melebar.
  void _addRings(double global) {
    final p = scene.physics;
    for (final r in p.rings) {
      final age = p.time - r.born;
      final t = age / SplashPhysics.ringLife;
      final radius = SplashPhysics.ringRadius(age);
      final alpha = 0.55 * math.min(1.0, age / 0.05) * (1 - t) * global;
      if (alpha <= 0.01) continue;
      for (var i = 0; i < _ringPuffs; i++) {
        final a = 2 * math.pi * i / _ringPuffs;
        final wobble = 1 + 0.06 * math.sin(i * 3.1 + age * 9) + 0.04 * math.sin(i * 1.3);
        final x = r.center.dx + math.cos(a) * radius * wobble;
        final y = r.center.dy + math.sin(a) * radius * wobble * 0.92;
        final thick = 11 + 20 * t + radius * 0.07 + 4 * math.sin(i * 2.3);
        // Selang-seling: kabut bulat menyambung cincin, serabut memberi tekstur.
        if (i.isEven) {
          _sprite(VapourAtlas.glow, x, y, thick * 1.1, 0, _argb(_cool, alpha * 0.34));
        }
        _sprite(i % VapourAtlas.wisps, x, y, thick * 1.35, i * 2.4 + age * (i.isEven ? 5 : -3),
            _argb(_fresh, alpha * 0.62));
      }
    }
  }

  /// Kotak tempat logo digambar saat ini.
  Rect _markAt(double e) {
    final from = scene.markRect;
    final to = scene.target;
    if (to == null) {
      final drift = Curves.easeIn.transform(_span(e, 0.05, 0.7));
      return from.shift(Offset(0, -54 * drift));
    }
    final fly = Curves.easeInOutCubic.transform(_span(e, 0.08, 0.82));
    final side = to.shortestSide;
    if (fly >= 1) return Rect.fromCenter(center: to.center, width: side, height: side);
    // Lintasan melengkung: mendatar dulu, lalu naik.
    final a = from.center, b = to.center;
    final control = Offset(ui.lerpDouble(a.dx, b.dx, 0.9)!, ui.lerpDouble(a.dy, b.dy, 0.12)!);
    final u = 1 - fly;
    final c = a * (u * u) + control * (2 * u * fly) + b * (fly * fly);
    final s = ui.lerpDouble(from.width, side, fly)!;
    return Rect.fromCenter(center: c, width: s, height: s);
  }

  void _paintMark(Canvas canvas, double e) {
    final rect = _markAt(e);
    scene.mark = rect;
    final alpha = scene.target == null ? 1 - _span(e, 0.08, 0.45) : 1.0;
    if (alpha <= 0) return;
    final clock = scene.clock;
    final scale = rect.width / VapeMark.canvas;
    canvas.save();
    canvas.translate(rect.left, rect.top);
    canvas.scale(scale);

    final heat = Curves.easeInOut.transform(_span(clock, 0.04, 0.4));
    final level = Curves.easeInOutSine.transform(_span(clock, 0.30, 0.60));
    final lit = _span(clock, 0.40, 0.28);
    // Sentuhan sebelum keluar boleh menyala lagi.
    final flare = (1 - _span(clock - scene.flaredAt, 0, 0.45)) * (1 - _span(e, 0, 0.2));

    if (level >= 1) {
      VapeMark.paintShape(canvas, VapeMark.bodyPath, VapeMark.body.withValues(alpha: alpha));
    } else {
      VapeMark.paintShape(canvas, VapeMark.bodyPath, VapeMark.dimBody.withValues(alpha: alpha));
    }
    VapeMark.paintShape(canvas, VapeMark.capPath,
        Color.lerp(VapeMark.dimCap, VapeMark.cap, lit)!.withValues(alpha: alpha));

    // Kumparan: redup, lalu jalur panas yang merambat dari simpul ke simpul.
    for (var i = 0; i < 3; i++) {
      final reached = 0.04 + 0.4 * _easeInverse(VapeMark.nodeAt(i));
      final t = _span(clock, reached, 0.2);
      _pop[i] = t == 0 ? 0 : 1 + 0.45 * math.sin(math.pi * t) * (1 - t * 0.5);
    }
    if (level >= 1) {
      VapeMark.paintCoil(canvas, VapeMark.ink.withValues(alpha: alpha));
    } else {
      VapeMark.paintCoil(canvas, VapeMark.dimCoil);
      if (clock > 0.04) _paintHot(canvas, heat);
      if (level > 0) _paintLiquid(canvas, level, clock);
    }
    if (flare > 0) {
      VapeMark.paintCoil(canvas, Color.lerp(VapeMark.cap, Colors.white, flare * 0.3)!
          .withValues(alpha: flare * alpha));
      for (var i = 0; i < 3; i++) {
        _paintGlow(canvas, VapeMark.nodes[i], 130, 0.6 * flare);
      }
    }
    canvas.restore();
  }

  /// Kebalikan kurva easeInOut (kira-kira) agar simpul meletup saat dilewati.
  static double _easeInverse(double value) {
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 12; i++) {
      final mid = (low + high) / 2;
      Curves.easeInOut.transform(mid) < value ? low = mid : high = mid;
    }
    return high;
  }

  void _paintGlow(Canvas canvas, Offset at, double radius, double alpha) {
    _atlasPaint.colorFilter = const ColorFilter.mode(VapeMark.cap, BlendMode.srcIn);
    _atlasPaint.color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0));
    canvas.drawImageRect(_atlas, VapourAtlas.rects[VapourAtlas.glow],
        Rect.fromCircle(center: at, radius: radius), _atlasPaint);
    _atlasPaint
      ..colorFilter = null
      ..color = const Color(0xFF000000);
  }

  void _paintHot(Canvas canvas, double heat) {
    VapeMark.paintCoil(canvas, VapeMark.cap, progress: heat, pop: _pop);
    if (heat >= 1) return;
    final tip = VapeMark.along(heat);
    _paintGlow(canvas, tip, 120, 0.8);
    canvas.drawCircle(tip, 20, _fill..color = const Color(0xFFFFE7B0));
  }

  /// Cairan cyan naik dari dasar; kumparan yang terendam menjadi gelap.
  void _paintLiquid(Canvas canvas, double level, double clock) {
    const r = VapeMark.bodyRect;
    final wave = 22 * math.sin(math.pi * level);
    final top = r.bottom - (r.height + 30) * level;
    _liquid
      ..reset()
      ..moveTo(r.left, r.bottom);
    for (var i = 0; i <= 24; i++) {
      final x = r.left + r.width * i / 24;
      _liquid.lineTo(x, top + wave * math.sin(x * 0.017 + clock * 11));
    }
    _liquid
      ..lineTo(r.right, r.bottom)
      ..close();
    canvas
      ..save()
      ..clipPath(VapeMark.bodyPath)
      ..drawPath(_liquid, _fill..color = VapeMark.body)
      ..clipPath(_liquid);
    VapeMark.paintCoil(canvas, VapeMark.ink, pop: _pop);
    canvas.restore();
  }

  /// Kata mengembun dari uap, huruf demi huruf.
  void _paintWord(Canvas canvas, Size size, double e) {
    final leaving = _span(e, 0, 0.22);
    if (scene.clock < 0.8 || leaving >= 1) return;
    final center = size.center(Offset.zero);
    final left = center.dx - _wordSize.width / 2;
    final top = center.dy + splashMarkSide * (VapeMark.bodyRect.bottom / VapeMark.canvas - 0.5) + 22;
    for (var i = 0; i < _letters.length; i++) {
      final t = Curves.easeOut.transform(_span(scene.clock, 0.78 + i * 0.02, 0.22));
      if (t <= 0) continue;
      final box = _letters[i];
      final source = Rect.fromLTRB(box.left * _wordScale, 0, box.right * _wordScale,
          _wordSize.height * _wordScale);
      // Pudar masuk sambil naik sedikit; keluar naik lebih jauh.
      final rise = 6 * (1 - t) - 24 * leaving * (1 + i % 3 * 0.3);
      _wordPaint.color = Color.fromRGBO(0, 0, 0, t * (1 - leaving));
      canvas.drawImageRect(_word, source, box.shift(Offset(left, top + rise)), _wordPaint);
    }
  }

  @override
  bool shouldRepaint(SplashPainter old) => old.scene != scene;
}
