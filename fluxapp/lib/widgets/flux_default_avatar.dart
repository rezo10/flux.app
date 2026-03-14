import 'package:flutter/material.dart';

import '../theme.dart';

/// Varsayılan profil avatarı: atanan renk dış daire kenarı, boşluk, iç daire + şimşek ikonu renkli çizgiyle.
/// [radius] dış dairenin yarıçapı; [accentColor] kullanıcıya atanan renk.
class FluxDefaultAvatar extends StatelessWidget {
  final double radius;
  final Color accentColor;

  const FluxDefaultAvatar({
    super.key,
    required this.radius,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final gap = (radius * 0.10).clamp(1.5, 5.0);
    final borderWidth = (radius * 0.07).clamp(1.0, 2.5);
    final innerRadius = (radius - gap - borderWidth).clamp(4.0, 100.0);
    final iconSize = innerRadius * 0.95;
    final strokeSize = (iconSize * 0.10).clamp(1.0, 3.0);

    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: accentColor, width: borderWidth),
      ),
      padding: EdgeInsets.all(gap),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: FluxColors.surfaceElevated,
          border: Border.all(color: accentColor, width: borderWidth * 0.6),
        ),
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              Icons.bolt_rounded,
              size: iconSize + strokeSize,
              color: accentColor,
            ),
            Icon(
              Icons.bolt_rounded,
              size: iconSize,
              color: Colors.white,
            ),
          ],
        ),
      ),
    );
  }
}
