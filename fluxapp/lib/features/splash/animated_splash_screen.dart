import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import '../../widgets/flux_logo.dart';

class AnimatedSplashScreen extends StatefulWidget {
  final VoidCallback onReady;

  const AnimatedSplashScreen({super.key, required this.onReady});

  @override
  State<AnimatedSplashScreen> createState() => _AnimatedSplashScreenState();
}

class _AnimatedSplashScreenState extends State<AnimatedSplashScreen> {
  @override
  void initState() {
    super.initState();
    // Logo tamamen render edildikten sonra native splash'i kaldır
    // ve BEKLEMEDEN doğrudan ana ekrana yönlendir.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FlutterNativeSplash.remove();
      if (mounted) widget.onReady();
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF0F141C), // Native splash background rengi ile tamamen aynı
      body: Center(
        // Herhangi bir animasyon veya arka parlama olmadan sadece "Tertemiz Logo"
        child: FluxLogo(size: 96), // Küçültüldü: ekranda daha dengeli görünüm
      ),
    );
  }
}
