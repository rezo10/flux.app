import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../theme.dart';

class StackedAvatar extends StatelessWidget {
  final String? profileImageUrl;
  final String? vehicleImageUrl;
  final double size;

  const StackedAvatar({
    super.key,
    this.profileImageUrl,
    this.vehicleImageUrl,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final baseSize = size;
    final overlaySize = size * 0.45;

    return SizedBox(
      width: baseSize,
      height: baseSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _buildCircularImage(
            radius: baseSize / 2,
            imageUrl: profileImageUrl,
            fallbackIcon: Icons.bolt, // Lightning icon
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(1.5),
              decoration: const BoxDecoration(
                color: FluxColors.background,
                shape: BoxShape.circle,
              ),
              child: _buildCircularImage(
                radius: overlaySize / 2,
                imageUrl: vehicleImageUrl,
                fallbackIcon: Icons.electric_car,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCircularImage({
    required double radius,
    String? imageUrl,
    required IconData fallbackIcon,
  }) {
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;

    return CircleAvatar(
      radius: radius,
      backgroundColor: FluxColors.surface,
      backgroundImage: hasImage ? CachedNetworkImageProvider(imageUrl!) : null,
      child: !hasImage
          ? Icon(
              fallbackIcon,
              color: FluxColors.neonGreen,
              size: radius,
            )
          : null,
    );
  }
}

