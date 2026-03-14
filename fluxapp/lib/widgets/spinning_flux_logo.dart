import 'package:flutter/material.dart';

import '../theme.dart';

/// Yükleme göstergesi — tüm ekranlarda circular progress spinner.
/// (SpinningFluxLogo adı korundu; mevcut kullanımlar değiştirilmedi.)
class SpinningFluxLogo extends StatelessWidget {
  final double size;

  const SpinningFluxLogo({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) {
    final strokeWidth = (size * 0.08).clamp(2.0, 4.0);
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: strokeWidth,
        valueColor: AlwaysStoppedAnimation<Color>(FluxColors.neonGreen),
      ),
    );
  }
}
