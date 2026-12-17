import 'package:flutter/material.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';

class AvatarBadge extends StatelessWidget {
  final String initials;
  final String? imageUrl;
  final double radius;
  final bool excludeSemantics;

  const AvatarBadge({
    super.key,
    required this.initials,
    this.imageUrl,
    this.radius = 24,
    this.excludeSemantics = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bgColor = AppColors.primary.withValues(alpha: isDark ? 0.24 : 0.16);
    final fgColor = isDark ? AppColors.primaryLight : AppColors.primaryDark;
    final displayInitials = initials.trim().isEmpty
        ? '?'
        : initials.trim().toUpperCase();

    // Offline-first safety: only load bundled asset paths if supplied;
    // never perform unguarded network fetches in avatar badges.
    final isAssetPath =
        imageUrl != null && imageUrl!.trim().startsWith('assets/');

    Widget avatar = CircleAvatar(
      radius: radius,
      backgroundImage: isAssetPath ? AssetImage(imageUrl!.trim()) : null,
      backgroundColor: bgColor,
      child: isAssetPath
          ? null
          : Text(
              displayInitials,
              style: TextStyle(
                color: fgColor,
                fontWeight: FontWeight.bold,
                fontSize: radius * 0.75,
              ),
            ),
    );

    if (excludeSemantics) {
      avatar = ExcludeSemantics(child: avatar);
    }

    return avatar;
  }
}
