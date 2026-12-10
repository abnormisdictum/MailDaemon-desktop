import 'package:flutter/material.dart';

/// The MailDaemon mark, drawn exactly like the server's favicon.svg (a blue
/// rounded square with a white tower), so the app and the web interface
/// share one identity. It is drawn in code: nothing is loaded.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: const CustomPaint(painter: _BrandPainter()));
}

class _BrandPainter extends CustomPainter {
  const _BrandPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 32, size.height / 32);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 32, 32), const Radius.circular(7)), Paint()..color = const Color(0xFF2F6FDE));
    canvas.translate(5, 5);
    canvas.scale(.46, .46);
    final p = Path()
      ..moveTo(14, 42)
      ..lineTo(14, 17)
      ..cubicTo(14, 10, 19, 5, 24, 5)
      ..cubicTo(29, 5, 34, 10, 34, 17)
      ..lineTo(34, 42)
      ..moveTo(8, 42)
      ..lineTo(40, 42)
      ..moveTo(21, 13)
      ..lineTo(21, 35)
      ..moveTo(21, 13)
      ..lineTo(28, 19)
      ..moveTo(21, 21)
      ..lineTo(28, 27);
    canvas.drawPath(
      p,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
