import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

/// Uap splash tanpa widget: puff, jari, pusaran, dan cincin asap. Semua pool
/// berukuran tetap; satuan dp dan detik.
class SplashPhysics {
  SplashPhysics({int seed = 7}) : _random = math.Random(seed);

  /// Puff 0..[ambient]-1 memenuhi layar, lalu kepulan dari mulut pod, lalu mulai
  /// [trailStart] uap dari jari (agar sapuan tidak menghabiskan kepulan).
  static const ambient = 26, trailStart = 102, count = 138;
  static const _trailGap = 18.0, _trailBurst = 18;

  /// Titik lintasan jari untuk pita uap; yang tertua tertimpa.
  static const trailPoints = 96, trailLife = 1.0, _pointGap = 10.0;
  static const maxEddies = 24, maxRings = 6;
  static const variants = 4;
  static const maxDt = 0.05;
  static const eddyLife = 1.1, ringLife = 0.95;
  static const _eddyRadius = 46.0, _reach = 96.0, _heatReach = 130.0;

  final math.Random _random;

  final x = Float32List(count), y = Float32List(count);
  final vx = Float32List(count), vy = Float32List(count);
  final age = Float32List(count), life = Float32List(count);
  final radius = Float32List(count), angle = Float32List(count), spin = Float32List(count);
  final strength = Float32List(count), heat = Float32List(count);
  final variant = Uint8List(count);

  final trailX = Float32List(trailPoints), trailY = Float32List(trailPoints);
  final trailBorn = Float32List(trailPoints);
  final trailFinger = Int32List(trailPoints);

  /// Jumlah titik yang pernah dicatat; slotnya `nomor % trailPoints`.
  int trailHead = 0;

  final fingers = <int, SplashFinger>{};
  final eddies = <SplashEddy>[];
  final rings = <SplashRing>[];

  double time = 0;
  Size size = Size.zero;
  int _next = ambient, _nextTrail = trailStart;
  double _emitDebt = 0;
  int _strokes = 0;

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  void resize(Size value) {
    if (value == size || value.isEmpty) return;
    size = value;
    for (var i = 0; i < ambient; i++) {
      _spawnAmbient(i);
      age[i] = _between(0.6, life[i] * 0.6);
    }
  }

  void _spawnAmbient(int i) {
    // Kisi acak: tidak ada sudut layar yang kosong.
    const columns = 6;
    final rows = (ambient / columns).ceil();
    x[i] = (i % columns + _between(0, 1)) * size.width / columns;
    y[i] = (i ~/ columns + _between(0, 1)) * size.height / rows;
    vx[i] = 0;
    vy[i] = 0;
    age[i] = 0;
    life[i] = _between(3.5, 6.5);
    radius[i] = _between(50, 88);
    angle[i] = _between(0, 2 * math.pi);
    spin[i] = _between(-0.25, 0.25);
    strength[i] = _between(0.2, 0.35);
    heat[i] = 0;
    variant[i] = i % variants;
  }

  /// Puff baru; yang tertua di pool-nya tertimpa.
  void emit(Offset at, Offset velocity,
      {double size = 17,
      double strength = 0.36,
      double life = 1.9,
      double heat = 0,
      bool trail = false}) {
    final int i;
    if (trail) {
      i = _nextTrail;
      _nextTrail = i + 1 == count ? trailStart : i + 1;
    } else {
      i = _next;
      _next = i + 1 == trailStart ? ambient : i + 1;
    }
    x[i] = at.dx;
    y[i] = at.dy;
    vx[i] = velocity.dx;
    vy[i] = velocity.dy;
    age[i] = 0;
    this.life[i] = life * _between(0.8, 1.2);
    radius[i] = size * _between(0.8, 1.25);
    angle[i] = _between(0, 2 * math.pi);
    spin[i] = _between(-1.1, 1.1);
    this.strength[i] = strength;
    this.heat[i] = heat;
    variant[i] = _random.nextInt(variants);
  }

  /// Aliran dari mulut pod, [rate] puff per detik.
  void pour(Offset mouth, double rate, double dt, {double spread = 20}) {
    _emitDebt += rate * dt;
    while (_emitDebt >= 1) {
      _emitDebt -= 1;
      emit(
        mouth + Offset(_between(-spread, spread), _between(-5, 3)),
        Offset(_between(-110, 130), _between(-330, -110)),
        size: 25,
        strength: 0.34,
      );
    }
  }

  /// Semburan sekaligus di sekitar [at].
  void burst(Offset at, int amount, {double spread = 30, double size = 18}) {
    for (var i = 0; i < amount; i++) {
      final a = _between(math.pi * 1.1, math.pi * 1.9);
      emit(
        at + Offset(_between(-spread, spread), _between(-spread, spread) * 0.4),
        Offset(math.cos(a), math.sin(a)) * _between(50, 150),
        size: size,
        strength: 0.5,
        life: 1.1,
      );
    }
  }

  void ring(Offset center) {
    if (rings.length == maxRings) rings.removeAt(0);
    rings.add(SplashRing(center, time));
  }

  /// Jari-jari cincin pada umur [a].
  static double ringRadius(double a) => 14 + 150 * (1 - math.exp(-a * 3.2));

  void down(int id, Offset position) {
    fingers[id] = SplashFinger(position, time, ++_strokes);
    _point(position, _strokes);
  }

  void _point(Offset at, int stroke) {
    final i = trailHead++ % trailPoints;
    trailX[i] = at.dx;
    trailY[i] = at.dy;
    trailBorn[i] = time;
    trailFinger[i] = stroke;
  }

  void move(int id, Offset position) {
    final f = fingers[id];
    if (f == null) return;
    final delta = position - f.position;
    final distance = delta.distance;
    if (distance == 0) return;
    final gap = math.max(time - f.movedAt, 1 / 60);
    f
      ..velocity = delta / gap
      ..movedAt = time
      ..position = position
      ..travelled += distance;
    // Seretan langsung: uap di dekat jari ikut terbawa dan menyingkir.
    for (var i = 0; i < count; i++) {
      final dx = x[i] - position.dx, dy = y[i] - position.dy;
      final d2 = dx * dx + dy * dy;
      if (d2 >= _reach * _reach) continue;
      final d = math.sqrt(d2);
      final k = 1 - d / _reach;
      final push = d > 0 ? math.min(distance, 40) * k * 0.6 / d : 0.0;
      x[i] += delta.dx * k * 0.55 + dx * push;
      y[i] += delta.dy * k * 0.55 + dy * push;
      vx[i] += delta.dx * k * 2.2;
      vy[i] += delta.dy * k * 2.2;
    }
    // Pita uap: puff tiap [_trailGap] dp sepanjang lintasan (bukan per kejadian),
    // bergantian ke kiri dan kanan agar tergulung keluar; di bawah jari tetap lapang.
    final along = delta / distance;
    final normal = Offset(-along.dy, along.dx);
    f.sincePoint += distance;
    if (f.sincePoint >= _pointGap) {
      final steps = math.min(f.sincePoint ~/ _pointGap, 24);
      for (var k = 1; k <= steps; k++) {
        _point(position - delta * (1 - k / steps), f.stroke);
      }
      f.sincePoint = 0;
    }
    f.sincePuff += distance;
    final due = f.sincePuff ~/ _trailGap;
    if (due > 0) {
      f.sincePuff %= _trailGap;
      final puffs = math.min(due, _trailBurst);
      for (var k = 0; k < puffs; k++) {
        final side = (f.side = -f.side);
        final back = f.sincePuff + (distance - f.sincePuff) * k / puffs;
        emit(
          position - along * math.min(back, distance) + normal * (side * _between(8, 14)),
          normal * (side * _between(20, 50)) + along * _between(10, 50),
          size: 19,
          strength: 0.55,
          life: 0.95,
          trail: true,
        );
      }
    }
    // Jejak: sepasang pusaran yang berputar berlawanan.
    f.sinceEddy += distance;
    if (f.sinceEddy < 30) return;
    f.sinceEddy = 0;
    final power = math.min(90 + f.velocity.distance * 0.16, 230.0);
    for (final side in const [1.0, -1.0]) {
      if (eddies.length == maxEddies) eddies.removeAt(0);
      eddies.add(SplashEddy(position + normal * (30 * side), time, -power * side));
    }
  }

  /// true bila jari ini hanya mengetuk.
  bool up(int id) {
    final f = fingers.remove(id);
    return f != null && f.travelled < 18 && time - f.since < 0.35;
  }

  void step(double dt) {
    dt = dt.clamp(0.0, maxDt);
    time += dt;
    for (final f in fingers.values) {
      if (time - f.movedAt > 0.08) f.velocity = Offset.zero;
      // Diam cukup lama: titik panas.
      final still = time - f.movedAt > 0.2 && time - f.since > 0.25;
      f.warmth = (f.warmth + (still ? dt * 2.4 : -dt * 3)).clamp(0.0, 1.0);
      if (!still) continue;
      f.debt += dt * 14;
      while (f.debt >= 1) {
        f.debt -= 1;
        emit(
          f.position + Offset(_between(-16, 16), _between(-26, 2)),
          Offset(_between(-22, 22), _between(-95, -40)),
          size: 16,
          strength: 0.3,
          heat: 1,
          trail: true,
        );
      }
    }
    eddies.removeWhere((e) => time - e.born > eddyLife);
    rings.removeWhere((r) => time - r.born > ringLife);
    if (size.isEmpty) return;

    final relax = math.min(1.0, dt * 2.4), slow = math.min(1.0, dt * 1.1);
    final cool = math.exp(-dt * 1.6);
    for (var i = 0; i < count; i++) {
      if (life[i] == 0) continue;
      age[i] += dt;
      if (age[i] >= life[i]) {
        if (i < ambient) {
          _spawnAmbient(i);
        } else {
          life[i] = 0;
          continue;
        }
      }
      var px = x[i] + 0.0, py = y[i] + 0.0;
      // Aliran mirip curl dari beberapa sinus, ditambah gaya apung.
      final far = i < ambient, trail = i >= trailStart;
      // Puff pancar berkelok lebih lebar saat naik.
      final flowX = (far ? 16 : 34) * math.sin(py * 0.021 + time * 2.1 + (far ? i * 0.7 : 0)) +
          10 * math.sin((px + py) * 0.013 - time * 0.9 + i);
      // Kepulan naik cepat sambil hanyut ke samping; pita jari nyaris diam.
      final flowY = 11 * math.cos(px * 0.019 - time * 1.1 + i) -
          (far ? 9 : trail ? 16 : 82);
      final wind = far || trail ? 0.0 : 26.0;
      vx[i] += (flowX + wind - vx[i]) * (far ? relax : slow);
      vy[i] += (flowY - vy[i]) * (far ? relax : slow);
      var ax = vx[i] + 0.0, ay = vy[i] + 0.0;
      for (final e in eddies) {
        final dx = px - e.center.dx, dy = py - e.center.dy;
        final d2 = (dx * dx + dy * dy) / (_eddyRadius * _eddyRadius);
        if (d2 > 6) continue;
        final k = e.power * math.exp(1 - d2) * (1 - (time - e.born) / eddyLife) / _eddyRadius;
        ax += -dy * k;
        ay += dx * k;
      }
      for (final f in fingers.values) {
        final dx = px - f.position.dx, dy = py - f.position.dy;
        final d2 = dx * dx + dy * dy;
        if (d2 < _heatReach * _heatReach) {
          final near = 1 - math.sqrt(d2) / _heatReach;
          heat[i] = math.max(heat[i], f.warmth * math.min(1.0, near * 1.8));
        }
        if (d2 >= _reach * _reach || d2 == 0) continue;
        final d = math.sqrt(d2);
        final k = (1 - d / _reach) * (1 - f.warmth * 0.85) / d;
        ax += dx * k * 190;
        ay += dy * k * 190;
      }
      for (final r in rings) {
        final a = time - r.born;
        final dx = px - r.center.dx, dy = py - r.center.dy;
        final d = math.sqrt(dx * dx + dy * dy);
        final off = (d - ringRadius(a)).abs();
        if (off > 38 || d == 0) continue;
        final k = 330 * (1 - off / 38) * (1 - a / ringLife) / d;
        ax += dx * k;
        ay += dy * k;
      }
      px += ax * dt;
      py += ay * dt;
      x[i] = px;
      y[i] = py;
      angle[i] += spin[i] * dt;
      heat[i] *= cool;
    }
  }

  /// Umur puff sebagai kepekatan 0..1: cepat muncul, pelan menipis.
  double fade(int i) {
    if (life[i] == 0) return 0;
    final t = age[i] / life[i];
    final rise = math.min(1.0, age[i] / (i < ambient ? 0.6 : 0.16));
    return rise * (1 - t * t);
  }
}

class SplashFinger {
  SplashFinger(this.position, this.since, this.stroke) : movedAt = since;

  /// Nomor sapuan; memisahkan pita antar sentuhan.
  final int stroke;
  Offset position;
  Offset velocity = Offset.zero;
  final double since;
  double movedAt;
  double travelled = 0, sinceEddy = 0, sincePuff = 0, sincePoint = 0, warmth = 0, debt = 0;
  double side = 1;
}

class SplashEddy {
  const SplashEddy(this.center, this.born, this.power);
  final Offset center;
  final double born, power;
}

class SplashRing {
  const SplashRing(this.center, this.born);
  final Offset center;
  final double born;
}
