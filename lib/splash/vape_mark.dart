import 'dart:ui';

/// Logo pod sebagai vektor, di kanvas 1024 x 1024 milik `assets/logo_foreground.png`.
/// Angkanya diukur dari PNG; `splash_dim.xml` (native) memakai geometri yang sama.
class VapeMark {
  VapeMark._();

  static const canvas = 1024.0;
  static const capRect = Rect.fromLTRB(328, 123, 696, 276);
  static const bodyRect = Rect.fromLTRB(205, 307, 819, 870);
  static const capRadius = Size(82, 76.5);
  static const bodyRadius = Size(164, 164);
  static const nodes = [Offset(338.5, 666), Offset(512.5, 492), Offset(686.5, 737)];
  static const nodeRadius = 36.3;
  static const lineWidth = 26.0;

  static const cap = Color(0xFFFFAB00);
  static const body = Color(0xFF00E5FF);
  static const ink = Color(0xFF1E1E1E);

  /// Keadaan redup: sama dengan splash native.
  static const dimCap = Color(0xFF211D17);
  static const dimBody = Color(0xFF151C22);
  static const dimCoil = Color(0xFF29313A);

  /// Sudut berupa kurva kuadrat, seperti di PNG.
  static Path _rounded(Rect r, Size c) => Path()
    ..moveTo(r.left + c.width, r.top)
    ..lineTo(r.right - c.width, r.top)
    ..quadraticBezierTo(r.right, r.top, r.right, r.top + c.height)
    ..lineTo(r.right, r.bottom - c.height)
    ..quadraticBezierTo(r.right, r.bottom, r.right - c.width, r.bottom)
    ..lineTo(r.left + c.width, r.bottom)
    ..quadraticBezierTo(r.left, r.bottom, r.left, r.bottom - c.height)
    ..lineTo(r.left, r.top + c.height)
    ..quadraticBezierTo(r.left, r.top, r.left + c.width, r.top)
    ..close();

  static final capPath = _rounded(capRect, capRadius);
  static final bodyPath = _rounded(bodyRect, bodyRadius);

  static final _fill = Paint();
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = lineWidth;

  static void paintShape(Canvas c, Path path, Color color) => c.drawPath(path, _fill..color = color);

  /// Titik pada kumparan, [t] 0..1 menurut panjang.
  static Offset along(double t) {
    final first = (nodes[1] - nodes[0]).distance;
    final total = first + (nodes[2] - nodes[1]).distance;
    final d = t.clamp(0.0, 1.0) * total;
    return d <= first
        ? Offset.lerp(nodes[0], nodes[1], d / first)!
        : Offset.lerp(nodes[1], nodes[2], (d - first) / (total - first))!;
  }

  /// Bagian panjang tempat simpul [i] berada.
  static double nodeAt(int i) {
    if (i == 0) return 0;
    if (i == 2) return 1;
    final first = (nodes[1] - nodes[0]).distance;
    return first / (first + (nodes[2] - nodes[1]).distance);
  }

  static final _trace = Path();

  /// Garis sampai [progress], lalu simpul dengan skala [pop] masing-masing.
  static void paintCoil(Canvas c, Color color, {double progress = 1, List<double>? pop}) {
    if (progress > 0) {
      final end = along(progress);
      _trace
        ..reset()
        ..moveTo(nodes[0].dx, nodes[0].dy);
      if (progress > nodeAt(1)) _trace.lineTo(nodes[1].dx, nodes[1].dy);
      _trace.lineTo(end.dx, end.dy);
      c.drawPath(_trace, _line..color = color);
    }
    for (var i = 0; i < nodes.length; i++) {
      final scale = pop == null ? 1.0 : pop[i];
      if (scale > 0) c.drawCircle(nodes[i], nodeRadius * scale, _fill..color = color);
    }
  }

  /// Logo utuh berwarna di kanvas 1024.
  static void paintFull(Canvas c, {double alpha = 1}) {
    paintShape(c, capPath, cap.withValues(alpha: alpha));
    paintShape(c, bodyPath, body.withValues(alpha: alpha));
    paintCoil(c, ink.withValues(alpha: alpha));
  }
}
