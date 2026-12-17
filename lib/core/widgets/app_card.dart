import 'package:flutter/material.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final BorderSide? borderSide;
  final double borderRadius;
  final String? semanticLabel;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.backgroundColor,
    this.borderSide,
    this.borderRadius = 16,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final surface = backgroundColor ?? AppColors.cardSurface(context);
    final border =
        borderSide ??
        BorderSide(color: AppColors.cardBorder(context), width: 1);
    final radius = BorderRadius.circular(borderRadius);

    final content = Padding(padding: padding, child: child);

    Widget card = Material(
      color: surface,
      shape: RoundedRectangleBorder(borderRadius: radius, side: border),
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: content,
              ),
            )
          : content,
    );

    if (semanticLabel != null) {
      card = Semantics(
        button: onTap != null,
        label: semanticLabel,
        child: card,
      );
    }

    return card;
  }
}
