import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../splash/vape_mark.dart';
import '../theme/app_tokens.dart';

/// Logo pod yang terisi cairan sampai [level] (0..1). [wave] menggerakkan
/// permukaannya, [vapour] (0..1, atau null) menaikkan uap dari tutupnya.
class PodMark extends StatelessWidget {
  const PodMark({
    super.key,
    required this.level,
    this.wave = 0,
    this.vapour,
    this.height = 64,
  });

  final double level;
  final double wave;
  final double? vapour;
  final double height;

  /// Bagian kanvas 1024 yang digambar: logo ditambah ruang uap di atasnya.
  static const view = Rect.fromLTRB(172, -230, 852, 890);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return CustomPaint(
      size: Size(height * view.width / view.height, height),
      painter: _PodMarkPainter(
        level: level.clamp(0.0, 1.0),
        wave: wave,
        vapour: vapour,
        empty: Color.alphaBlend(context.scheme.onSurface.withValues(alpha: 0.10),
            context.scheme.surface),
        emptyInk: Color.alphaBlend(context.scheme.onSurface.withValues(alpha: 0.28),
            context.scheme.surface),
        mist: t.isDark ? const Color(0xFFCFF6FD) : context.scheme.primary,
      ),
    );
  }
}

class _PodMarkPainter extends CustomPainter {
  _PodMarkPainter({
    required this.level,
    required this.wave,
    required this.vapour,
    required this.empty,
    required this.emptyInk,
    required this.mist,
  });

  final double level;
  final double wave;
  final double? vapour;
  final Color empty;
  final Color emptyInk;
  final Color mist;

  @override
  void paint(Canvas canvas, Size size) {
    const view = PodMark.view;
    canvas
      ..scale(size.height / view.height)
      ..translate(-view.left, -view.top);

    VapeMark.paintShape(canvas, VapeMark.capPath, VapeMark.cap);
    VapeMark.paintShape(canvas, VapeMark.bodyPath, empty);
    VapeMark.paintCoil(canvas, emptyInk);

    if (level > 0) {
      const box = VapeMark.bodyRect;
      final amplitude = 26 * math.sin(math.pi * level);
      final top = box.bottom - box.height * level;
      final liquid = Path()..moveTo(box.left, box.bottom);
      for (var x = box.left; x <= box.right + 16; x += 16) {
        liquid.lineTo(x, top + amplitude * math.sin(x * 0.017 + wave * 2 * math.pi));
      }
      liquid
        ..lineTo(box.right, box.bottom)
        ..close();
      canvas
        ..save()
        ..clipPath(VapeMark.bodyPath)
        ..clipPath(liquid);
      VapeMark.paintShape(canvas, VapeMark.bodyPath, VapeMark.body);
      VapeMark.paintCoil(canvas, VapeMark.ink);
      canvas.restore();
    }

    final rise = vapour;
    if (rise == null) return;
    final puff = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);
    for (var i = 0; i < 3; i++) {
      final p = (rise + i / 3) % 1.0;
      puff.color = mist.withValues(alpha: 0.6 * math.sin(math.pi * p));
      canvas.drawCircle(
        Offset(VapeMark.capRect.center.dx + math.sin((p + i) * 5) * 70,
            VapeMark.capRect.top - 20 - p * 270),
        44 + p * 70,
        puff,
      );
    }
  }

  @override
  bool shouldRepaint(_PodMarkPainter old) =>
      old.level != level ||
      old.wave != wave ||
      old.vapour != vapour ||
      old.empty != empty ||
      old.emptyInk != emptyInk ||
      old.mist != mist;
}

/// Pod yang sedang bekerja: terisi lalu surut, berulang, dengan sedikit uap.
class WorkingPod extends StatefulWidget {
  const WorkingPod({super.key, this.height = 72});

  final double height;

  @override
  State<WorkingPod> createState() => _WorkingPodState();
}

class _WorkingPodState extends State<WorkingPod> with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
    animationBehavior: AnimationBehavior.preserve,
  )..repeat();

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _loop,
          builder: (context, _) {
            final t = _loop.value;
            final level = t < 0.75
                ? Curves.easeInOut.transform(t / 0.75)
                : 1 - Curves.easeInOut.transform((t - 0.75) / 0.25);
            return PodMark(
              height: widget.height,
              level: 0.12 + 0.82 * level,
              wave: (t * 2) % 1,
              vapour: (t * 1.5) % 1,
            );
          },
        ),
      );
}
