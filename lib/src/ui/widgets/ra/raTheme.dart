import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Paleta das telas de RA. Mesma linguagem da Home: verde-sálvia da marca,
/// "tinta-floresta" no lugar de preto e uma superfície verde bem clara.
class RaColors {
  RaColors._();

  static const sage = Color(0xFFA9D3BB);
  static const ink = Color(0xFF142B20);
  static const surface = Color(0xFFF3F8F4);
}

/// Estilo dos rótulos de ação e títulos (Space Grotesk, como na Home).
TextStyle raLabel({
  double size = 14,
  FontWeight weight = FontWeight.w700,
  Color color = RaColors.ink,
}) {
  return GoogleFonts.spaceGrotesk(
    fontSize: size,
    fontWeight: weight,
    letterSpacing: 0.4,
    color: color,
  );
}

/// Botão de largura total. [filled] = ação principal (sálvia cheio);
/// sem [filled] = ação secundária (branco com contorno sálvia).
class RaButton extends StatelessWidget {
  const RaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = true,
    this.icon,
  });

  final String label;
  final VoidCallback onPressed;
  final bool filled;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: filled ? RaColors.sage : Colors.white,
          foregroundColor: RaColors.ink,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: filled
                ? BorderSide.none
                : const BorderSide(color: RaColors.sage, width: 1.6),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18),
              const SizedBox(width: 8),
            ],
            Text(label, style: raLabel()),
          ],
        ),
      ),
    );
  }
}

/// Quatro cantos de mira (viewfinder) com um [child] opcional ao centro.
class RaViewfinder extends StatelessWidget {
  const RaViewfinder({
    super.key,
    this.size = 148,
    this.color = RaColors.ink,
    this.child,
  });

  final double size;
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CornersPainter(color),
        child: child == null ? null : Center(child: child),
      ),
    );
  }
}

class _CornersPainter extends CustomPainter {
  _CornersPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const double arm = 22;
    final w = size.width;
    final h = size.height;

    canvas.drawLine(const Offset(0, 0), const Offset(arm, 0), paint);
    canvas.drawLine(const Offset(0, 0), const Offset(0, arm), paint);

    canvas.drawLine(Offset(w, 0), Offset(w - arm, 0), paint);
    canvas.drawLine(Offset(w, 0), Offset(w, arm), paint);

    canvas.drawLine(Offset(0, h), Offset(arm, h), paint);
    canvas.drawLine(Offset(0, h), Offset(0, h - arm), paint);

    canvas.drawLine(Offset(w, h), Offset(w - arm, h), paint);
    canvas.drawLine(Offset(w, h), Offset(w, h - arm), paint);
  }

  @override
  bool shouldRepaint(covariant _CornersPainter oldDelegate) =>
      oldDelegate.color != color;
}
