import 'package:flutter/material.dart';

const String kFluxLogoAssetPath = 'assets/images/newlogoflux.png';

class FluxLogo extends StatelessWidget {
  final double size;

  const FluxLogo({
    super.key,
    this.size = 120,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      kFluxLogoAssetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
    );
  }
}
