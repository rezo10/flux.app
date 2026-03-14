import 'package:flutter/material.dart';

import '../theme.dart';

/// Global FLUX background wrapper.
///
/// Base: navy EV doodle (lacivert_arkaplan.jpeg).
/// Overlay: subtle Telegram-style color gradient at edges — cheerful, elite,
/// eye-friendly; no dots or shapes.
/// [backgroundColor] null ise FluxColors.background; sohbet sayfalarında daha açık ton için FluxColors.chatBackground kullanılabilir.
class FluxBackground extends StatelessWidget {
  final Widget child;
  final Color? backgroundColor;
  final double imageOpacity;

  const FluxBackground({
    super.key,
    required this.child,
    this.backgroundColor,
    this.imageOpacity = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? FluxColors.background;
    return Container(
      decoration: BoxDecoration(
        color: bg,
        image: DecorationImage(
          image: AssetImage('assets/images/lacivert_arkaplan.jpeg'),
          fit: BoxFit.cover,
          opacity: imageOpacity,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Telegram-style color glow at edges — neşeli, renkli, elit; göz yormaz
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 1.2,
                  colors: [
                    Colors.transparent,
                    // Ortada yumuşak teal halo, kenarlara doğru mavi
                    FluxColors.chatAccent.withOpacity(0.12),
                    FluxColors.neonCyan.withOpacity(0.08),
                  ],
                  stops: const [0.3, 0.75, 1.0],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    // Üst-sol köşeden ince mavi vurgular
                    FluxColors.neonCyan.withOpacity(0.06),
                    Colors.transparent,
                    FluxColors.chatAccent.withOpacity(0.09),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
