import 'package:flutter/material.dart';

enum CarStyle { suv, sedan, hatchback }

CarStyle getCarStyleForBrand(String brand) {
  final l = brand.toLowerCase();
  if (l.contains('tesla') ||
      l.contains('mercedes') ||
      l.contains('bmw') ||
      l.contains('renault') ||
      l.contains('volvo')) {
    return CarStyle.sedan;
  }
  if (l.contains('byd') ||
      l.contains('mini') ||
      l.contains('volkswagen')) {
    return CarStyle.hatchback;
  }
  // Default for Togg, Kia, Hyundai, Citroen, Peugeot, Opel
  return CarStyle.suv;
}

/// Draws a premium glowing neon car silhouette line art perfectly scaled to 100x40.
class CarSilhouette extends StatelessWidget {
  final CarStyle style;
  final double width;
  final double height;
  final Color color;

  const CarSilhouette({
    super.key,
    required this.style,
    this.width = 100,
    this.height = 40,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: _CarPainter(style: style, color: color),
    );
  }
}

class _CarPainter extends CustomPainter {
  final CarStyle style;
  final Color color;

  _CarPainter({required this.style, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 40);

    final Paint glowPaint = Paint()
      ..color = color.withOpacity(0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);

    final Paint paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final Path bodyPath = Path();
    final Path detailsPath = Path();

    switch (style) {
      case CarStyle.sedan:
        _buildSedan(bodyPath, detailsPath);
        break;
      case CarStyle.hatchback:
        _buildHatchback(bodyPath, detailsPath);
        break;
      case CarStyle.suv:
      default:
        _buildSuv(bodyPath, detailsPath);
        break;
    }

    final fullPath = Path()
      ..addPath(bodyPath, Offset.zero)
      ..addPath(detailsPath, Offset.zero);

    canvas.drawPath(fullPath, glowPaint);
    canvas.drawPath(fullPath, paint);

    canvas.restore();
  }

  void _buildSuv(Path p, Path d) {
    // Body (Starts from rear bottom)
    p.moveTo(10, 32);
    p.lineTo(10, 20); // rear back
    p.quadraticBezierTo(10, 10, 16, 8); // trunk to roof rear
    p.lineTo(26, 6); // roof upward slope
    p.quadraticBezierTo(32, 5, 40, 5); // roof top
    p.lineTo(52, 5); // forward roof
    p.quadraticBezierTo(60, 5, 68, 12); // windshield down
    p.lineTo(76, 17); // windshield end
    p.quadraticBezierTo(86, 18, 90, 22); // hood to nose
    p.lineTo(92, 28); // front nose dive
    p.quadraticBezierTo(92, 32, 88, 32); // front bumper
    // Wheels and undercarriage
    p.lineTo(84, 32);
    p.arcToPoint(const Offset(66, 32), radius: const Radius.circular(9), clockwise: false); // Front well
    p.lineTo(34, 32); // Skirt
    p.arcToPoint(const Offset(16, 32), radius: const Radius.circular(9), clockwise: false); // Rear well
    p.lineTo(12, 32);
    p.quadraticBezierTo(10, 32, 10, 30);

    // Details - Wheels
    d.addOval(Rect.fromCircle(center: const Offset(75, 32), radius: 5.5));
    d.addOval(Rect.fromCircle(center: const Offset(25, 32), radius: 5.5));

    // Details - Window Greenhouse
    d.moveTo(20, 18);
    d.lineTo(68, 18); // horizontal beltline
    d.lineTo(55, 10); // a-pillar
    d.lineTo(28, 10); // roof line
    d.lineTo(20, 18); // c-pillar
    // B-Pillar 
    d.moveTo(43, 18);
    d.lineTo(41, 10);
  }

  void _buildSedan(Path p, Path d) {
    p.moveTo(6, 32);
    p.lineTo(6, 26);
    p.quadraticBezierTo(6, 18, 14, 18); // rear bumper to trunk
    p.lineTo(24, 18); // trunk flat
    p.quadraticBezierTo(32, 18, 40, 9); // fastback c-pillar
    p.quadraticBezierTo(46, 5, 52, 5); // roof
    p.lineTo(56, 5); 
    p.quadraticBezierTo(64, 5, 74, 15); // windshield
    p.lineTo(82, 21); // hood
    p.quadraticBezierTo(90, 23, 94, 27); // nose
    p.quadraticBezierTo(96, 30, 92, 32); // front bumper
    
    p.lineTo(86, 32);
    p.arcToPoint(const Offset(68, 32), radius: const Radius.circular(9), clockwise: false);
    p.lineTo(32, 32);
    p.arcToPoint(const Offset(14, 32), radius: const Radius.circular(9), clockwise: false);
    p.lineTo(8, 32);
    p.quadraticBezierTo(6, 32, 6, 30);

    // Wheels
    d.addOval(Rect.fromCircle(center: const Offset(77, 32), radius: 5.5));
    d.addOval(Rect.fromCircle(center: const Offset(23, 32), radius: 5.5));

    // Windows
    d.moveTo(27, 20);
    d.lineTo(68, 20); // beltline
    d.lineTo(56, 10); // a-pillar
    d.lineTo(46, 10); // roof
    d.lineTo(34, 15); // c-pillar
    d.quadraticBezierTo(30, 18, 27, 20); 

    // B-Pillar
    d.moveTo(48, 20);
    d.lineTo(46, 10);
  }

  void _buildHatchback(Path p, Path d) {
    p.moveTo(8, 32);
    p.lineTo(8, 22);
    p.quadraticBezierTo(10, 12, 18, 10); // flat back hatch
    p.lineTo(28, 8); 
    p.quadraticBezierTo(34, 6, 42, 6); // roof
    p.lineTo(50, 6);
    p.quadraticBezierTo(58, 6, 68, 14); // windshield
    p.lineTo(78, 20); 
    p.quadraticBezierTo(88, 22, 92, 26); // hood
    p.quadraticBezierTo(94, 30, 90, 32); // bumper

    p.lineTo(84, 32);
    p.arcToPoint(const Offset(66, 32), radius: const Radius.circular(9), clockwise: false);
    p.lineTo(34, 32);
    p.arcToPoint(const Offset(16, 32), radius: const Radius.circular(9), clockwise: false);
    p.lineTo(10, 32);
    p.quadraticBezierTo(8, 32, 8, 30);

    // Wheels
    d.addOval(Rect.fromCircle(center: const Offset(75, 32), radius: 5.5));
    d.addOval(Rect.fromCircle(center: const Offset(25, 32), radius: 5.5));

    // Windows
    d.moveTo(18, 20);
    d.lineTo(68, 20); // beltline
    d.lineTo(56, 11); // a-pillar
    d.lineTo(28, 11); // roof
    d.lineTo(18, 20); // backend c-pillar

    // b-pillar
    d.moveTo(43, 20);
    d.lineTo(41, 11);
  }

  @override
  bool shouldRepaint(covariant _CarPainter oldDelegate) {
    return oldDelegate.style != style || oldDelegate.color != color;
  }
}
