import 'dart:math' as math;
import 'dart:ui';

/// Satu gambar kecil berisi beberapa bentuk uap, dibuat sekali saat splash mulai.
/// Sel terakhir adalah cahaya bulat lembut.
class VapourAtlas {
  VapourAtlas._();

  static const cell = 128.0;
  static const wisps = 4;
  static const glow = wisps;

  static final rects = [
    for (var i = 0; i <= wisps; i++) Rect.fromLTWH(i * cell, 0, cell, cell),
  ];

  static Image build() {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint();
    void blob(Offset at, double r, double alpha) {
      paint.shader = Gradient.radial(
        at,
        r,
        [
          Color.fromRGBO(255, 255, 255, alpha),
          Color.fromRGBO(255, 255, 255, alpha * 0.45),
          const Color(0x00FFFFFF),
        ],
        const [0, 0.55, 1],
      );
      canvas.drawCircle(at, r, paint);
    }

    for (var v = 0; v < wisps; v++) {
      final random = math.Random(31 + v * 17);
      double between(double a, double b) => a + (b - a) * random.nextDouble();
      final center = Offset(v * cell + cell / 2, cell / 2);
      // Badan awan: gumpalan tidak rata, agak memanjang ke satu arah.
      final lean = between(0, math.pi);
      for (var k = 0; k < 34; k++) {
        final along = between(-30, 30), across = between(-16, 16);
        blob(
          center +
              Offset(math.cos(lean) * along - math.sin(lean) * across,
                  math.sin(lean) * along + math.cos(lean) * across),
          between(10, 27),
          between(0.05, 0.12),
        );
      }
      // Serabut: deretan titik kecil yang melengkung dari tempat berbeda.
      for (var s = 0; s < 4; s++) {
        var at = center + Offset(between(-30, 30), between(-26, 26));
        var heading = between(0, 2 * math.pi);
        final turn = between(0.03, 0.11) * (s.isEven ? 1 : -1);
        final thick = between(8, 13);
        for (var k = 0; k <= 20; k++) {
          final t = k / 20;
          final r = 3 + thick * math.sin(math.pi * t);
          final from = at - center;
          final limit = 62 - r;
          if (from.distance > limit) at = center + from / from.distance * limit;
          blob(at, r, 0.058 * math.sin(math.pi * (0.06 + 0.88 * t)));
          heading += turn * (0.4 + t * 1.4);
          at += Offset(math.cos(heading), math.sin(heading)) * 3;
        }
      }
    }
    blob(const Offset(glow * cell + cell / 2, cell / 2), cell / 2, 0.85);

    final picture = recorder.endRecording();
    final image = picture.toImageSync((cell * (wisps + 1)).toInt(), cell.toInt());
    picture.dispose();
    return image;
  }
}
