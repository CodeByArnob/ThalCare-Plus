import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/providers/medicine_provider.dart';
import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/time_format.dart';
import '../../core/utils/medicine_schedule.dart';
import '../../shared/models/app_models.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/patient_avatar.dart';
import '../emergency/emergency_screen.dart';
import '../transfusion/widgets/schedule_edit_sheet.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onTab});
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<MedicineProvider>();
    final settings = data.settings;
    final name = settings.patientName.isEmpty
        ? 'Patient'
        : settings.patientName;
    final last = data.transfusions.firstOrNull;
    final prediction = data.cyclePrediction;
    final dayCount = last == null ? null : daysSince(last.date);
    // Threshold/interval used for label and window math prefers the
    // user-defined cycle, then the AI's learned interval, then the
    // settings fallback. The user-defined next-expected date is the
    // single source of truth for the date itself.
    final threshold =
        settings.userCycleIntervalDays ??
        prediction?.learnedIntervalDays ??
        settings.transfusionThreshold;
    final nextExpected = data.nextExpectedDate;
    final nextSource = data.nextExpectedSource;
    final daysLeft = data.nextExpectedDaysLeft;
    final pct =
        data.nextExpectedPercent ??
        (dayCount == null
            ? 0.0
            : (dayCount / threshold * 100).clamp(0, 100).toDouble());
    final transfusionTone = _TransfusionTone.from(
      percent: pct,
      daysLeft: daysLeft,
      threshold: threshold,
      urgency: nextSource == NextExpectedSource.userSchedule
          ? null
          : prediction?.urgency,
    );
    final ringTone = ringToneForDaysLeft(daysLeft);
    final enabledMeds = data.medicines.where((m) => m.enabled).toList();
    final latestLab = data.labs.firstOrNull;
    final summary = data.dashboardSummary;
    final greeting = _dynamicGreeting();

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.94, end: 1),
        duration: const Duration(milliseconds: 620),
        curve: Curves.easeOutBack,
        builder: (context, value, child) => Transform.scale(
          scale: value,
          alignment: Alignment.bottomRight,
          child: child,
        ),
        child: Padding(
          padding: EdgeInsets.only(
            bottom: math.max(
              4.0,
              MediaQuery.paddingOf(context).bottom -
                  MediaQuery.viewPaddingOf(context).bottom,
            ),
            right: 2,
          ),
          child: Container(
            key: const Key('home_quick_action_fab'),
            height: 54,
            width: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              boxShadow: [
                BoxShadow(
                  color: AppColors.brandDeep.withValues(alpha: 0.28),
                  blurRadius: 28,
                  spreadRadius: -6,
                  offset: const Offset(0, 14),
                ),
                BoxShadow(
                  color: AppColors.teal.withValues(alpha: 0.24),
                  blurRadius: 16,
                  spreadRadius: -8,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: AppColors.brand.withValues(alpha: 0.24),
                      width: 1.0,
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0.98),
                        const Color(0xFFE9F8F0).withValues(alpha: 0.95),
                        const Color(0xFFD6F1E4).withValues(alpha: 0.93),
                      ],
                      stops: const [0, 0.55, 1],
                    ),
                  ),
                  child: CustomPaint(
                    foregroundPainter: const LiquidGlassRimPainter(
                      borderRadius: BorderRadius.all(
                        Radius.circular(AppRadius.pill),
                      ),
                      strokeWidth: 1.25,
                      topAlpha: 0.96,
                      midAlpha: 0.44,
                      bottomAlpha: 0.66,
                      tint: AppColors.mint,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          AppHaptics.light();
                          _showQuickActionSheet(context, onTab);
                        },
                        splashColor: AppColors.brand.withValues(alpha: 0.18),
                        highlightColor: AppColors.brand.withValues(alpha: 0.08),
                        child: Center(
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      AppColors.teal.withValues(alpha: 0.96),
                                      AppColors.brandDeep.withValues(
                                        alpha: 0.94,
                                      ),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.brandDeep.withValues(
                                        alpha: 0.30,
                                      ),
                                      blurRadius: 8,
                                      spreadRadius: -2,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                              ),
                              const PremiumGlyph(
                                icon: Icons.add_rounded,
                                color: Colors.white,
                                size: 28,
                                luminous: true,
                              ),
                            ],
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
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + 80,
        ),
        children: [
          _HomeHeader(greeting: greeting, onNotifications: () => onTab(4)),
          Transform.translate(
            offset: const Offset(0, -18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: PremiumAppear(
                    child: _PatientProfileCard(
                      name: name,
                      settings: settings,
                      onProfile: () {
                        AppHaptics.selection();
                        onTab(4);
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (data.baby != null) ...[
                        const SizedBox(height: 12),
                        PremiumAppear(
                          delay: const Duration(milliseconds: 50),
                          child: _BabySummary(baby: data.baby!),
                        ),
                      ],
                      const SizedBox(height: 14),
                      PremiumAppear(
                        delay: const Duration(milliseconds: 80),
                        child: _SmartDashboard(summary: summary),
                      ),
                      const SizedBox(height: 14),
                      PremiumAppear(
                        delay: const Duration(milliseconds: 120),
                        child: CustomCard(
                          padding: EdgeInsets.zero,
                          child: Stack(
                            children: [
                              const Positioned.fill(
                                child: _TransfusionCardBackdrop(),
                              ),
                              Positioned(
                                left: 0,
                                top: 0,
                                right: 0,
                                child: Container(
                                  height: 2,
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        AppColors.teal,
                                        AppColors.brand,
                                        AppColors.emerald,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: AppSpacing.card,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        const PremiumIconSurface(
                                          icon: Icons.water_drop_rounded,
                                          color: AppColors.teal,
                                          size: 34,
                                          iconSize: 18,
                                          radius: 12,
                                        ),
                                        const SizedBox(width: 8),
                                        const Expanded(
                                          child: Text(
                                            'Transfusion Status',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 18,
                                              color: AppColors.text,
                                            ),
                                          ),
                                        ),
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 7,
                                            ),
                                            backgroundColor: AppColors.brand
                                                .withValues(alpha: 0.08),
                                            foregroundColor:
                                                AppColors.brandDeep,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                          onPressed: () {
                                            AppHaptics.selection();
                                            onTab(1);
                                          },
                                          icon: const Icon(
                                            Icons.history_rounded,
                                            size: 16,
                                          ),
                                          label: const Text(
                                            'View History',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    if (last == null)
                                      EmptyInline(
                                        icon: Icons.calendar_month_rounded,
                                        title: 'No transfusion recorded yet',
                                        subtitle:
                                            'Log your first transfusion to start tracking your cycle',
                                        button: 'Log First Transfusion',
                                        onTap: () => onTab(1),
                                      )
                                    else
                                      Row(
                                        children: [
                                          Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              const Positioned.fill(
                                                child: _RingFocusGlow(),
                                              ),
                                              RingProgress(
                                                percent: pct,
                                                size: 152,
                                                color: transfusionTone.color,
                                                trackColor:
                                                    transfusionTone.trackColor,
                                                tone: ringTone,
                                                visualStyle: RingVisualStyle
                                                    .cycleTimeline,
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      dayCount?.toString() ??
                                                          'N/A',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        fontSize: 32,
                                                        height: 0.95,
                                                        color: const Color(
                                                          0xFF0F172A,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 5),
                                                    const Text(
                                                      'Days Ago',
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: 0,
                                                        height: 1,
                                                        color: Color(
                                                          0xFF0F766E,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(width: 22),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                _TransfusionGlassPanel(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      const Text(
                                                        'LAST TRANSFUSION',
                                                        style: TextStyle(
                                                          color:
                                                              AppColors.muted,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          fontSize: 11,
                                                          letterSpacing: 0,
                                                        ),
                                                      ),
                                                      Text(
                                                        DateFormat.yMMMd()
                                                            .format(last.date),
                                                        style: const TextStyle(
                                                          fontSize: 20,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          color: AppColors
                                                              .textStrong,
                                                        ),
                                                      ),
                                                      Text(
                                                        '$dayCount days ago',
                                                        style: TextStyle(
                                                          color: transfusionTone
                                                              .color,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontSize: 13,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (nextExpected != null)
                                                  _TransfusionGlassPanel(
                                                    child: InkWell(
                                                      onTap: () async {
                                                        AppHaptics.selection();
                                                        await showScheduleEditSheet(
                                                          context,
                                                          initialDate: data
                                                              .settings
                                                              .userNextExpectedDate,
                                                          initialCycle: data
                                                              .settings
                                                              .userCycleIntervalDays,
                                                          title:
                                                              'Edit Schedule',
                                                        );
                                                      },
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 4,
                                                              vertical: 2,
                                                            ),
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Text(
                                                              'Next ${DateFormat.MMMd().format(nextExpected)}',
                                                              style: const TextStyle(
                                                                color: AppColors
                                                                    .muted,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                fontSize: 12,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              width: 4,
                                                            ),
                                                            Icon(
                                                              Icons
                                                                  .edit_calendar_rounded,
                                                              size: 13,
                                                              color: AppColors
                                                                  .brandDeep
                                                                  .withValues(
                                                                    alpha: 0.7,
                                                                  ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                const SizedBox(height: 8),
                                                _TransfusionGlassPanel(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      _TransfusionStatusPill(
                                                        tone: transfusionTone,
                                                      ),
                                                      const SizedBox(height: 6),
                                                      _QuickTransfusionLog(
                                                        last: last,
                                                        settings: settings,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (latestLab != null) ...[
                        const SectionTitle('Latest Metrics'),
                        Row(
                          children: [
                            Expanded(
                              child: _MiniMetric(
                                label: 'Hemoglobin',
                                value: latestLab.hemoglobin.toStringAsFixed(1),
                                unit: 'g/dL',
                                icon: Icons.favorite_rounded,
                                color: AppColors.brand,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _MiniMetric(
                                label: 'Ferritin',
                                value:
                                    latestLab.ferritin?.toStringAsFixed(0) ??
                                    'N/A',
                                unit: 'ng/mL',
                                icon: Icons.science_rounded,
                                color: AppColors.orange,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      CustomCard(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 6,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _Quick(
                                icon: Icons.medication_rounded,
                                label: 'Add\nMedicine',
                                color: AppColors.brand,
                                onTap: () => onTab(2),
                              ),
                            ),
                            Expanded(
                              child: _Quick(
                                icon: Icons.water_drop_rounded,
                                label: 'Log\nTransfusion',
                                color: AppColors.blue,
                                onTap: () => onTab(1),
                              ),
                            ),
                            Expanded(
                              child: _Quick(
                                icon: Icons.bar_chart_rounded,
                                label: 'Add\nReport',
                                color: AppColors.brand,
                                onTap: () => onTab(3),
                              ),
                            ),
                            Expanded(
                              child: _Quick(
                                icon: Icons.badge_rounded,
                                label: 'Emergency\nCard',
                                color: AppColors.red,
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const EmergencyScreen(),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SectionTitle("Today's Medicine"),
                      if (enabledMeds.isEmpty)
                        EmptyState(
                          icon: Icons.medication_rounded,
                          title: 'No medicines added',
                          subtitle:
                              'Add your daily medications to track and get daily reminders',
                          action: PrimaryButton(
                            label: 'Add Medicine',
                            icon: Icons.add,
                            onPressed: () => onTab(2),
                          ),
                        )
                      else
                        ...enabledMeds.map(
                          (m) =>
                              _TodayMed(medicine: m, status: data.doseStatus),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.greeting, required this.onNotifications});

  final String greeting;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        18,
        MediaQuery.paddingOf(context).top + 6,
        18,
        18,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF064E3B), Color(0xFF0F766E), Color(0xFF059669)],
          stops: [0, 0.52, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandDeep.withValues(alpha: 0.16),
            blurRadius: 28,
            spreadRadius: -18,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: -28,
            right: -18,
            width: 150,
            height: 86,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.16),
                    AppColors.cyan.withValues(alpha: 0.05),
                    Colors.white.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 48,
            right: 58,
            bottom: -10,
            height: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0),
                    Colors.white.withValues(alpha: 0.42),
                    Colors.white.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Semantics(
                label: 'ThalCare+ app logo',
                image: true,
                child: const PremiumBrandMark(size: 42),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      greeting,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'ThalCare+',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0,
                        height: 1.04,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              LiquidGlassPillButton(
                onTap: onNotifications,
                semanticLabel: 'Notifications',
                borderRadius: BorderRadius.circular(16),
                padding: EdgeInsets.zero,
                child: const SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: PremiumGlyph(
                      icon: Icons.notifications_rounded,
                      color: Colors.white,
                      size: 21,
                      luminous: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PatientProfileCard extends StatelessWidget {
  const _PatientProfileCard({
    required this.name,
    required this.settings,
    required this.onProfile,
  });

  final String name;
  final AppSettings settings;
  final VoidCallback onProfile;

  static const _radius = 26.0;
  static const _topRadius = 14.0;

  static BorderRadius get _cardRadius => const BorderRadius.only(
    topLeft: Radius.circular(_topRadius),
    topRight: Radius.circular(_topRadius),
    bottomLeft: Radius.circular(_radius),
    bottomRight: Radius.circular(_radius),
  );

  @override
  Widget build(BuildContext context) {
    final bloodType = settings.bloodType.isEmpty ? 'Unset' : settings.bloodType;
    final age = _patientAgeLabel(settings.dateOfBirth);
    final diagnosis = settings.condition.isEmpty
        ? 'Beta Major'
        : settings.condition;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: _cardRadius,
        border: Border.all(
          color: AppColors.border.withValues(alpha: 0.92),
          width: 0.95,
        ),
        boxShadow: AppShadows.level2For(Theme.of(context).brightness),
      ),
      child: ClipRRect(
        borderRadius: _cardRadius,
        child: CustomPaint(
          foregroundPainter: LiquidGlassRimPainter(
            borderRadius: _cardRadius,
            strokeWidth: 1.05,
            topAlpha: 0.88,
            midAlpha: 0.28,
            bottomAlpha: 0.45,
            tint: AppColors.mint,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: _PatientProfileCardBackdrop(borderRadius: _cardRadius),
              ),
              Positioned(
                left: 0,
                top: 0,
                right: 0,
                child: Container(
                  height: 2,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.teal,
                        AppColors.brand,
                        AppColors.emerald,
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 10, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: -10,
                          top: -6,
                          right: -10,
                          bottom: -6,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    AppColors.mint.withValues(alpha: 0.22),
                                    AppColors.brandSoft.withValues(alpha: 0.10),
                                    Colors.transparent,
                                  ],
                                  stops: const [0, 0.42, 1],
                                ),
                              ),
                            ),
                          ),
                        ),
                        PatientAvatar(
                          gender: settings.gender,
                          dateOfBirth: settings.dateOfBirth,
                          customPhotoPath: settings.patientPhotoPath,
                          onEdit: onProfile,
                        ),
                      ],
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 21,
                                    height: 1.04,
                                    color: AppColors.textStrong,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              LiquidGlassPillButton(
                                onTap: onProfile,
                                darkSurface: false,
                                semanticLabel: 'Edit profile',
                                padding: EdgeInsets.zero,
                                child: const SizedBox(
                                  width: 32,
                                  height: 28,
                                  child: Center(
                                    child: Icon(
                                      Icons.edit_rounded,
                                      color: AppColors.brandDeep,
                                      size: 15,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Container(
                                width: 4,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: AppColors.brand.withValues(
                                    alpha: 0.72,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Expanded(
                                child: Text(
                                  'Clinical profile',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.slate,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                    height: 1.1,
                                    letterSpacing: 0.15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _MedicalProfileChip(
                                icon: Icons.bloodtype_rounded,
                                label: 'Blood',
                                value: bloodType,
                                color: AppColors.red,
                              ),
                              _MedicalProfileChip(
                                icon: Icons.cake_rounded,
                                label: 'Age',
                                value: age,
                                color: AppColors.blue,
                              ),
                              _MedicalProfileChip(
                                icon: Icons.medical_information_rounded,
                                label: 'Dx',
                                value: diagnosis,
                                color: AppColors.teal,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PatientProfileCardBackdrop extends StatelessWidget {
  const _PatientProfileCardBackdrop({required this.borderRadius});

  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.99),
          const Color(0xFFFCFFFE).withValues(alpha: 0.97),
          const Color(0xFFF5FCF8).withValues(alpha: 0.95),
        ],
        stops: const [0, 0.54, 1],
      ),
      borderRadius: borderRadius,
    ),
    child: CustomPaint(painter: _PatientProfileCardBackdropPainter()),
  );
}

class _PatientProfileCardBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final avatarCenter = Offset(49, size.height * 0.50);
    final avatarGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.mint.withValues(alpha: 0.14),
          AppColors.brandSoft.withValues(alpha: 0.06),
          Colors.transparent,
        ],
        stops: const [0, 0.54, 1],
      ).createShader(Rect.fromCircle(center: avatarCenter, radius: 74));
    canvas.drawCircle(avatarCenter, 74, avatarGlow);

    final divide = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.transparent,
          AppColors.teal.withValues(alpha: 0.08),
          Colors.transparent,
        ],
        stops: const [0, 0.48, 1],
      ).createShader(Rect.fromLTWH(92, 12, 1, size.height - 24));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(92, 14, 1, size.height - 28),
        const Radius.circular(999),
      ),
      divide,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MedicalProfileChip extends StatelessWidget {
  const _MedicalProfileChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 172),
    child: LiquidGlassSurface(
      borderRadius: BorderRadius.circular(999),
      tint: color,
      topFillAlpha: 0.96,
      bottomFillAlpha: 0.90,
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.slate,
              fontWeight: FontWeight.w900,
              fontSize: 10,
              height: 1,
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Color.lerp(color, AppColors.textStrong, 0.34),
                fontWeight: FontWeight.w900,
                fontSize: 11,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class EmptyInline extends StatelessWidget {
  const EmptyInline({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.button,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final String button;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Icon(icon, size: 42, color: AppColors.brand.withValues(alpha: 0.48)),
      const SizedBox(height: 10),
      Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w900,
          color: AppColors.textStrong,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        subtitle,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: AppColors.slate,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(
        width: 230,
        child: PrimaryButton(label: button, onPressed: onTap),
      ),
    ],
  );
}

class _TransfusionCardBackdrop extends StatelessWidget {
  const _TransfusionCardBackdrop();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFCFFFFFF), Color(0xFFFAFEFC), Color(0xFFF5FCF8)],
        stops: [0, 0.54, 1],
      ),
      borderRadius: BorderRadius.circular(AppRadius.lg),
    ),
    child: CustomPaint(painter: _TransfusionCardBackdropPainter()),
  );
}

class _TransfusionCardBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final ringCenter = Offset(size.width * 0.25, size.height * 0.58);
    final ringHighlight = Paint()
      ..shader =
          RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.70),
              AppColors.mint.withValues(alpha: 0.11),
              AppColors.teal.withValues(alpha: 0.025),
              Colors.transparent,
            ],
            stops: const [0, 0.34, 0.68, 1],
          ).createShader(
            Rect.fromCircle(
              center: ringCenter,
              radius: size.shortestSide * 0.72,
            ),
          );
    canvas.drawCircle(ringCenter, size.shortestSide * 0.72, ringHighlight);

    final divide = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.transparent,
          AppColors.teal.withValues(alpha: 0.055),
          Colors.transparent,
        ],
        stops: const [0, 0.48, 1],
      ).createShader(Rect.fromLTWH(size.width * 0.50, 16, 1, size.height - 32));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.50, 18, 1, size.height - 36),
        const Radius.circular(999),
      ),
      divide,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RingFocusGlow extends StatelessWidget {
  const _RingFocusGlow();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(
          color: AppColors.teal.withValues(alpha: 0.145),
          blurRadius: 32,
          spreadRadius: -2,
        ),
        BoxShadow(
          color: AppColors.mint.withValues(alpha: 0.19),
          blurRadius: 18,
          spreadRadius: -8,
        ),
      ],
    ),
  );
}

class _TransfusionGlassPanel extends StatelessWidget {
  const _TransfusionGlassPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LiquidGlassSurface(
    borderRadius: BorderRadius.circular(14),
    tint: AppColors.teal,
    topFillAlpha: 0.95,
    bottomFillAlpha: 0.90,
    topRimAlpha: 0.92,
    bottomRimAlpha: 0.45,
    sheenAlpha: 0.08,
    strokeWidth: 1.0,
    shadows: [
      BoxShadow(
        color: AppColors.teal.withValues(alpha: 0.06),
        blurRadius: 12,
        spreadRadius: -6,
        offset: const Offset(0, 5),
      ),
    ],
    padding: const EdgeInsets.all(8),
    child: child,
  );
}

class _TransfusionTone {
  const _TransfusionTone({
    required this.label,
    required this.color,
    required this.trackColor,
    required this.icon,
  });

  final String label;
  final Color color;
  final Color trackColor;
  final IconData icon;

  static const _stable = Color(0xFF059669);
  static const _amber = Color(0xFFD6A13A);
  static const _orange = Color(0xFFE98243);
  static const _red = Color(0xFFD96A6A);

  factory _TransfusionTone.from({
    required double percent,
    required int? daysLeft,
    required int threshold,
    CareUrgency? urgency,
  }) {
    final urgencyValue = (percent / 100).clamp(0.0, 1.0);
    final color = _smoothColor(urgencyValue, daysLeft);
    final label = _labelFor(
      urgencyValue,
      daysLeft,
      threshold,
      careUrgency: urgency,
    );
    return _TransfusionTone(
      label: label,
      color: color,
      trackColor: color.withValues(alpha: 0.14),
      icon: label == 'Stable'
          ? Icons.check_circle_rounded
          : label == 'Approaching'
          ? Icons.schedule_rounded
          : label == 'Due Soon'
          ? Icons.event_available_rounded
          : label == 'Delayed'
          ? Icons.warning_amber_rounded
          : Icons.favorite_rounded,
    );
  }

  static Color _smoothColor(double urgency, int? daysLeft) {
    if (daysLeft != null && daysLeft <= 0) return _red;
    if (urgency < 0.68) {
      return Color.lerp(_stable, _amber, urgency / 0.68) ?? _stable;
    }
    if (urgency < 0.86) {
      return Color.lerp(_amber, _orange, (urgency - 0.68) / 0.18) ?? _amber;
    }
    return Color.lerp(_orange, _red, (urgency - 0.86) / 0.14) ?? _orange;
  }

  static String _labelFor(
    double urgency,
    int? daysLeft,
    int threshold, {
    CareUrgency? careUrgency,
  }) {
    switch (careUrgency) {
      case CareUrgency.stable:
        return 'Stable';
      case CareUrgency.approaching:
        return 'Approaching';
      case CareUrgency.dueSoon:
        return 'Due Soon';
      case CareUrgency.delayed:
        return 'Delayed';
      case CareUrgency.criticalAttention:
        return 'Critical Attention';
      case null:
        break;
    }
    if (daysLeft != null && daysLeft < 0) return 'Delayed';
    if (daysLeft != null && daysLeft == 0) return 'Due Soon';
    final dueSoonWindow = threshold <= 10 ? 1 : 3;
    final approachingWindow = threshold <= 14 ? 3 : 7;
    if (daysLeft != null && daysLeft <= dueSoonWindow) return 'Due Soon';
    if (daysLeft != null && daysLeft <= approachingWindow) {
      return 'Approaching';
    }
    if (urgency >= 0.86) return 'Due Soon';
    if (urgency >= 0.68) return 'Approaching';
    return 'Stable';
  }
}

class _TransfusionStatusPill extends StatelessWidget {
  const _TransfusionStatusPill({required this.tone});

  final _TransfusionTone tone;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tone.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tone.color.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(tone.icon, color: tone.color, size: 15),
          const SizedBox(width: 5),
          Text(
            tone.label,
            style: TextStyle(
              color: tone.color,
              fontWeight: FontWeight.w900,
              fontSize: 12,
            ),
          ),
        ],
      ),
    ),
  );
}

class _QuickTransfusionLog extends StatelessWidget {
  const _QuickTransfusionLog({required this.last, required this.settings});

  final Transfusion last;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final loggedToday = isoDate(last.date) == isoDate(DateTime.now());
    return ActionChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      avatar: Icon(
        loggedToday ? Icons.check_rounded : Icons.water_drop_rounded,
        color: loggedToday ? AppColors.brand : AppColors.blue,
        size: 15,
      ),
      label: Text(
        loggedToday ? 'Logged today' : 'Log today',
        style: TextStyle(
          color: loggedToday ? AppColors.brand : AppColors.blue,
          fontWeight: FontWeight.w900,
          fontSize: 12,
        ),
      ),
      backgroundColor: (loggedToday ? AppColors.brand : AppColors.blue)
          .withValues(alpha: 0.09),
      side: BorderSide(
        color: (loggedToday ? AppColors.brand : AppColors.blue).withValues(
          alpha: 0.12,
        ),
      ),
      onPressed: loggedToday
          ? null
          : () async {
              AppHaptics.selection();
              final provider = context.read<MedicineProvider>();
              await provider.saveTransfusion(
                provider.newTransfusion(
                  date: DateTime.now(),
                  hemoglobin: last.hemoglobin,
                  bloodType: settings.bloodType.isEmpty
                      ? last.bloodType
                      : settings.bloodType,
                  volume: last.volume,
                  hospital: last.hospital,
                  notes: 'Quick logged from Home',
                ),
              );
              if (!context.mounted) return;
              _showDoseSnack(context, 'Transfusion logged for today');
            },
    );
  }
}

class _SmartDashboard extends StatelessWidget {
  const _SmartDashboard({required this.summary});
  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final next = summary.nextMedicineName == null
        ? 'No dose scheduled'
        : '${summary.nextMedicineName} in ${_minutesLabel(summary.nextMedicineMinutes ?? 0)}';
    return CustomCard(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.brand.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.brand,
                  size: 18,
                ),
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'Today at a glance',
                  style: TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    height: 1.05,
                  ),
                ),
              ),
              Text(
                '${summary.takenDoses}/${summary.totalDoses} doses',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w900,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: 8),
              RingProgress(
                size: 44,
                percent: summary.completionPercent,
                child: Text(
                  '${summary.completionPercent.round()}%',
                  style: const TextStyle(
                    color: AppColors.brand,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: AppColors.brand.withValues(alpha: 0.08)),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final pills = [
                _CompactInsightTile(
                  icon: Icons.medication_rounded,
                  label: summary.nextMedicineTime == null
                      ? 'Next medicine'
                      : formatReminderTime(summary.nextMedicineTime!),
                  value: next,
                  color: AppColors.brand,
                ),
                _CompactInsightTile(
                  icon: Icons.check_circle_rounded,
                  label:
                      '${summary.takenDoses} taken, ${summary.pendingDoses} pending',
                  value: '${summary.totalDoses} doses today',
                  color: AppColors.blue,
                ),
                _CompactInsightTile(
                  icon: Icons.water_drop_rounded,
                  label: 'Transfusion status',
                  value: summary.transfusionStatus,
                  color: summary.transfusionStatus.contains('Overdue')
                      ? AppColors.red
                      : AppColors.orange,
                ),
                _CompactInsightTile(
                  icon: Icons.timeline_rounded,
                  label: 'Last 7 days',
                  value: '${summary.activityCount7d} health updates',
                  color: AppColors.purple,
                ),
              ];
              if (constraints.maxWidth < 340) {
                return Column(
                  children: [
                    for (var i = 0; i < pills.length; i++) ...[
                      pills[i],
                      if (i != pills.length - 1) const SizedBox(height: 6),
                    ],
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(child: pills[0]),
                      const SizedBox(width: 7),
                      Expanded(child: pills[1]),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Expanded(child: pills[2]),
                      const SizedBox(width: 7),
                      Expanded(child: pills[3]),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CompactInsightTile extends StatelessWidget {
  const _CompactInsightTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 46),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(Colors.white, color, 0.11)!, Colors.white],
      ),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: 0.28), width: 1.1),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: 0.055),
          blurRadius: 14,
          spreadRadius: -10,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    child: Row(
      children: [
        PremiumIconSurface(
          icon: icon,
          color: color,
          size: 30,
          iconSize: 16,
          radius: 10,
          pulseGlow: 0.7,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                    height: 1.05,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                  height: 1.05,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

String _dynamicGreeting() {
  final hour = DateTime.now().hour;
  if (hour < 5) return 'Quiet overnight care is still on watch';
  if (hour < 12) return 'Good morning - a calm start for care';
  if (hour < 17) return 'Good afternoon - care is on track';
  if (hour < 21) return 'Good evening - review today with ease';
  return 'Good night - reminders are ready for tomorrow';
}

String _patientAgeLabel(String dateOfBirth) {
  final parsed = DateTime.tryParse(dateOfBirth.trim());
  if (parsed == null) return 'Unset';
  final age = calcAge(parsed);
  if (!age.valid) return 'Unset';
  if (age.years > 0) return '${age.years}y';
  if (age.months > 0) return '${age.months}m';
  return '${age.days}d';
}

String _minutesLabel(int minutes) {
  if (minutes < 60) return '${minutes.clamp(0, 59)}m';
  final hours = minutes ~/ 60;
  final mins = minutes % 60;
  return mins == 0 ? '${hours}h' : '${hours}h ${mins}m';
}

void _showQuickActionSheet(BuildContext context, ValueChanged<int> onTab) {
  AppHaptics.light();
  showPremiumBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Quick action',
              style: TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.w900,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 12),
            MenuRow(
              icon: Icons.medication_rounded,
              color: AppColors.brand,
              title: 'Add medicine',
              onTap: () {
                Navigator.pop(context);
                onTab(2);
              },
            ),
            MenuRow(
              icon: Icons.water_drop_rounded,
              color: AppColors.blue,
              title: 'Log transfusion',
              onTap: () {
                Navigator.pop(context);
                onTab(1);
              },
            ),
            MenuRow(
              icon: Icons.sick_rounded,
              color: AppColors.orange,
              title: 'Daily symptom check-in',
              onTap: () {
                Navigator.pop(context);
                _showSymptomSheet(context);
              },
            ),
            MenuRow(
              icon: Icons.local_hospital_rounded,
              color: AppColors.purple,
              title: 'Hospital visit',
              onTap: () {
                Navigator.pop(context);
                _showHospitalVisitSheet(context);
              },
            ),
            MenuRow(
              icon: Icons.badge_rounded,
              color: AppColors.red,
              title: 'Emergency card',
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const EmergencyScreen()),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

const _symptomOptions = [
  'Fever',
  'Fatigue',
  'Pain',
  'Breathlessness',
  'Appetite',
  'Nausea',
  'Headache',
  'Sleep',
  'Mood',
  'Other',
];

Future<void> _showSymptomSheet(BuildContext context) {
  final notes = TextEditingController();
  final selected = <String>{};
  var severity = 1;
  var date = DateTime.now();
  return showPremiumBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setModal) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Daily symptom check-in',
                style: TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(DateFormat.yMMMd().format(date)),
                trailing: const Icon(Icons.calendar_month_rounded),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                    initialDate: date,
                  );
                  if (picked != null) setModal(() => date = picked);
                },
              ),
              Wrap(
                spacing: 8,
                children: _symptomOptions
                    .map(
                      (s) => FilterChip(
                        selected: selected.contains(s),
                        label: Text(s),
                        onSelected: (_) {
                          AppHaptics.selection();
                          setModal(() {
                            selected.contains(s)
                                ? selected.remove(s)
                                : selected.add(s);
                          });
                        },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              Text('Severity $severity / 3'),
              Slider(
                value: severity.toDouble(),
                min: 0,
                max: 3,
                divisions: 3,
                label: '$severity',
                onChanged: (v) => setModal(() => severity = v.round()),
              ),
              TextField(
                controller: notes,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                label: 'Save Check-in',
                icon: Icons.check_rounded,
                onPressed: selected.isEmpty
                    ? null
                    : () async {
                        AppHaptics.medium();
                        final provider = context.read<MedicineProvider>();
                        await provider.saveSymptomEntry(
                          provider.newSymptomEntry(
                            date: date,
                            symptoms: selected.toList(),
                            severity: severity,
                            notes: notes.text,
                          ),
                        );
                        if (context.mounted) Navigator.pop(context);
                      },
              ),
            ],
          ),
        ),
      ),
    ),
  ).whenComplete(notes.dispose);
}

Future<void> _showHospitalVisitSheet(BuildContext context) {
  final hospital = TextEditingController();
  final doctor = TextEditingController();
  final reason = TextEditingController();
  final notes = TextEditingController();
  var date = DateTime.now();
  DateTime? followUp;
  return showPremiumBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setModal) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Hospital visit',
                style: TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(DateFormat.yMMMd().format(date)),
                subtitle: const Text('Visit date'),
                trailing: const Icon(Icons.calendar_month_rounded),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                    initialDate: date,
                  );
                  if (picked != null) setModal(() => date = picked);
                },
              ),
              TextField(
                controller: hospital,
                decoration: const InputDecoration(labelText: 'Hospital'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: doctor,
                decoration: const InputDecoration(labelText: 'Doctor'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reason,
                decoration: const InputDecoration(labelText: 'Reason'),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  followUp == null
                      ? 'No follow up selected'
                      : DateFormat.yMMMd().format(followUp!),
                ),
                subtitle: const Text('Next follow up'),
                trailing: const Icon(Icons.event_available_rounded),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: date,
                    lastDate: DateTime(date.year + 2),
                    initialDate: followUp ?? date,
                  );
                  if (picked != null) setModal(() => followUp = picked);
                },
              ),
              TextField(
                controller: notes,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                label: 'Save Visit',
                icon: Icons.save_rounded,
                onPressed: () async {
                  AppHaptics.medium();
                  final provider = context.read<MedicineProvider>();
                  await provider.saveHospitalVisit(
                    provider.newHospitalVisit(
                      date: date,
                      nextFollowUp: followUp,
                      hospital: hospital.text,
                      doctor: doctor.text,
                      reason: reason.text,
                      notes: notes.text,
                    ),
                  );
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    ),
  ).whenComplete(() {
    hospital.dispose();
    doctor.dispose();
    reason.dispose();
    notes.dispose();
  });
}

class _Quick extends StatelessWidget {
  const _Quick({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () {
      AppHaptics.light();
      onTap();
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      child: Column(
        children: [
          PremiumIconSurface(
            icon: icon,
            color: color,
            size: 56,
            iconSize: 27,
            radius: 18,
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(
                color: AppColors.slate,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    required this.color,
  });
  final String label;
  final String value;
  final String unit;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomCard(
    padding: const EdgeInsets.all(14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        PremiumIconSurface(
          icon: icon,
          color: color,
          size: 38,
          iconSize: 21,
          radius: 13,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 24,
                        height: 0.98,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 1),
                    child: Text(
                      unit,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.slate,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TodayMed extends StatelessWidget {
  const _TodayMed({required this.medicine, required this.status});
  final Medicine medicine;
  final DailyDoseStatus status;

  @override
  Widget build(BuildContext context) {
    final quickTime = _nextActionableTime;
    return Dismissible(
      key: ValueKey('today-med-${medicine.id}'),
      confirmDismiss: (direction) async {
        if (quickTime == null) return false;
        final provider = context.read<MedicineProvider>();
        AppHaptics.selection();
        if (direction == DismissDirection.startToEnd) {
          await provider.markDoseTaken(medicine.id, quickTime);
          if (context.mounted) {
            _showDoseSnack(context, '${medicine.name} marked taken');
          }
        } else {
          await provider.markDoseSkipped(medicine.id, quickTime);
          if (context.mounted) {
            _showDoseSnack(context, '${medicine.name} skipped');
          }
        }
        return false;
      },
      background: _SwipeCue(
        color: AppColors.brand,
        icon: Icons.check_circle_rounded,
        label: 'Taken',
        alignment: Alignment.centerLeft,
      ),
      secondaryBackground: _SwipeCue(
        color: AppColors.orange,
        icon: Icons.skip_next_rounded,
        label: 'Skip',
        alignment: Alignment.centerRight,
      ),
      child: CustomCard(
        margin: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.medication_rounded, color: Color(medicine.color)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    medicine.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: AppColors.text,
                    ),
                  ),
                ),
                Text(
                  medicine.dosage,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: medicineTimesForDate(medicine, DateTime.now()).map((
                time,
              ) {
                final key = '${medicine.id}|$time';
                final isTaken = status.takenSlots.contains(key);
                final isSkipped = status.skippedSlots.contains(key);
                final snoozedUntil = DateTime.tryParse(
                  status.snoozedSlots[key] ?? '',
                );
                final isSnoozed =
                    snoozedUntil != null &&
                    snoozedUntil.isAfter(DateTime.now());
                return GestureDetector(
                  onLongPress: () => _showDoseActionSheet(context, time),
                  child: InputChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    selected: isTaken,
                    label: Text(
                      _doseChipLabel(time, isSkipped, isSnoozed, snoozedUntil),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    avatar: Icon(
                      isTaken
                          ? Icons.check_circle
                          : isSkipped
                          ? Icons.remove_circle
                          : isSnoozed
                          ? Icons.snooze_rounded
                          : Icons.schedule,
                      size: 16,
                    ),
                    onPressed: () async {
                      AppHaptics.selection();
                      await context.read<MedicineProvider>().markDoseTaken(
                        medicine.id,
                        time,
                      );
                      if (context.mounted) {
                        _showDoseSnack(
                          context,
                          '${medicine.name} marked taken',
                        );
                      }
                    },
                    onDeleted: isTaken
                        ? null
                        : () async {
                            AppHaptics.selection();
                            await context
                                .read<MedicineProvider>()
                                .markDoseSkipped(medicine.id, time);
                            if (context.mounted) {
                              _showDoseSnack(
                                context,
                                '${medicine.name} skipped',
                              );
                            }
                          },
                    deleteIcon: const Icon(Icons.skip_next_rounded, size: 16),
                  ),
                );
              }).toList(),
            ),
            if (quickTime != null) ...[
              const SizedBox(height: 10),
              _DoseQuickActions(medicine: medicine, time: quickTime),
            ],
          ],
        ),
      ),
    );
  }

  String? get _nextActionableTime {
    final times = medicineTimesForDate(medicine, DateTime.now());
    for (final time in times) {
      final key = '${medicine.id}|$time';
      if (!status.takenSlots.contains(key) &&
          !status.skippedSlots.contains(key)) {
        return time;
      }
    }
    return times.isEmpty ? null : times.first;
  }

  String _doseChipLabel(
    String time,
    bool isSkipped,
    bool isSnoozed,
    DateTime? snoozedUntil,
  ) {
    if (isSkipped) return '${formatReminderTime(time)} skipped';
    if (isSnoozed && snoozedUntil != null) {
      return '${formatReminderTime(time)} snoozed ${DateFormat.jm().format(snoozedUntil)}';
    }
    return formatReminderTime(time);
  }

  void _showDoseActionSheet(BuildContext context, String time) {
    AppHaptics.selection();
    showPremiumBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${medicine.name} - ${formatReminderTime(time)}',
                style: const TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 12),
              _DoseActionRow(medicine: medicine, time: time),
            ],
          ),
        ),
      ),
    );
  }
}

class _DoseQuickActions extends StatelessWidget {
  const _DoseQuickActions({required this.medicine, required this.time});

  final Medicine medicine;
  final String time;

  @override
  Widget build(BuildContext context) =>
      _DoseActionRow(medicine: medicine, time: time, compact: true);
}

class _DoseActionRow extends StatelessWidget {
  const _DoseActionRow({
    required this.medicine,
    required this.time,
    this.compact = false,
  });

  final Medicine medicine;
  final String time;
  final bool compact;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      _DoseActionChip(
        icon: Icons.check_rounded,
        label: 'Taken',
        color: AppColors.brand,
        compact: compact,
        onTap: () async {
          await context.read<MedicineProvider>().markDoseTaken(
            medicine.id,
            time,
          );
          if (context.mounted) {
            if (!compact) Navigator.pop(context);
            _showDoseSnack(context, '${medicine.name} marked taken');
          }
        },
      ),
      _DoseActionChip(
        icon: Icons.skip_next_rounded,
        label: 'Skip',
        color: AppColors.orange,
        compact: compact,
        onTap: () async {
          await context.read<MedicineProvider>().markDoseSkipped(
            medicine.id,
            time,
          );
          if (context.mounted) {
            if (!compact) Navigator.pop(context);
            _showDoseSnack(context, '${medicine.name} skipped');
          }
        },
      ),
      _DoseActionChip(
        icon: Icons.snooze_rounded,
        label: 'Snooze',
        color: AppColors.blue,
        compact: compact,
        onTap: () async {
          await context.read<MedicineProvider>().snoozeDose(medicine.id, time);
          if (context.mounted) {
            if (!compact) Navigator.pop(context);
            _showDoseSnack(context, '${medicine.name} snoozed 15 minutes');
          }
        },
      ),
    ],
  );
}

class _DoseActionChip extends StatelessWidget {
  const _DoseActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    required this.compact,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Future<void> Function() onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => ActionChip(
    visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    avatar: Icon(icon, size: compact ? 15 : 17, color: color),
    label: Text(
      label,
      style: TextStyle(
        color: color,
        fontWeight: FontWeight.w900,
        fontSize: compact ? 12 : 13,
      ),
    ),
    backgroundColor: color.withValues(alpha: 0.09),
    side: BorderSide(color: color.withValues(alpha: 0.12)),
    onPressed: () async {
      AppHaptics.selection();
      await onTap();
    },
  );
}

class _SwipeCue extends StatelessWidget {
  const _SwipeCue({
    required this.color,
    required this.icon,
    required this.label,
    required this.alignment,
  });

  final Color color;
  final IconData icon;
  final String label;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 20),
    alignment: alignment,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

void _showDoseSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).clearSnackBars();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
  );
}

class _BabySummary extends StatelessWidget {
  const _BabySummary({required this.baby});
  final BabyAgeProfile baby;
  @override
  Widget build(BuildContext context) {
    final age = calcAge(baby.birthDate);
    return CustomCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      color: AppColors.brandSoft,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 360;
          final ageStats = [
            _AgePart(value: '${age.years}', label: 'Year'),
            _AgePart(value: '${age.months}', label: 'Month'),
            _AgePart(value: '${age.days}', label: 'Days'),
          ];
          return Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.92),
                      AppColors.brand.withValues(alpha: 0.10),
                    ],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.brand.withValues(alpha: 0.16),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.brand.withValues(alpha: 0.10),
                      blurRadius: 18,
                      spreadRadius: -10,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.child_care_rounded,
                  color: AppColors.brand,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Baby Profile',
                          style: TextStyle(
                            color: AppColors.slate,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.verified_rounded,
                          color: AppColors.brand.withValues(alpha: 0.86),
                          size: 15,
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      "${baby.name}'s Age",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        height: 1.04,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${age.years}y ${age.months}m ${age.days}d',
                          style: const TextStyle(
                            color: AppColors.slate,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: AppColors.muted.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text(
                          'Born ${DateFormat.MMMd().format(baby.birthDate)}, ${baby.birthDate.year}',
                          style: const TextStyle(
                            color: AppColors.slate,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (compact)
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.brand.withValues(alpha: 0.12),
                    ),
                  ),
                  child: const Icon(
                    Icons.calendar_month_rounded,
                    color: AppColors.brand,
                    size: 20,
                  ),
                )
              else
                Row(children: ageStats),
            ],
          );
        },
      ),
    );
  }
}

class _AgePart extends StatelessWidget {
  const _AgePart({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: AppColors.brand,
            fontWeight: FontWeight.w900,
            fontSize: 22,
            height: 0.98,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.slate,
            fontWeight: FontWeight.w900,
            fontSize: 10,
          ),
        ),
      ],
    ),
  );
}
