import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/flux_logo.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FluxColors.background,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          color: FluxColors.background,
          image: DecorationImage(
            image: AssetImage('assets/images/lacivert_arkaplan.jpeg'),
            fit: BoxFit.cover,
            opacity: 0.18,
          ),
        ),
        child: const Center(
          child: FluxLogo(size: 210),
        ),
      ),
    );
  }
}
