import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import 'liquid_glass.dart';

class PremiumSegmentedControl extends StatelessWidget {
  const PremiumSegmentedControl({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 54,
  });

  final List<String> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final activeIndex = selectedIndex.clamp(0, items.length - 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const outerPadding = AppSpacing.xxs;
        final segmentWidth = (width - outerPadding * 2) / items.length;

        final trackRadius = BorderRadius.circular(AppRadius.lg);
        return Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: trackRadius,
            boxShadow: AppShadows.level2For(Theme.of(context).brightness),
          ),
          child: ClipRRect(
            borderRadius: trackRadius,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: AppColors.border.withValues(alpha: 0.90),
                    width: 1.0,
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.96),
                      const Color(0xFFF4FBF7).withValues(alpha: 0.92),
                    ],
                  ),
                  borderRadius: trackRadius,
                ),
                child: CustomPaint(
                  foregroundPainter: LiquidGlassRimPainter(
                    borderRadius: trackRadius,
                    strokeWidth: 1.15,
                    topAlpha: 0.94,
                    midAlpha: 0.36,
                    bottomAlpha: 0.62,
                    tint: AppColors.mint,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(outerPadding),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.md + 4),
                      child: Stack(
                        children: [
                          AnimatedPositioned(
                            duration: AppMotion.standard,
                            curve: AppMotion.spring,
                            left: activeIndex * segmentWidth,
                            top: 0,
                            bottom: 0,
                            width: segmentWidth,
                            child: const _PremiumSegmentIndicator(),
                          ),
                          Row(
                            children: [
                              for (var i = 0; i < items.length; i++)
                                Expanded(
                                  child: _PremiumSegmentButton(
                                    label: items[i],
                                    selected: activeIndex == i,
                                    onTap: () => onChanged(i),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PremiumSegmentIndicator extends StatelessWidget {
  const _PremiumSegmentIndicator();

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.md + 4);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppGradients.header,
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.brand.withValues(alpha: 0.30),
            blurRadius: 18,
            spreadRadius: -7,
            offset: const Offset(0, 9),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.24),
            blurRadius: 1,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: CustomPaint(
        painter: LiquidGlassRimPainter(
          borderRadius: radius,
          strokeWidth: 1.0,
          topAlpha: 0.45,
          midAlpha: 0.16,
          bottomAlpha: 0.25,
        ),
      ),
    );
  }
}

class _PremiumSegmentButton extends StatelessWidget {
  const _PremiumSegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          AppHaptics.selection();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        splashColor: AppColors.brand.withValues(alpha: 0.08),
        highlightColor: AppColors.brand.withValues(alpha: 0.04),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: AnimatedDefaultTextStyle(
              duration: AppMotion.fast,
              curve: AppMotion.standardCurve,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? Colors.white : AppColors.slate,
                fontWeight: selected ? FontWeight.w900 : FontWeight.w800,
                fontSize: 13.2,
                height: 1,
                letterSpacing: 0,
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            ),
          ),
        ),
      ),
    );
  }
}
