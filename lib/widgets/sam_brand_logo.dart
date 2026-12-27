import 'package:flutter/material.dart';
import '../theme/sam_energy_theme.dart';

class SamBrandLogo extends StatelessWidget {
  final double size;
  final bool showTitle;
  final String title;
  final String? subtitle;

  const SamBrandLogo({
    super.key,
    this.size = 36,
    this.showTitle = true,
    this.title = 'منصة إدارة سام',
    this.subtitle = 'Sam Energy',
  });

  @override
  Widget build(BuildContext context) {
    final logoWidget = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.asset(
        SamEnergyTheme.logoAssetPath,
        height: size,
        width: size,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Container(
          height: size,
          width: size,
          decoration: BoxDecoration(
            color: SamEnergyTheme.primaryGreen.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.wb_sunny_rounded,
            color: SamEnergyTheme.solarGold,
            size: size * 0.65,
          ),
        ),
      ),
    );

    if (!showTitle) return logoWidget;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        logoWidget,
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: SamEnergyTheme.darkNavy,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty)
                Text(
                  subtitle!,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SamEnergyTheme.primaryGreen,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
