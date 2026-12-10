import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The glossy price tag from the onboarding design, drawn in code.
class PriceTagIcon extends StatelessWidget {
  const PriceTagIcon({super.key, this.size = 160});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _PriceTagPainter()),
    );
  }
}

class _PriceTagPainter extends CustomPainter {
  const _PriceTagPainter();

  // Traced from the design on a 740 x 620 crop; the tag fits a 600 x 600 box.
  static const _tagPoints = <Offset>[
    Offset(332, 92),
    Offset(500, 102),
    Offset(618, 232),
    Offset(610, 365),
    Offset(335, 608),
    Offset(78, 398),
  ];

  static Path _roundedPolygon(List<Offset> points, double radius) {
    final path = Path();
    final count = points.length;
    for (var i = 0; i < count; i++) {
      final prev = points[(i - 1 + count) % count];
      final cur = points[i];
      final next = points[(i + 1) % count];
      final toPrev = prev - cur;
      final toNext = next - cur;
      final r1 = math.min(radius, toPrev.distance / 2);
      final r2 = math.min(radius, toNext.distance / 2);
      final start = cur + toPrev / toPrev.distance * r1;
      final end = cur + toNext / toNext.distance * r2;
      if (i == 0) {
        path.moveTo(start.dx, start.dy);
      } else {
        path.lineTo(start.dx, start.dy);
      }
      path.quadraticBezierTo(cur.dx, cur.dy, end.dx, end.dy);
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 600);
    canvas.translate(-60, -20);

    final tag = _roundedPolygon(_tagPoints, 40);
    final bounds = tag.getBounds();

    // Darker green glow behind the lower right of the tag.
    final glow = Rect.fromCircle(center: const Offset(505, 480), radius: 108);
    canvas.drawCircle(
      glow.center,
      108,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3DB874), Color(0xFF0E7B58)],
        ).createShader(glow),
    );

    // Soft shadow under the tag.
    canvas.drawPath(
      tag.shift(const Offset(0, 16)),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
    );

    // Tag body, with the hole punched out.
    canvas.saveLayer(bounds.inflate(40), Paint());
    canvas.drawPath(
      tag,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFF7F8F5), Color(0xFFE8F6DC), Color(0xFFB2EE7A)],
          stops: [0, 0.5, 1],
        ).createShader(bounds),
    );
    canvas.drawCircle(
      const Offset(465, 215),
      36,
      Paint()..blendMode = BlendMode.clear,
    );
    canvas.restore();

    // Glossy band along the lower right edge.
    canvas.save();
    canvas.clipPath(tag);
    final glass = Path()
      ..moveTo(246, 556)
      ..cubicTo(300, 430, 410, 350, 520, 350)
      ..lineTo(620, 380)
      ..lineTo(335, 620)
      ..close();
    canvas.drawPath(glass, Paint()..color = const Color(0x59FFFFFF));
    canvas.restore();

    // The white ring through the hole.
    final ring = Path()
      ..moveTo(480, 212)
      ..cubicTo(448, 130, 505, 48, 580, 48)
      ..cubicTo(655, 48, 655, 135, 604, 182);
    canvas.drawPath(
      ring.shift(const Offset(0, 8)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 30
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x44000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawPath(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 30
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFF4F7F4),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PriceTagPainter oldDelegate) => false;
}
