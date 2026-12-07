import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import 'liquid_glass.dart';

Future<T?> showPremiumBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: false,
    showDragHandle: false,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xFF061B14).withValues(alpha: 0.36),
    elevation: 0,
    builder: (sheetContext) => _PremiumBottomSheetFrame(
      showDragHandle: showDragHandle,
      useSafeArea: useSafeArea,
      child: Builder(builder: builder),
    ),
  );
}

class _PremiumBottomSheetFrame extends StatelessWidget {
  const _PremiumBottomSheetFrame({
    required this.child,
    required this.showDragHandle,
    required this.useSafeArea,
  });

  final Widget child;
  final bool showDragHandle;
  final bool useSafeArea;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    const radius = BorderRadius.vertical(top: Radius.circular(28));
    final maxHeight = media.size.height * 0.92;
    final content = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF062C22).withValues(alpha: 0.14),
              blurRadius: 38,
              spreadRadius: -14,
              offset: const Offset(0, -14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Material(
              color: Colors.transparent,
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
                      Colors.white.withValues(alpha: 0.98),
                      const Color(0xFFFCFFFE).withValues(alpha: 0.95),
                      const Color(0xFFF3FBF7).withValues(alpha: 0.92),
                    ],
                    stops: const [0, 0.56, 1],
                  ),
                  borderRadius: radius,
                ),
                child: CustomPaint(
                  foregroundPainter: const LiquidGlassRimPainter(
                    borderRadius: radius,
                    strokeWidth: 1.2,
                    topAlpha: 0.96,
                    midAlpha: 0.44,
                    bottomAlpha: 0.58,
                    tint: AppColors.mint,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showDragHandle)
                        Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 8),
                          child: Container(
                            width: 44,
                            height: 4.5,
                            decoration: BoxDecoration(
                              color: AppColors.teal.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      Flexible(child: child),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return useSafeArea
        ? SafeArea(top: false, child: content)
        : Padding(
            padding: EdgeInsets.only(bottom: media.padding.bottom),
            child: content,
          );
  }
}

class CustomCard extends StatefulWidget {
  const CustomCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.card,
    this.margin,
    this.onTap,
    this.color = Colors.white,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color color;

  @override
  State<CustomCard> createState() => _CustomCardState();
}

class _CustomCardState extends State<CustomCard> {
  bool _pressed = false;
  bool _hovered = false;

  void _setPressed(bool value) {
    if (_pressed == value || widget.onTap == null) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final radius = BorderRadius.circular(AppRadius.lg);
    final isWhite = widget.color == Colors.white;
    final interactive = widget.onTap != null;
    final card = AnimatedContainer(
      duration: AppMotion.standard,
      curve: AppMotion.standardCurve,
      margin: widget.margin,
      decoration: BoxDecoration(
        border: Border.all(
          color: isWhite
              ? AppColors.border.withValues(alpha: 0.92)
              : widget.color.withValues(alpha: 0.28),
          width: 0.95,
        ),
        gradient: isWhite
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: _hovered ? 1.0 : 0.98),
                  const Color(0xFFFCFFFE).withValues(alpha: 0.96),
                  const Color(0xFFF6FCF9).withValues(alpha: 0.94),
                ],
                stops: const [0, 0.54, 1],
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(widget.color, Colors.white, 0.14) ?? widget.color,
                  widget.color.withValues(alpha: 0.94),
                  Color.lerp(widget.color, Colors.black, 0.08) ?? widget.color,
                ],
              ),
        borderRadius: radius,
        boxShadow: isWhite
            ? (_pressed
                  ? AppShadows.level1For(brightness)
                  : AppShadows.level2For(brightness))
            : AppShadows.colored(widget.color, alpha: _pressed ? 0.14 : 0.22),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 26,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: isWhite ? 0.14 : 0.18),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (!isWhite)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _SurfaceTexturePainter(
                      color: Colors.white,
                      opacity: 0.016,
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: LiquidGlassRimPainter(
                    borderRadius: radius,
                    strokeWidth: isWhite ? 1.05 : 1.05,
                    topAlpha: isWhite ? (_hovered ? 0.96 : 0.88) : 0.48,
                    midAlpha: isWhite ? 0.28 : 0.16,
                    bottomAlpha: isWhite ? 0.45 : 0.26,
                    tint: isWhite ? AppColors.mint : widget.color,
                  ),
                ),
              ),
            ),
            Padding(padding: widget.padding, child: widget.child),
          ],
        ),
      ),
    );
    final scaled = AnimatedScale(
      scale: _pressed ? 0.988 : 1,
      duration: AppMotion.fast,
      curve: AppMotion.standardCurve,
      child: card,
    );
    return !interactive
        ? scaled
        : MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: Material(
              color: Colors.transparent,
              borderRadius: radius,
              child: InkWell(
                onTapDown: (_) => _setPressed(true),
                onTapCancel: () => _setPressed(false),
                onTapUp: (_) => _setPressed(false),
                onTap: () {
                  AppHaptics.light();
                  widget.onTap!();
                },
                borderRadius: radius,
                splashColor: AppColors.brand.withValues(alpha: 0.08),
                highlightColor: AppColors.brand.withValues(alpha: 0.04),
                child: scaled,
              ),
            ),
          );
  }
}

class _SurfaceTexturePainter extends CustomPainter {
  const _SurfaceTexturePainter({required this.color, required this.opacity});

  final Color color;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: opacity);
    const step = 18.0;
    for (var y = 0.0; y < size.height; y += step) {
      for (
        var x = (y / step).round().isEven ? 0.0 : step / 2;
        x < size.width;
        x += step
      ) {
        canvas.drawCircle(Offset(x, y), 0.65, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SurfaceTexturePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.opacity != opacity;
}

class PremiumIconSurface extends StatelessWidget {
  const PremiumIconSurface({
    super.key,
    required this.icon,
    required this.color,
    required this.size,
    required this.iconSize,
    required this.radius,
    this.foreground,
    this.pulseGlow = 0,
  });

  final IconData icon;
  final Color color;
  final Color? foreground;
  final double size;
  final double iconSize;
  final double radius;
  final double pulseGlow;

  @override
  Widget build(BuildContext context) {
    final glass = foreground == null;
    final materialColor = _premiumMedicalColor(color);
    final iconColor = foreground ?? materialColor;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, 0.38, 0.72, 1],
          colors: glass
              ? [
                  Color.lerp(materialColor, Colors.white, 0.88)!,
                  Color.lerp(materialColor, Colors.white, 0.78)!,
                  Color.lerp(materialColor, Colors.white, 0.66)!,
                  Color.lerp(materialColor, Colors.white, 0.56)!,
                ]
              : [
                  Color.lerp(
                    materialColor,
                    Colors.white,
                    0.18,
                  )!.withValues(alpha: 0.98),
                  materialColor.withValues(alpha: 0.96),
                  Color.lerp(
                    materialColor,
                    Colors.black,
                    0.08,
                  )!.withValues(alpha: 0.94),
                  Color.lerp(
                    materialColor,
                    Colors.black,
                    0.18,
                  )!.withValues(alpha: 0.92),
                ],
        ),
        border: Border.all(
          color: glass
              ? materialColor.withValues(alpha: 0.28)
              : Colors.white.withValues(alpha: 0.32),
        ),
        boxShadow: [
          BoxShadow(
            color: materialColor.withValues(alpha: 0.18 + pulseGlow * 0.12),
            blurRadius: 20 + pulseGlow * 8,
            spreadRadius: -10,
            offset: const Offset(0, 12),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: glass ? 0.045 : 0.065),
            blurRadius: 10,
            spreadRadius: -8,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.62, -0.72),
                    radius: 0.95,
                    colors: [
                      Colors.white.withValues(alpha: glass ? 0.26 : 0.28),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _PremiumIconOpticsPainter(
                  color: materialColor,
                  glass: glass,
                  pulseGlow: pulseGlow,
                  radius: radius,
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius - 1),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: glass ? 0.50 : 0.22),
                    width: 0.9,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: size * 0.26,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color.lerp(
                        color,
                        Colors.black,
                        0.28,
                      )!.withValues(alpha: glass ? 0.08 : 0.20),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: size * 0.12,
              top: size * 0.06,
              child: Container(
                width: size * 0.62,
                height: size * 0.12,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: RadialGradient(
                    center: const Alignment(-0.55, -0.30),
                    radius: 1.4,
                    colors: [
                      Colors.white.withValues(alpha: glass ? 0.42 : 0.34),
                      Colors.white.withValues(alpha: glass ? 0.10 : 0.08),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _PremiumIconFeaturePainter(
                  icon: icon,
                  color: materialColor,
                  foreground: foreground,
                ),
              ),
            ),
            PremiumGlyph(
              icon: icon,
              color: iconColor,
              size: iconSize,
              luminous: !glass,
              accent: materialColor,
            ),
          ],
        ),
      ),
    );
  }
}

Color _premiumMedicalColor(Color color) {
  final hsl = HSLColor.fromColor(color);
  final hue = hsl.hue;
  final isBlue = hue >= 190 && hue <= 255;
  final isPurple = hue >= 255 && hue <= 310;
  final isRed = hue <= 18 || hue >= 342;
  final saturationScale = (isBlue || isPurple || isRed) ? 0.96 : 0.98;
  final lightnessShift = hsl.lightness < 0.48 ? 0.0 : -0.025;
  return hsl
      .withSaturation((hsl.saturation * saturationScale).clamp(0.0, 1.0))
      .withLightness((hsl.lightness + lightnessShift).clamp(0.0, 1.0))
      .toColor();
}

class _PremiumIconOpticsPainter extends CustomPainter {
  const _PremiumIconOpticsPainter({
    required this.color,
    required this.glass,
    required this.pulseGlow,
    required this.radius,
  });

  final Color color;
  final bool glass;
  final double pulseGlow;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.55),
      Radius.circular(math.max(1, radius - 0.5)),
    );

    final innerShadow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, size.shortestSide * 0.035)
      ..shader = LinearGradient(
        begin: Alignment.bottomRight,
        end: Alignment.topLeft,
        colors: [
          Color.lerp(
            color,
            Colors.black,
            0.34,
          )!.withValues(alpha: glass ? 0.24 : 0.32),
          Colors.transparent,
          Colors.white.withValues(alpha: glass ? 0.36 : 0.24),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(size.shortestSide * 0.018), innerShadow);

    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: glass ? 0.84 : 0.50),
          Color.lerp(color, Colors.white, 0.40)!.withValues(alpha: 0.20),
          Color.lerp(color, Colors.black, 0.28)!.withValues(alpha: 0.24),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(1.25), rim);

    final sweepPath = Path()
      ..moveTo(size.width * -0.05, size.height * 0.34)
      ..cubicTo(
        size.width * 0.24,
        size.height * 0.06,
        size.width * 0.60,
        size.height * 0.08,
        size.width * 1.05,
        size.height * -0.04,
      )
      ..lineTo(size.width * 1.05, size.height * 0.15)
      ..cubicTo(
        size.width * 0.62,
        size.height * 0.29,
        size.width * 0.24,
        size.height * 0.24,
        size.width * -0.05,
        size.height * 0.50,
      )
      ..close();
    final sweep = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: glass ? 0.28 : 0.18),
          Colors.white.withValues(alpha: 0),
        ],
      ).createShader(rect);
    canvas.drawPath(sweepPath, sweep);

    final caustic = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, size.shortestSide * 0.018)
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: glass ? 0.26 : 0.16);
    final causticPath = Path()
      ..moveTo(size.width * 0.18, size.height * 0.70)
      ..quadraticBezierTo(
        size.width * 0.48,
        size.height * 0.58,
        size.width * 0.78,
        size.height * 0.68,
      );
    canvas.drawPath(causticPath, caustic);

    final glow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.58, 0.62),
        radius: 0.54,
        colors: [
          Colors.white.withValues(alpha: 0.16 + pulseGlow * 0.08),
          Color.lerp(color, Colors.white, 0.30)!.withValues(alpha: 0.05),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, glow);

    final texture = Paint()
      ..color = Colors.white.withValues(alpha: glass ? 0.055 : 0.035);
    canvas.drawCircle(
      Offset(size.width * 0.28, size.height * 0.27),
      math.max(0.45, size.shortestSide * 0.014),
      texture,
    );
    canvas.drawCircle(
      Offset(size.width * 0.67, size.height * 0.38),
      math.max(0.35, size.shortestSide * 0.010),
      texture,
    );
  }

  @override
  bool shouldRepaint(covariant _PremiumIconOpticsPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.glass != glass ||
      oldDelegate.pulseGlow != pulseGlow ||
      oldDelegate.radius != radius;
}

class _PremiumIconFeaturePainter extends CustomPainter {
  const _PremiumIconFeaturePainter({
    required this.icon,
    required this.color,
    required this.foreground,
  });

  final IconData icon;
  final Color color;
  final Color? foreground;

  @override
  void paint(Canvas canvas, Size size) {
    if (icon == Icons.badge_rounded) {
      _paintEmergencyBadge(canvas, size);
    } else if (icon == Icons.picture_as_pdf_rounded) {
      _paintPdfDocument(canvas, size);
    } else if (icon == Icons.bloodtype_rounded ||
        icon == Icons.water_drop_rounded) {
      _paintBloodGlow(canvas, size);
    }
  }

  void _paintEmergencyBadge(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
      center: Offset(size.width * 0.50, size.height * 0.52),
      width: size.width * 0.58,
      height: size.height * 0.46,
    );
    final body = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.shortestSide * 0.10),
    );
    final handle = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * 0.50, size.height * 0.32),
        width: size.width * 0.28,
        height: size.height * 0.16,
      ),
      Radius.circular(size.shortestSide * 0.06),
    );
    final metal = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, size.shortestSide * 0.026)
      ..shader = LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0.42),
          Color.lerp(color, Colors.black, 0.30)!.withValues(alpha: 0.16),
        ],
      ).createShader(rect);
    canvas.drawRRect(handle, metal);
    canvas.drawRRect(body, metal);

    final cross = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1, size.shortestSide * 0.035)
      ..color = Colors.white.withValues(
        alpha: foreground == null ? 0.24 : 0.32,
      );
    canvas.drawLine(
      Offset(size.width * 0.50, size.height * 0.43),
      Offset(size.width * 0.50, size.height * 0.61),
      cross,
    );
    canvas.drawLine(
      Offset(size.width * 0.41, size.height * 0.52),
      Offset(size.width * 0.59, size.height * 0.52),
      cross,
    );
  }

  void _paintPdfDocument(Canvas canvas, Size size) {
    final doc = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.31,
        size.height * 0.23,
        size.width * 0.38,
        size.height * 0.52,
      ),
      Radius.circular(size.shortestSide * 0.045),
    );
    final page = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, size.shortestSide * 0.020)
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.42),
          Color.lerp(color, Colors.black, 0.24)!.withValues(alpha: 0.18),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(doc, page);

    final fold = Path()
      ..moveTo(size.width * 0.59, size.height * 0.23)
      ..lineTo(size.width * 0.69, size.height * 0.34)
      ..lineTo(size.width * 0.58, size.height * 0.34)
      ..close();
    final foldPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0.40),
          Color.lerp(color, Colors.white, 0.35)!.withValues(alpha: 0.10),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(fold, foldPaint);

    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(0.7, size.shortestSide * 0.014)
      ..color = Colors.white.withValues(alpha: 0.22);
    canvas.drawLine(
      Offset(size.width * 0.38, size.height * 0.55),
      Offset(size.width * 0.62, size.height * 0.55),
      line,
    );
    canvas.drawLine(
      Offset(size.width * 0.38, size.height * 0.62),
      Offset(size.width * 0.57, size.height * 0.62),
      line,
    );
  }

  void _paintBloodGlow(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final glow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, 0.18),
        radius: 0.42,
        colors: [
          Colors.white.withValues(alpha: 0.34),
          Color.lerp(color, Colors.white, 0.34)!.withValues(alpha: 0.16),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawCircle(
      Offset(size.width * 0.50, size.height * 0.50),
      size.shortestSide * 0.30,
      glow,
    );

    final innerDrop = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, size.shortestSide * 0.018)
      ..color = Colors.white.withValues(alpha: 0.22);
    final path = Path()
      ..moveTo(size.width * 0.50, size.height * 0.28)
      ..cubicTo(
        size.width * 0.35,
        size.height * 0.47,
        size.width * 0.34,
        size.height * 0.64,
        size.width * 0.50,
        size.height * 0.72,
      )
      ..cubicTo(
        size.width * 0.66,
        size.height * 0.64,
        size.width * 0.65,
        size.height * 0.47,
        size.width * 0.50,
        size.height * 0.28,
      );
    canvas.drawPath(path, innerDrop);
  }

  @override
  bool shouldRepaint(covariant _PremiumIconFeaturePainter oldDelegate) =>
      oldDelegate.icon != icon ||
      oldDelegate.color != color ||
      oldDelegate.foreground != foreground;
}

class PremiumGlyph extends StatelessWidget {
  const PremiumGlyph({
    super.key,
    required this.icon,
    required this.color,
    required this.size,
    this.luminous = false,
    this.accent,
  });

  final IconData icon;
  final Color color;
  final double size;
  final bool luminous;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final accentColor = accent ?? color;
    if (luminous) {
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.translate(
              offset: Offset(size * 0.03, size * 0.05),
              child: Icon(
                icon,
                color: Colors.black.withValues(alpha: 0.16),
                size: size,
              ),
            ),
            Icon(icon, color: color, size: size),
          ],
        ),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(size * 0.035, size * 0.045),
            child: Icon(
              icon,
              color: Color.lerp(
                accentColor,
                Colors.black,
                0.45,
              )!.withValues(alpha: 0.18),
              size: size,
            ),
          ),
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: const [0, 0.45, 1],
              colors: [
                color,
                Color.lerp(color, Colors.black, 0.12)!,
                Color.lerp(color, Colors.black, 0.24)!,
              ],
            ).createShader(bounds),
            child: Icon(icon, color: color, size: size),
          ),
        ],
      ),
    );
  }
}

/// Refined in-app brand mark: solid emerald disc, sharp white medical
/// cross, and a subtle ECG pulse line. Vector-rendered for crisp
/// scaling and a clean, clinical, premium feel.
class PremiumBrandMark extends StatelessWidget {
  const PremiumBrandMark({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _BrandMarkPainter()),
  );
}

class _BrandMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final discPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.28, -0.36),
        radius: 0.95,
        colors: [AppColors.emerald, AppColors.brand],
      ).createShader(rect);
    canvas.drawCircle(center, radius, discPaint);

    final crossLength = radius * 1.06;
    final crossBar = radius * 0.40;
    final crossRadius = crossBar * 0.22;
    final crossPaint = Paint()..color = Colors.white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: crossLength, height: crossBar),
        Radius.circular(crossRadius),
      ),
      crossPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: crossBar, height: crossLength),
        Radius.circular(crossRadius),
      ),
      crossPaint,
    );

    final pulsePaint = Paint()
      ..color = AppColors.brandDeep
      ..strokeWidth = crossBar * 0.18
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final pulsePath = Path();
    final startX = center.dx - crossLength * 0.46;
    final endX = center.dx + crossLength * 0.46;
    final y = center.dy;
    final amp = crossBar * 0.78;

    pulsePath.moveTo(startX, y);
    pulsePath.lineTo(startX + crossLength * 0.18, y);
    pulsePath.lineTo(startX + crossLength * 0.30, y - amp * 0.50);
    pulsePath.lineTo(startX + crossLength * 0.42, y + amp * 0.50);
    pulsePath.lineTo(startX + crossLength * 0.54, y - amp * 0.90);
    pulsePath.lineTo(startX + crossLength * 0.66, y + amp * 0.30);
    pulsePath.lineTo(startX + crossLength * 0.78, y);
    pulsePath.lineTo(endX, y);
    canvas.drawPath(pulsePath, pulsePaint);
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) => false;
}

class PremiumAppear extends StatelessWidget {
  const PremiumAppear({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = const Offset(0, AppSpacing.md),
  });

  final Widget child;
  final Duration delay;
  final Offset offset;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.emphasized + delay,
      curve: AppMotion.spring,
      builder: (context, value, child) {
        final adjusted = delay == Duration.zero
            ? value
            : ((value *
                              (AppMotion.emphasized.inMilliseconds +
                                  delay.inMilliseconds) -
                          delay.inMilliseconds) /
                      AppMotion.emphasized.inMilliseconds)
                  .clamp(0.0, 1.0);
        return Opacity(
          opacity: adjusted,
          child: Transform.translate(
            offset: Offset(
              offset.dx * (1 - adjusted),
              offset.dy * (1 - adjusted),
            ),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class GradientHeader extends StatelessWidget {
  const GradientHeader({
    super.key,
    required this.title,
    this.kicker,
    this.leading,
    this.action,
    this.back,
    this.red = false,
    this.purple = false,
    this.compact = false,
    this.topPadding,
    this.bottomPadding,
    this.stats = const [],
  });

  final String title;
  final String? kicker;
  final Widget? leading;
  final Widget? action;
  final VoidCallback? back;
  final bool red;
  final bool purple;
  final bool compact;
  final double? topPadding;
  final double? bottomPadding;
  final List<Widget> stats;

  @override
  Widget build(BuildContext context) {
    final gradient = red
        ? AppGradients.headerRed
        : purple
        ? AppGradients.headerClinical
        : AppGradients.header;
    final colors = gradient.colors;
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.18),
            blurRadius: 34,
            spreadRadius: -16,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _HeaderOpticsPainter()),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              MediaQuery.paddingOf(context).top +
                  (topPadding ?? (compact ? AppSpacing.md : AppSpacing.lg)),
              AppSpacing.lg,
              bottomPadding ?? (compact ? AppSpacing.xl : AppSpacing.xxl),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (back != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: LiquidGlassPillButton(
                      onTap: back,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 8,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PremiumGlyph(
                            icon: Icons.arrow_back_rounded,
                            color: Colors.white,
                            size: 18,
                            luminous: true,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Back',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: AppSpacing.md),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (kicker != null)
                            Text(
                              kicker!,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.95),
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                letterSpacing: 0.1,
                                height: 1.2,
                              ),
                            ),
                          SizedBox(height: compact ? 2 : AppSpacing.xxs),
                          Text(
                            title,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: compact ? 29 : 32,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0,
                              height: 1.08,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ?action,
                  ],
                ),
                if (stats.isNotEmpty) ...[
                  SizedBox(height: compact ? AppSpacing.md : AppSpacing.lg),
                  Row(
                    children: [
                      for (var i = 0; i < stats.length; i++) ...[
                        Expanded(child: stats[i]),
                        if (i != stats.length - 1)
                          const SizedBox(width: AppSpacing.sm),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderOpticsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final beamPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: 0.08),
          Colors.white.withValues(alpha: 0),
        ],
      ).createShader(rect);
    final beam = Path()
      ..moveTo(size.width * -0.10, size.height * 0.15)
      ..cubicTo(
        size.width * 0.30,
        size.height * -0.08,
        size.width * 0.76,
        size.height * 0.04,
        size.width * 1.10,
        size.height * -0.14,
      )
      ..lineTo(size.width * 1.10, size.height * 0.10)
      ..cubicTo(
        size.width * 0.70,
        size.height * 0.30,
        size.width * 0.34,
        size.height * 0.18,
        size.width * -0.10,
        size.height * 0.40,
      )
      ..close();
    canvas.drawPath(beam, beamPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class StatChip extends StatelessWidget {
  const StatChip({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
  });
  final IconData icon;
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.md);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 18,
            spreadRadius: -4,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.22),
                  Colors.white.withValues(alpha: 0.08),
                ],
              ),
              borderRadius: radius,
            ),
            child: CustomPaint(
              foregroundPainter: LiquidGlassRimPainter(
                borderRadius: radius,
                strokeWidth: 1.1,
                topAlpha: 0.62,
                midAlpha: 0.24,
                bottomAlpha: 0.38,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.sm,
                  horizontal: AppSpacing.xs,
                ),
                child: Column(
                  children: [
                    PremiumGlyph(
                      icon: icon,
                      size: 16,
                      color: Colors.white,
                      luminous: true,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        value,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                          height: 1.05,
                        ),
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileInfoChip extends StatelessWidget {
  const ProfileInfoChip({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.color = AppColors.brand,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => LiquidGlassSurface(
    borderRadius: BorderRadius.circular(AppRadius.sm + 2),
    tint: color,
    topFillAlpha: 0.95,
    bottomFillAlpha: 0.89,
    topRimAlpha: 0.90,
    bottomRimAlpha: 0.45,
    sheenAlpha: 0.08,
    strokeWidth: 0.95,
    shadows: [
      BoxShadow(
        color: color.withValues(alpha: 0.08),
        blurRadius: 10,
        spreadRadius: -5,
        offset: const Offset(0, 4),
      ),
    ],
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.slate,
            fontWeight: FontWeight.w900,
            fontSize: 10.5,
            letterSpacing: 0.1,
          ),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Color.lerp(color, AppColors.textStrong, 0.30),
              fontWeight: FontWeight.w900,
              fontSize: 11,
            ),
          ),
        ),
      ],
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.xxs,
      AppSpacing.md,
      AppSpacing.xxs,
      AppSpacing.xs,
    ),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 14,
          decoration: BoxDecoration(
            color: AppColors.brand.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            text.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.slate,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ],
    ),
  );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color = AppColors.brand,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.md + 2);
    return SizedBox(
      width: double.infinity,
      child: _PressableScale(
        enabled: onPressed != null,
        onTap: onPressed,
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: onPressed == null
                  ? const [Color(0xFFCBD5E1), Color(0xFF94A3B8)]
                  : [
                      Color.lerp(color, Colors.white, 0.14) ?? color,
                      color,
                      Color.lerp(color, Colors.black, 0.12) ?? color,
                    ],
            ),
            borderRadius: radius,
            boxShadow: onPressed == null
                ? const []
                : AppShadows.colored(color, alpha: 0.24),
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: CustomPaint(
              foregroundPainter: LiquidGlassRimPainter(
                borderRadius: radius,
                strokeWidth: 1.05,
                topAlpha: onPressed == null ? 0.25 : 0.46,
                midAlpha: 0.16,
                bottomAlpha: 0.24,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: 22,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white.withValues(alpha: 0.24),
                              Colors.white.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 50,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (icon != null) ...[
                            PremiumGlyph(
                              icon: icon!,
                              color: Colors.white,
                              size: 18,
                              luminous: true,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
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

class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.premiumIcon = false,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final bool premiumIcon;
  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap == null
        ? null
        : () {
            AppHaptics.light();
            onTap!();
          },
    splashColor: color.withValues(alpha: 0.06),
    hoverColor: color.withValues(alpha: 0.04),
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xs,
    ),
    leading: PremiumIconSurface(
      icon: icon,
      color: color,
      size: 44,
      iconSize: premiumIcon ? 22 : 23,
      radius: 15,
    ),
    title: Text(
      title,
      style: TextStyle(
        fontWeight: FontWeight.w900,
        color: danger ? AppColors.red : AppColors.text,
        height: 1.12,
      ),
    ),
    subtitle: subtitle == null
        ? null
        : Text(
            subtitle!,
            style: const TextStyle(
              color: AppColors.slate,
              fontWeight: FontWeight.w700,
              height: 1.26,
            ),
          ),
    trailing:
        trailing ??
        (onTap == null
            ? null
            : const Icon(Icons.chevron_right, color: AppColors.muted)),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
    this.minHeight,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  final double? minHeight;
  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _EmptyStateIllustration(icon: icon, color: AppColors.brand),
        const SizedBox(height: AppSpacing.md),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 17,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.slate,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            height: 1.36,
          ),
        ),
        if (action != null) ...[const SizedBox(height: AppSpacing.md), action!],
      ],
    );
    return CustomCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xl,
      ),
      child: minHeight == null
          ? SizedBox(width: double.infinity, child: content)
          : ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: double.infinity,
                minHeight: minHeight!,
              ),
              child: Center(child: content),
            ),
    );
  }
}

class _EmptyStateIllustration extends StatefulWidget {
  const _EmptyStateIllustration({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  State<_EmptyStateIllustration> createState() =>
      _EmptyStateIllustrationState();
}

class _EmptyStateIllustrationState extends State<_EmptyStateIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: SizedBox(
      width: 118,
      height: 82,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _EmptyStateIllustrationPainter(widget.color),
            ),
          ),
          PremiumIconSurface(
            icon: widget.icon,
            color: widget.color,
            size: 58,
            iconSize: 27,
            radius: 19,
          ),
        ],
      ),
    ),
    builder: (context, child) {
      final float = math.sin(_controller.value * math.pi * 2);
      return Opacity(
        opacity: 0.94 + float.abs() * 0.06,
        child: Transform.translate(offset: Offset(0, -3 * float), child: child),
      );
    },
  );
}

class _EmptyStateIllustrationPainter extends CustomPainter {
  const _EmptyStateIllustrationPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          color.withValues(alpha: 0.10),
          AppColors.cyan.withValues(alpha: 0.08),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: size.center(Offset.zero),
          width: size.width * 0.86,
          height: size.height * 0.66,
        ),
        const Radius.circular(26),
      ),
      paint,
    );

    final linePaint = Paint()
      ..color = color.withValues(alpha: 0.18)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.12, size.height * 0.72),
      Offset(size.width * 0.36, size.height * 0.72),
      linePaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.64, size.height * 0.28),
      Offset(size.width * 0.88, size.height * 0.28),
      linePaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.20, size.height * 0.30),
      3.5,
      Paint()..color = AppColors.brandSoft.withValues(alpha: 0.72),
    );
    canvas.drawCircle(
      Offset(size.width * 0.80, size.height * 0.68),
      4.5,
      Paint()..color = AppColors.cyan.withValues(alpha: 0.16),
    );
  }

  @override
  bool shouldRepaint(covariant _EmptyStateIllustrationPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _PressableScale extends StatefulWidget {
  const _PressableScale({
    required this.child,
    required this.enabled,
    required this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
  });

  final Widget child;
  final bool enabled;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;

  @override
  State<_PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<_PressableScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || !widget.enabled) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.985 : 1,
      duration: AppMotion.fast,
      curve: AppMotion.standardCurve,
      child: Material(
        color: Colors.transparent,
        borderRadius: widget.borderRadius,
        child: InkWell(
          onTap: widget.enabled
              ? () {
                  AppHaptics.light();
                  widget.onTap?.call();
                }
              : null,
          onTapDown: (_) => _setPressed(true),
          onTapCancel: () => _setPressed(false),
          onTapUp: (_) => _setPressed(false),
          borderRadius: widget.borderRadius,
          splashColor: Colors.white.withValues(alpha: 0.10),
          highlightColor: Colors.white.withValues(alpha: 0.06),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Status-driven urgency tones for [RingProgress].
///
/// The ring color is the primary medical signal: caregivers should be
/// able to read the situation within one second from the color alone.
/// Premium lighting, depth, glow, metallic finish and flagship quality
/// all follow the status color — they never replace it.
enum RingTone {
  safe,
  attention,
  critical;

  /// Dominant status color of the ring.
  Color get mid {
    switch (this) {
      case RingTone.safe:
        return const Color(0xFF0F766E);
      case RingTone.attention:
        return const Color(0xFFD9A53A);
      case RingTone.critical:
        return const Color(0xFFE76F6F);
    }
  }

  /// Text color that always reads cleanly on the status-colored disc.
  /// White is the universal clinical choice — readable on teal, gold,
  /// and red surfaces alike.
  Color get textColor => Colors.white;
}

enum RingVisualStyle { progress, cycleTimeline }

/// Maps remaining days (or absence) to the appropriate [RingTone].
///
/// Rules:
/// - `null` (no data) → safe
/// - `<= 3` (including overdue) → critical
/// - `4..10` → attention
/// - `> 10` → safe
RingTone ringToneForDaysLeft(int? daysLeft) {
  if (daysLeft == null) return RingTone.safe;
  if (daysLeft <= 3) return RingTone.critical;
  if (daysLeft <= 10) return RingTone.attention;
  return RingTone.safe;
}

/// Status-driven ring palette. All premium effects are derived from
/// the four status tokens (light, mid, deep, track) so the medical
/// color is always the foundation.
class _RingPalette {
  const _RingPalette({
    required this.light,
    required this.mid,
    required this.deep,
    required this.track,
    required this.shadowAlpha,
    required this.underlayAlpha,
    required this.glowAlphaBase,
    required this.glowAlphaPulse,
    required this.progressGlowAlphaBase,
    required this.progressGlowAlphaPulse,
    required this.ambientBlur,
    required this.ambientStrokeMul,
    required this.markerBloomAlpha,
    required this.markerBloomPulse,
  });

  // ----- Status tokens (from spec) -----
  final Color light;
  final Color mid;
  final Color deep;
  final Color track;

  // ----- Premium quality tunables (lighting only, never color) -----
  final double shadowAlpha;
  final double underlayAlpha;
  final double glowAlphaBase;
  final double glowAlphaPulse;
  final double progressGlowAlphaBase;
  final double progressGlowAlphaPulse;
  final double ambientBlur;
  final double ambientStrokeMul;
  final double markerBloomAlpha;
  final double markerBloomPulse;

  // ----- Derived from status tokens (premium effects follow status) -----

  /// Shadow color = the status `deep` mixed toward black for grounding.
  Color get shadow => Color.lerp(deep, Colors.black, 0.22) ?? deep;

  /// Disc gradient: 3-stop wash from light to mid to deep.
  List<Color> get innerDiscStops => [light, mid, deep];
  List<double> get innerDiscStopPositions => const [0, 0.55, 1];

  /// Disc border uses the status `deep` so the ring's color family
  /// frames the disc.
  Color get innerBorder => deep;

  /// Ring fill sweep: metallic 5-stop using only status colors.
  /// Start and end sparkle in the light token, the arc grounds the deep.
  List<Color> get fillStops => [light, mid, deep, mid, light];
  List<double> get fillStopPositions => const [0, 0.22, 0.55, 0.85, 1];

  /// Track gutter uses the status `track` token, with subtle alpha sweep.
  List<Color> get trackStops => [track, track, track, track];

  /// Marker stack — all status colors, no arbitrary hues.
  Color get markerBloom => light;
  Color get markerCore => light;
  Color get markerBead => deep;

  /// Rim highlight uses the status `light` and `deep` for a metallic
  /// edge that stays inside the status color family.
  Color get rimLight => light;
  Color get rimDeep => deep;

  /// Sheen and caustic tints come from the status tokens.
  Color get sheenTint => light;
  Color get caustic => deep;
}

/// 🔴 Critical — soft medical red.
/// 0–3 days left: act now.
const _kCriticalPalette = _RingPalette(
  light: Color(0xFFFCA5A5),
  mid: Color(0xFFE76F6F),
  deep: Color(0xFF9B2C2C),
  track: Color(0xFFE7F5F2),
  shadowAlpha: 0.08,
  underlayAlpha: 1,
  glowAlphaBase: 0.18,
  glowAlphaPulse: 0,
  progressGlowAlphaBase: 0.18,
  progressGlowAlphaPulse: 0,
  ambientBlur: 10,
  ambientStrokeMul: 1.75,
  markerBloomAlpha: 0,
  markerBloomPulse: 0,
);

/// 🟠 Attention — warm amber/gold.
/// 4–10 days left: plan ahead.
const _kAttentionPalette = _RingPalette(
  light: Color(0xFFFCD34D),
  mid: Color(0xFFD9A53A),
  deep: Color(0xFF8C6A1E),
  track: Color(0xFFE7F5F2),
  shadowAlpha: 0.08,
  underlayAlpha: 1,
  glowAlphaBase: 0.15,
  glowAlphaPulse: 0,
  progressGlowAlphaBase: 0.15,
  progressGlowAlphaPulse: 0,
  ambientBlur: 10,
  ambientStrokeMul: 1.75,
  markerBloomAlpha: 0,
  markerBloomPulse: 0,
);

/// 🟢 Safe — teal/green.
/// 10+ days left: all good.
const _kSafePalette = _RingPalette(
  light: Color(0xFF34D399),
  mid: Color(0xFF10B981),
  deep: Color(0xFF0F766E),
  track: Color(0xFFE7F5F2),
  shadowAlpha: 0.08,
  underlayAlpha: 1,
  glowAlphaBase: 0.15,
  glowAlphaPulse: 0,
  progressGlowAlphaBase: 0.15,
  progressGlowAlphaPulse: 0,
  ambientBlur: 10,
  ambientStrokeMul: 1.75,
  markerBloomAlpha: 0,
  markerBloomPulse: 0,
);

_RingPalette _paletteFor(RingTone tone) {
  switch (tone) {
    case RingTone.safe:
      return _kSafePalette;
    case RingTone.attention:
      return _kAttentionPalette;
    case RingTone.critical:
      return _kCriticalPalette;
  }
}

class RingProgress extends StatefulWidget {
  const RingProgress({
    super.key,
    required this.percent,
    required this.child,
    this.size = 140,
    this.color = AppColors.brand,
    this.trackColor = const Color(0xFFD1FAE5),
    this.tone = RingTone.safe,
    this.visualStyle = RingVisualStyle.progress,
  });
  final double percent;
  final Widget child;
  final double size;
  final Color color;
  final Color trackColor;
  final RingTone tone;
  final RingVisualStyle visualStyle;

  @override
  State<RingProgress> createState() => _RingProgressState();
}

class _RingProgressState extends State<RingProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: AppMotion.pulse,
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _paletteFor(widget.tone);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, _) => TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: widget.percent.clamp(0, 100).toDouble()),
          duration: AppMotion.slow,
          curve: AppMotion.standardCurve,
          builder: (context, value, _) => SizedBox(
            width: widget.size,
            height: widget.size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: Size.square(widget.size),
                  painter: _RingPainter(
                    percent: value,
                    pulse: _pulseController.value,
                    palette: palette,
                    visualStyle: widget.visualStyle,
                  ),
                ),
                Container(
                  width: widget.size * 0.66,
                  height: widget.size * 0.66,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.visualStyle == RingVisualStyle.cycleTimeline
                        ? null
                        : Colors.white,
                    gradient:
                        widget.visualStyle == RingVisualStyle.cycleTimeline
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Colors.white.withValues(alpha: 0.96),
                              const Color(0xFFF6FFFC),
                              const Color(0xFFEAF8F5),
                            ],
                            stops: const [0, 0.56, 1],
                          )
                        : null,
                    border: Border.all(
                      color: widget.visualStyle == RingVisualStyle.cycleTimeline
                          ? Colors.white.withValues(alpha: 0.86)
                          : Colors.white,
                      width: widget.visualStyle == RingVisualStyle.cycleTimeline
                          ? 1.2
                          : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color:
                            widget.visualStyle == RingVisualStyle.cycleTimeline
                            ? const Color(0xFF0F766E).withValues(alpha: 0.13)
                            : const Color(0xFF0F172A).withValues(alpha: 0.04),
                        blurRadius:
                            widget.visualStyle == RingVisualStyle.cycleTimeline
                            ? 18
                            : 10,
                        spreadRadius:
                            widget.visualStyle == RingVisualStyle.cycleTimeline
                            ? -10
                            : -8,
                        offset:
                            widget.visualStyle == RingVisualStyle.cycleTimeline
                            ? const Offset(0, 9)
                            : const Offset(0, 5),
                      ),
                      if (widget.visualStyle == RingVisualStyle.cycleTimeline)
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.88),
                          blurRadius: 2,
                          offset: const Offset(-1, -1),
                        ),
                    ],
                  ),
                  child: widget.visualStyle == RingVisualStyle.cycleTimeline
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              center: const Alignment(-0.34, -0.42),
                              radius: 0.84,
                              colors: [
                                Colors.white.withValues(alpha: 0.72),
                                Colors.white.withValues(alpha: 0.04),
                              ],
                              stops: const [0, 1],
                            ),
                          ),
                        )
                      : null,
                ),
                if (widget.visualStyle == RingVisualStyle.cycleTimeline)
                  Positioned(
                    top: widget.size * 0.23,
                    left: widget.size * 0.33,
                    child: Container(
                      width: widget.size * 0.24,
                      height: 2,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: Colors.white.withValues(alpha: 0.86),
                      ),
                    ),
                  ),
                widget.child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.percent,
    required this.pulse,
    required this.palette,
    required this.visualStyle,
  });

  final double percent;
  final double pulse;
  final _RingPalette palette;
  final RingVisualStyle visualStyle;

  @override
  void paint(Canvas canvas, Size size) {
    if (visualStyle == RingVisualStyle.cycleTimeline) {
      _paintCycleTimeline(canvas, size);
      return;
    }

    final stroke = size.width * (12 / 140);
    final progress = (percent / 100).clamp(0.0, 1.0);
    final rect =
        Offset(stroke * 1.15, stroke * 1.15) &
        Size(size.width - stroke * 2.30, size.height - stroke * 2.30);
    final center = size.center(Offset.zero);
    final innerRadius = rect.width / 2 - stroke / 2;

    final bottomShadow = Paint()
      ..color = const Color(0xFF0F172A).withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);

    final progressGlow = Paint()
      ..color = palette.mid.withValues(alpha: palette.progressGlowAlphaBase)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 1.52
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    final track = Paint()
      ..color = const Color(0xFFE7F5F2)
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final fill = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: palette.fillStops.take(3).toList(),
        stops: const [0, 0.52, 1],
      ).createShader(rect)
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final innerWhiteRing = Paint()
      ..color = Colors.white
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    final arcHighlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..strokeWidth = math.max(1.4, stroke * 0.18)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      rect.shift(const Offset(0, 5)),
      -math.pi / 2,
      math.pi * 2,
      false,
      bottomShadow,
    );
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2, false, track);
    canvas.drawCircle(center, innerRadius, innerWhiteRing);

    if (progress <= 0) return;
    final sweep = progress >= 0.995
        ? math.pi * 2
        : (math.pi * 2 * progress).clamp(0.0, math.pi * 2 - 0.018);

    canvas.drawArc(rect, -math.pi / 2, sweep, false, progressGlow);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, fill);
    canvas.drawArc(
      rect.deflate(stroke * 0.22),
      -math.pi / 2,
      math.min(sweep, math.pi * 0.34),
      false,
      arcHighlight,
    );
  }

  void _paintCycleTimeline(Canvas canvas, Size size) {
    final stroke = size.width * (10 / 140);
    final rect =
        Offset(stroke * 1.55, stroke * 1.55) &
        Size(size.width - stroke * 3.10, size.height - stroke * 3.10);
    final center = size.center(Offset.zero);
    final radius = rect.width / 2;
    const full = math.pi * 2;

    final castShadow = Paint()
      ..color = const Color(0xFF0F172A).withValues(alpha: 0.075)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 1.32
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
    canvas.drawArc(
      rect.shift(const Offset(0, 5)),
      -math.pi / 2,
      full,
      false,
      castShadow,
    );

    final outerBreath = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [
          const Color(0xFFCCFBF1).withValues(alpha: 0.18),
          const Color(0xFF0F766E).withValues(alpha: 0.18),
          const Color(0xFFE6FFFA).withValues(alpha: 0.46),
          const Color(0xFF14B8A6).withValues(alpha: 0.16),
          const Color(0xFFCCFBF1).withValues(alpha: 0.18),
        ],
        stops: const [0, 0.26, 0.50, 0.78, 1],
        transform: GradientRotation(pulse * full),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 1.86
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawArc(
      rect.inflate(stroke * 0.18),
      -math.pi / 2,
      full,
      false,
      outerBreath,
    );

    final basePath = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: const [
          Color(0xFFE7F8F4),
          Color(0xFFCDEFE8),
          Color(0xFFB9E4DC),
          Color(0xFFE9FAF6),
        ],
        stops: const [0, 0.38, 0.72, 1],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, full, false, basePath);

    final innerPath = Paint()
      ..color = Colors.white.withValues(alpha: 0.68)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, stroke * 0.20)
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect.deflate(stroke * 0.32),
      -math.pi / 2,
      full,
      false,
      innerPath,
    );

    final flowStart = -math.pi / 2 + pulse * full;
    final flow = Paint()
      ..shader = SweepGradient(
        startAngle: flowStart - 0.34,
        endAngle: flowStart + 0.82,
        colors: [
          Colors.white.withValues(alpha: 0.0),
          const Color(0xFFFFFFFF).withValues(alpha: 0.88),
          const Color(0xFF5EEAD4).withValues(alpha: 0.48),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0, 0.30, 0.62, 1],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 0.54
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect.deflate(stroke * 0.03),
      flowStart - 0.34,
      1.16,
      false,
      flow,
    );

    final tickPaint = Paint()
      ..color = const Color(0xFF0F766E).withValues(alpha: 0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.3, stroke * 0.16)
      ..strokeCap = StrokeCap.round;
    final tickHighlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.84)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.1, stroke * 0.13)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final angle = -math.pi / 2 + i * full / 8;
      final outer = Offset(
        center.dx + math.cos(angle) * (radius + stroke * 0.07),
        center.dy + math.sin(angle) * (radius + stroke * 0.07),
      );
      final inner = Offset(
        center.dx + math.cos(angle) * (radius - stroke * 0.66),
        center.dy + math.sin(angle) * (radius - stroke * 0.66),
      );
      canvas.drawLine(inner, outer, tickPaint);
      if (i == 0 || i == 2 || i == 5) {
        final highlightInner = Offset(
          center.dx + math.cos(angle) * (radius - stroke * 0.44),
          center.dy + math.sin(angle) * (radius - stroke * 0.44),
        );
        canvas.drawLine(highlightInner, outer, tickHighlight);
      }
    }

    final rimLight = Paint()
      ..color = Colors.white.withValues(alpha: 0.58)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, stroke * 0.12)
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect.inflate(stroke * 0.50),
      -math.pi * 0.83,
      math.pi * 0.72,
      false,
      rimLight,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.percent != percent ||
      oldDelegate.pulse != pulse ||
      oldDelegate.palette != palette ||
      oldDelegate.visualStyle != visualStyle;
}

class AppLoadingState extends StatelessWidget {
  const AppLoadingState({
    super.key,
    this.label = 'Loading care data',
    this.color = AppColors.brand,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      liveRegion: true,
      child: Center(
        child: CustomCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.10),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ScreenShell extends StatelessWidget {
  const ScreenShell({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.topOverlap = -14,
    this.bottomClearance = 20,
  });
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final double topOverlap;
  final double bottomClearance;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Transform.translate(
      offset: Offset(0, topOverlap),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...children,
            SizedBox(height: bottomInset + bottomClearance),
          ],
        ),
      ),
    );
  }
}
