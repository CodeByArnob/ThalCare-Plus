import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';

/// Paints a directional iOS Liquid Glass specular rim around [borderRadius].
///
/// Top-left edges catch crisp bright light while bottom-right edges carry a
/// softer caustic reflection, creating refractive edge depth without heavy
/// solid borders.
class LiquidGlassRimPainter extends CustomPainter {
  const LiquidGlassRimPainter({
    required this.borderRadius,
    this.strokeWidth = 1.15,
    this.topAlpha = 0.92,
    this.midAlpha = 0.34,
    this.bottomAlpha = 0.62,
    this.tint,
  });

  final BorderRadius borderRadius;
  final double strokeWidth;
  final double topAlpha;
  final double midAlpha;
  final double bottomAlpha;
  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final inset = strokeWidth / 2;
    final rrect = borderRadius.toRRect(rect).deflate(inset);
    final bottomHighlight = tint != null
        ? Color.lerp(Colors.white, tint, 0.35)!
        : Colors.white;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: topAlpha),
          Colors.white.withValues(alpha: midAlpha),
          bottomHighlight.withValues(alpha: bottomAlpha),
        ],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(rect);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant LiquidGlassRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.topAlpha != topAlpha ||
      oldDelegate.midAlpha != midAlpha ||
      oldDelegate.bottomAlpha != bottomAlpha ||
      oldDelegate.tint != tint;
}

/// Unified iOS Liquid Glass container with directional specular rim lighting,
/// optical top sheen, translucent depth gradient, and optional real-time
/// [BackdropFilter] blur for floating surfaces.
class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.lg)),
    this.padding,
    this.margin,
    this.blurSigma = 0,
    this.tint,
    this.topFillAlpha = 0.97,
    this.bottomFillAlpha = 0.92,
    this.topRimAlpha = 0.92,
    this.bottomRimAlpha = 0.45,
    this.sheenAlpha = 0.10,
    this.strokeWidth = 1.05,
    this.shadows,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  /// When greater than zero, applies a real-time [BackdropFilter] Gaussian blur.
  /// Keep `0` inside long scrolling lists for locked 60/120fps performance, and
  /// use `16`–`24` on floating navigation bars, sheets, dialogs, and controls.
  final double blurSigma;
  final Color? tint;
  final double topFillAlpha;
  final double bottomFillAlpha;
  final double topRimAlpha;
  final double bottomRimAlpha;
  final double sheenAlpha;
  final double strokeWidth;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final tintColor = tint;
    final topColor = tintColor == null
        ? Colors.white.withValues(alpha: topFillAlpha)
        : Color.lerp(
            Colors.white,
            tintColor,
            0.09,
          )!.withValues(alpha: topFillAlpha);
    final midColor = tintColor == null
        ? const Color(
            0xFFFCFFFE,
          ).withValues(alpha: (topFillAlpha + bottomFillAlpha) / 2)
        : Color.lerp(
            const Color(0xFFFCFFFE),
            tintColor,
            0.07,
          )!.withValues(alpha: (topFillAlpha + bottomFillAlpha) / 2);
    final bottomColor = tintColor == null
        ? const Color(0xFFF3FBF7).withValues(alpha: bottomFillAlpha)
        : Color.lerp(
            const Color(0xFFF6FCF9),
            tintColor,
            0.12,
          )!.withValues(alpha: bottomFillAlpha);
    final outerBorderColor = tintColor == null
        ? AppColors.border.withValues(alpha: 0.85)
        : tintColor.withValues(alpha: 0.24);

    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(color: outerBorderColor, width: 0.9),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [topColor, midColor, bottomColor],
          stops: const [0.0, 0.52, 1.0],
        ),
      ),
      child: Stack(
        children: [
          if (sheenAlpha > 0)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 28,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: sheenAlpha),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: LiquidGlassRimPainter(
                  borderRadius: borderRadius,
                  strokeWidth: strokeWidth,
                  topAlpha: topRimAlpha,
                  bottomAlpha: bottomRimAlpha,
                  tint: tintColor,
                ),
              ),
            ),
          ),
          if (padding != null)
            Padding(padding: padding!, child: child)
          else
            child,
        ],
      ),
    );

    if (blurSigma > 0) {
      surface = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: surface,
        ),
      );
    } else {
      surface = ClipRRect(borderRadius: borderRadius, child: surface);
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow:
            shadows ?? AppShadows.level2For(Theme.of(context).brightness),
      ),
      child: surface,
    );
  }
}

/// Luminous ambient emerald-mint-aqua canvas painted behind Liquid Glass
/// surfaces so translucency and backdrop blur refract organic color depth.
class LiquidGlassBackdrop extends StatelessWidget {
  const LiquidGlassBackdrop({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final layer = DecoratedBox(
      decoration: const BoxDecoration(gradient: AppGradients.appBackground),
      child: Stack(
        children: [
          Positioned(
            top: -110,
            right: -80,
            child: _AmbientOrb(
              color: AppColors.mint.withValues(alpha: 0.28),
              size: 360,
            ),
          ),
          Positioned(
            top: 190,
            left: -90,
            child: _AmbientOrb(
              color: AppColors.cyan.withValues(alpha: 0.10),
              size: 280,
            ),
          ),
          Positioned(
            bottom: 80,
            right: -95,
            child: _AmbientOrb(
              color: const Color(0xFFBAE6FD).withValues(alpha: 0.16),
              size: 300,
            ),
          ),
          Positioned(
            bottom: -150,
            left: -100,
            child: _AmbientOrb(
              color: AppColors.brandSoft.withValues(alpha: 0.30),
              size: 400,
            ),
          ),
          if (child != null) Positioned.fill(child: child!),
        ],
      ),
    );
    return layer;
  }
}

class _AmbientOrb extends StatelessWidget {
  const _AmbientOrb({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color,
              color.withValues(alpha: color.a * 0.38),
              color.withValues(alpha: 0),
            ],
            stops: const [0.0, 0.52, 1.0],
          ),
        ),
      ),
    );
  }
}

/// Frosted capsule action pill used inside headers and floating toolbars.
class LiquidGlassPillButton extends StatefulWidget {
  const LiquidGlassPillButton({
    super.key,
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.pill)),
    this.darkSurface = true,
    this.semanticLabel,
  });

  final VoidCallback? onTap;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final bool darkSurface;
  final String? semanticLabel;

  @override
  State<LiquidGlassPillButton> createState() => _LiquidGlassPillButtonState();
}

class _LiquidGlassPillButtonState extends State<LiquidGlassPillButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || widget.onTap == null) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.darkSurface;
    final button = AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: AppMotion.fast,
      curve: AppMotion.standardCurve,
      child: ClipRRect(
        borderRadius: widget.borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap == null
                  ? null
                  : () {
                      AppHaptics.selection();
                      widget.onTap!();
                    },
              onTapDown: (_) => _setPressed(true),
              onTapCancel: () => _setPressed(false),
              onTapUp: (_) => _setPressed(false),
              borderRadius: widget.borderRadius,
              splashColor: (dark ? Colors.white : AppColors.brand).withValues(
                alpha: 0.16,
              ),
              highlightColor: (dark ? Colors.white : AppColors.brand)
                  .withValues(alpha: 0.08),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: widget.borderRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: dark
                        ? [
                            Colors.white.withValues(
                              alpha: _pressed ? 0.24 : 0.18,
                            ),
                            Colors.white.withValues(
                              alpha: _pressed ? 0.12 : 0.08,
                            ),
                          ]
                        : [
                            Colors.white.withValues(
                              alpha: _pressed ? 0.99 : 0.97,
                            ),
                            const Color(0xFFF3FBF7).withValues(alpha: 0.92),
                          ],
                  ),
                  border: dark
                      ? null
                      : Border.all(color: AppColors.border, width: 0.9),
                ),
                child: CustomPaint(
                  painter: LiquidGlassRimPainter(
                    borderRadius: widget.borderRadius,
                    strokeWidth: 1.05,
                    topAlpha: dark ? 0.48 : 0.92,
                    midAlpha: dark ? 0.18 : 0.34,
                    bottomAlpha: dark ? 0.30 : 0.56,
                  ),
                  child: Padding(padding: widget.padding, child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.semanticLabel == null) return button;
    return Semantics(button: true, label: widget.semanticLabel, child: button);
  }
}

/// Destination descriptor for [FloatingGlassTabBar].
class GlassTabItem {
  const GlassTabItem({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

/// iOS 26 floating Liquid Glass capsule navigation bar with real-time
/// [BackdropFilter] blur, directional specular rim, and a sliding refractive
/// selection lens.
class FloatingGlassTabBar extends StatelessWidget {
  const FloatingGlassTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<GlassTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const double barHeight = 68;
  static const double outerBottomMargin = 10;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final activeIndex = selectedIndex.clamp(0, items.length - 1);
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final capsuleRadius = BorderRadius.circular(32);

    return SafeArea(
      top: false,
      left: false,
      right: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          14,
          0,
          14,
          bottomInset + outerBottomMargin,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 490),
            child: Container(
              height: barHeight,
              decoration: BoxDecoration(
                borderRadius: capsuleRadius,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF062C22).withValues(alpha: 0.14),
                    blurRadius: 34,
                    spreadRadius: -12,
                    offset: const Offset(0, 16),
                  ),
                  BoxShadow(
                    color: AppColors.brand.withValues(alpha: 0.08),
                    blurRadius: 18,
                    spreadRadius: -6,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: capsuleRadius,
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: capsuleRadius,
                      border: Border.all(
                        color: AppColors.border.withValues(alpha: 0.92),
                        width: 1.0,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: 0.94),
                          const Color(0xFFF5FCF8).withValues(alpha: 0.89),
                        ],
                      ),
                    ),
                    child: CustomPaint(
                      foregroundPainter: LiquidGlassRimPainter(
                        borderRadius: capsuleRadius,
                        strokeWidth: 1.25,
                        topAlpha: 0.96,
                        midAlpha: 0.42,
                        bottomAlpha: 0.68,
                        tint: AppColors.mint,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final slotWidth =
                                constraints.maxWidth / items.length;
                            return Stack(
                              children: [
                                AnimatedPositioned(
                                  duration: AppMotion.emphasized,
                                  curve: AppMotion.spring,
                                  left: activeIndex * slotWidth,
                                  top: 0,
                                  bottom: 0,
                                  width: slotWidth,
                                  child: const _FloatingGlassLens(),
                                ),
                                Row(
                                  children: [
                                    for (var i = 0; i < items.length; i++)
                                      Expanded(
                                        child: _FloatingGlassTabButton(
                                          item: items[i],
                                          selected: i == activeIndex,
                                          onTap: () => onSelected(i),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingGlassLens extends StatelessWidget {
  const _FloatingGlassLens();

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(27);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.98),
            AppColors.brandSoft.withValues(alpha: 0.72),
            AppColors.mint.withValues(alpha: 0.44),
          ],
          stops: const [0.0, 0.58, 1.0],
        ),
        border: Border.all(
          color: AppColors.brand.withValues(alpha: 0.24),
          width: 0.9,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.brand.withValues(alpha: 0.16),
            blurRadius: 14,
            spreadRadius: -5,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: CustomPaint(
        painter: LiquidGlassRimPainter(
          borderRadius: radius,
          strokeWidth: 1.0,
          topAlpha: 0.96,
          midAlpha: 0.45,
          bottomAlpha: 0.65,
          tint: AppColors.brand,
        ),
      ),
    );
  }
}

class _FloatingGlassTabButton extends StatefulWidget {
  const _FloatingGlassTabButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final GlassTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_FloatingGlassTabButton> createState() =>
      _FloatingGlassTabButtonState();
}

class _FloatingGlassTabButtonState extends State<_FloatingGlassTabButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final foreground = selected ? AppColors.brandDeep : AppColors.slate;

    return Semantics(
      button: true,
      selected: selected,
      label: widget.item.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(27),
        child: InkWell(
          borderRadius: BorderRadius.circular(27),
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          splashColor: AppColors.brand.withValues(alpha: 0.10),
          highlightColor: AppColors.brand.withValues(alpha: 0.05),
          child: AnimatedScale(
            scale: _pressed ? 0.92 : (selected ? 1.03 : 1.0),
            duration: AppMotion.fast,
            curve: AppMotion.spring,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.item.icon,
                    size: selected ? 23 : 21,
                    color: selected ? AppColors.brandDeep : foreground,
                  ),
                  const SizedBox(height: 2),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        widget.item.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.05,
                          fontWeight: selected
                              ? FontWeight.w900
                              : FontWeight.w800,
                          color: selected ? AppColors.brandDeep : foreground,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
