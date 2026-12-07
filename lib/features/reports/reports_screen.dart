import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/providers/medicine_provider.dart';
import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/models/app_models.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/premium_segmented_control.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int tab = 0;
  final tabs = const ['Overview', 'Hb Trend', 'Transfusions', 'Lab'];

  @override
  Widget build(BuildContext context) {
    final view = context
        .select<
          MedicineProvider,
          ({
            List<Transfusion> transfusions,
            List<LabReport> labs,
            List<SymptomEntry> symptoms,
            List<Medicine> medicines,
            List<DoseHistoryEntry> doseHistory,
            List<GrowthRecord> growthRecords,
            List<HospitalVisit> hospitalVisits,
            int donors,
            GrowthRecord? latestGrowth,
            CareIntelligenceSnapshot intelligence,
            DashboardSummary summary,
          })
        >(
          (data) => (
            transfusions: data.transfusions,
            labs: data.labs,
            symptoms: data.symptoms,
            medicines: data.medicines,
            doseHistory: data.doseHistory,
            growthRecords: data.growthRecords,
            hospitalVisits: data.hospitalVisits,
            donors: data.availableDonorCount,
            latestGrowth: data.latestGrowthRecord,
            intelligence: data.careIntelligence,
            summary: data.dashboardSummary,
          ),
        );
    final avg = averageHb(view.transfusions);
    final ferritin = view.labs
        .where((l) => l.ferritin != null)
        .firstOrNull
        ?.ferritin;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          const GradientHeader(
            kicker: 'Your health',
            title: 'Reports & Analytics',
          ),
          ScreenShell(
            children: [
              PremiumSegmentedControl(
                items: tabs,
                selectedIndex: tab,
                onChanged: (i) {
                  AppHaptics.selection();
                  setState(() => tab = i);
                },
              ),
              const SizedBox(height: 16),
              if (tab == 0) ...[
                Consumer<MedicineProvider>(
                  builder: (context, provider, _) => CustomCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(
                        Icons.medical_information_rounded,
                        color: AppColors.brand,
                      ),
                      title: const Text(
                        'Doctor-share Mode',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                      subtitle: const Text(
                        'Prioritizes concise clinical summaries in shared reports',
                      ),
                      value: provider.settings.doctorShareMode,
                      onChanged: (value) => provider.saveSettings(
                        provider.settings.copyWith(doctorShareMode: value),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                PrimaryButton(
                  label: 'Export PDF Report',
                  icon: Icons.picture_as_pdf_rounded,
                  onPressed: () async {
                    AppHaptics.medium();
                    final result = await context
                        .read<MedicineProvider>()
                        .exportPdfReport();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).clearSnackBars();
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(result.message)));
                  },
                ),
                const SizedBox(height: 14),
                RepaintBoundary(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final cards = <Widget>[
                        _StatCard(
                          label: 'Transfusions',
                          value: '${view.transfusions.length}',
                          unit: 'total',
                          icon: Icons.water_drop_rounded,
                          color: AppColors.red,
                        ),
                        _StatCard(
                          label: 'Average Hb',
                          value: avg == 0 ? 'N/A' : avg.toStringAsFixed(1),
                          unit: 'g/dL',
                          icon: Icons.favorite_rounded,
                          color: AppColors.red,
                          emphasized: true,
                        ),
                        _StatCard(
                          label: 'Lab Reports',
                          value: '${view.labs.length}',
                          unit: 'total',
                          icon: Icons.science_rounded,
                          color: AppColors.orange,
                        ),
                        _StatCard(
                          label: 'Ferritin',
                          value: ferritin == null
                              ? 'N/A'
                              : ferritin.toStringAsFixed(0),
                          unit: 'ng/mL',
                          icon: Icons.bubble_chart_rounded,
                          color: AppColors.orange,
                          emphasized: true,
                        ),
                        _StatCard(
                          label: 'Adherence',
                          value: '${view.summary.completionPercent.round()}',
                          unit: '% today',
                          icon: Icons.fact_check_rounded,
                          color: AppColors.blue,
                          emphasized: true,
                        ),
                        _StatCard(
                          label: 'Symptoms',
                          value: '${view.symptoms.length}',
                          unit: 'logs',
                          icon: Icons.sick_rounded,
                          color: AppColors.orange,
                        ),
                        _StatCard(
                          label: 'Ready Donors',
                          value: '${view.donors}',
                          unit: 'contacts',
                          icon: Icons.bloodtype_rounded,
                          color: AppColors.red,
                        ),
                        _StatCard(
                          label: 'Latest Weight',
                          value: view.latestGrowth?.weightKg == null
                              ? 'N/A'
                              : view.latestGrowth!.weightKg!.toStringAsFixed(1),
                          unit: 'kg',
                          icon: Icons.monitor_weight_rounded,
                          color: AppColors.purple,
                        ),
                      ];
                      if (constraints.maxWidth < 330) {
                        return Column(
                          children: [
                            for (var i = 0; i < cards.length; i++) ...[
                              cards[i],
                              if (i != cards.length - 1)
                                const SizedBox(height: 10),
                            ],
                          ],
                        );
                      }
                      return Column(
                        children: [
                          for (var i = 0; i < cards.length; i += 2) ...[
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: cards[i]),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: i + 1 < cards.length
                                        ? cards[i + 1]
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ),
                            ),
                            if (i + 2 < cards.length)
                              const SizedBox(height: 10),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                _IntelligencePanel(
                  intelligence: view.intelligence,
                  transfusions: view.transfusions,
                  labs: view.labs,
                  symptoms: view.symptoms,
                  medicines: view.medicines,
                  doseHistory: view.doseHistory,
                  growthRecords: view.growthRecords,
                  hospitalVisits: view.hospitalVisits,
                ),
                const SizedBox(height: 16),
                if (view.transfusions.isEmpty && view.labs.isEmpty)
                  const EmptyState(
                    icon: Icons.pie_chart_rounded,
                    title: 'No data yet',
                    subtitle:
                        'Start logging transfusions and lab reports to see analytics here',
                  )
                else
                  _HbChart(reports: view.labs, transfusions: view.transfusions),
              ],
              if (tab == 1) ...[
                _HbChart(reports: view.labs, transfusions: view.transfusions),
                const SizedBox(height: 12),
                _HbContinuityPanel(
                  reports: view.labs,
                  transfusions: view.transfusions,
                ),
              ],
              if (tab == 2) ...[
                if (view.transfusions.isEmpty)
                  const EmptyState(
                    icon: Icons.water_drop_rounded,
                    title: 'No transfusions yet',
                    subtitle: 'Transfusion history will appear here',
                  )
                else
                  ...view.transfusions.asMap().entries.map(
                    (entry) => _TransfusionTimelineCard(
                      transfusion: entry.value,
                      previous: entry.key + 1 < view.transfusions.length
                          ? view.transfusions[entry.key + 1]
                          : null,
                      isLatest: entry.key == 0,
                    ),
                  ),
                const SizedBox(height: 2),
                _TransfusionContinuityPanel(
                  transfusions: view.transfusions,
                  prediction: view.intelligence.cyclePrediction,
                ),
              ],
              if (tab == 3) ...[
                PrimaryButton(
                  label: 'Add Lab Report',
                  icon: Icons.add,
                  onPressed: () => _showLabSheet(context),
                ),
                const SizedBox(height: 12),
                _LabContinuityPanel(labs: view.labs),
                const SizedBox(height: 12),
                if (view.labs.isEmpty)
                  const EmptyState(
                    icon: Icons.science_rounded,
                    title: 'No lab reports yet',
                    subtitle:
                        'Add reports to track Hb, ferritin, WBC and platelets',
                  )
                else
                  ...view.labs.map((l) => _LabCard(lab: l)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    required this.color,
    this.emphasized = false,
  });
  final String label, value, unit;
  final IconData icon;
  final Color color;
  final bool emphasized;
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    final severity = _metricSeverityLabel(label, value);
    final isFerritin = label.toLowerCase().contains('ferritin');
    final isHb =
        label.toLowerCase().contains('hb') ||
        label.toLowerCase().contains('hemoglobin');
    final accentTint = isFerritin
        ? Color.lerp(const Color(0xFFFEF7ED), const Color(0xFFE7C98A), 0.42)!
        : color;
    final accentBorder = Color.lerp(accentTint, AppColors.slate, 0.38)!;
    final flatBadge = severity == 'HIGH' && isFerritin;
    late final Color badgeTextColor;
    late final List<Color> badgeFill;
    late final Color badgeBorderColor;
    if (severity == 'WATCH' && isHb) {
      final rose = Color.lerp(
        const Color(0xFFFB7185),
        const Color(0xFFFECDD3),
        0.62,
      )!;
      badgeTextColor = Color.lerp(rose, AppColors.slate, 0.22)!;
      badgeFill = [rose.withValues(alpha: 0.34), rose.withValues(alpha: 0.18)];
      badgeBorderColor = rose.withValues(alpha: 0.22);
    } else if (flatBadge) {
      final amber = Color.lerp(
        AppColors.orange,
        const Color(0xFF57534E),
        0.32,
      )!;
      badgeTextColor = amber;
      badgeFill = [amber.withValues(alpha: 0.11)];
      badgeBorderColor = amber.withValues(alpha: 0.20);
    } else {
      badgeTextColor = emphasized
          ? Color.lerp(color, AppColors.slate, 0.32)!
          : Color.lerp(color, AppColors.slate, 0.12)!;
      badgeFill = emphasized
          ? [
              badgeTextColor.withValues(alpha: 0.042),
              badgeTextColor.withValues(alpha: 0.018),
            ]
          : [
              badgeTextColor.withValues(alpha: 0.08),
              badgeTextColor.withValues(alpha: 0.034),
            ];
      badgeBorderColor = badgeTextColor.withValues(
        alpha: emphasized ? 0.11 : 0.12,
      );
    }
    final card = CustomCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      color: Colors.white,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          if (emphasized)
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              width: 68,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.white.withValues(alpha: 0),
                        accentTint.withValues(alpha: 0.012),
                        accentTint.withValues(alpha: 0.018),
                      ],
                      stops: const [0, 0.62, 1],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: -8,
            right: -8,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    accentTint.withValues(alpha: emphasized ? 0.025 : 0.05),
                    accentTint.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  PremiumIconSurface(
                    icon: icon,
                    color: color,
                    size: 36,
                    iconSize: 19,
                    radius: 13,
                    pulseGlow: emphasized ? 0.1 : 0.0,
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: flatBadge ? badgeFill.first : null,
                      gradient: flatBadge
                          ? null
                          : LinearGradient(colors: badgeFill),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(color: badgeBorderColor),
                    ),
                    child: Text(
                      severity,
                      style: TextStyle(
                        color: badgeTextColor,
                        fontWeight: FontWeight.w900,
                        fontSize: 9.5,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: emphasized
                              ? _metricValueSize(value)
                              : _metricValueSize(value) - 1,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textStrong,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      unit,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.slate,
                        fontWeight: FontWeight.w900,
                        fontSize: 11.5,
                        height: 1,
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
                  fontSize: 11.5,
                  height: 1.1,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (!emphasized) return card;
    return Stack(
      children: [
        card,
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: accentBorder.withValues(alpha: 0.11),
                  width: 0.9,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

double _metricValueSize(String value) => value.length > 4 ? 25 : 29;

String _metricSeverityLabel(String label, String value) {
  final parsed = double.tryParse(value);
  if (label.toLowerCase().contains('hb') ||
      label.toLowerCase().contains('hemoglobin')) {
    if (parsed == null || parsed == 0) return 'PENDING';
    if (parsed < 8.5) return 'LOW';
    if (parsed < 9.5) return 'WATCH';
    return 'OK';
  }
  if (label.toLowerCase().contains('ferritin')) {
    if (parsed == null || parsed == 0) return 'PENDING';
    if (parsed > 1000) return 'HIGH';
    return 'TRACKED';
  }
  return value == 'N/A' ? 'PENDING' : 'LIVE';
}

class _HbContinuityPanel extends StatelessWidget {
  const _HbContinuityPanel({required this.reports, required this.transfusions});

  final List<LabReport> reports;
  final List<Transfusion> transfusions;

  @override
  Widget build(BuildContext context) {
    final hbRecords =
        reports.where((e) => e.hemoglobin > 0).length +
        transfusions.where((e) => e.hemoglobin > 0).length;
    final latestLab = reports.firstOrNull;
    final lastTransfusion = transfusions.firstOrNull;
    final latestHb = [
      ...reports
          .where((e) => e.hemoglobin > 0)
          .map((e) => (date: e.date, hb: e.hemoglobin)),
      ...transfusions
          .where((e) => e.hemoglobin > 0)
          .map((e) => (date: e.date, hb: e.hemoglobin)),
    ]..sort((a, b) => b.date.compareTo(a.date));
    final hbValue = latestHb.isEmpty
        ? 'Pending'
        : '${latestHb.first.hb.toStringAsFixed(1)} g/dL';
    return _ContinuityPanel(
      title: 'Trend Readiness',
      subtitle: hbRecords >= 2
          ? 'Enough local records to keep the Hb curve meaningful.'
          : 'Add one more Hb value to unlock a stronger trend view.',
      icon: Icons.show_chart_rounded,
      color: AppColors.brand,
      children: [
        _ContinuityMetric(
          label: 'Hb Records',
          value: '$hbRecords',
          icon: Icons.monitor_heart_rounded,
          color: AppColors.brand,
        ),
        _ContinuityMetric(
          label: 'Latest Hb',
          value: hbValue,
          icon: Icons.favorite_rounded,
          color: AppColors.brand,
        ),
        _ContinuityMetric(
          label: 'Last Lab',
          value: latestLab == null
              ? 'None'
              : DateFormat.MMMd().format(latestLab.date),
          icon: Icons.science_rounded,
          color: AppColors.blue,
        ),
        _ContinuityMetric(
          label: 'Last Transfusion',
          value: lastTransfusion == null
              ? 'None'
              : DateFormat.MMMd().format(lastTransfusion.date),
          icon: Icons.water_drop_rounded,
          color: AppColors.orange,
        ),
      ],
    );
  }
}

class _TransfusionContinuityPanel extends StatelessWidget {
  const _TransfusionContinuityPanel({
    required this.transfusions,
    required this.prediction,
  });

  final List<Transfusion> transfusions;
  final CyclePrediction? prediction;

  @override
  Widget build(BuildContext context) {
    final latest = transfusions.firstOrNull;
    final avgInterval = _averageTransfusionInterval(transfusions);
    final provider = context.watch<MedicineProvider>();
    final expected = provider.nextExpectedDate;
    final source = provider.nextExpectedSource;
    return _ContinuityPanel(
      title: 'Cycle Summary',
      subtitle: transfusions.isEmpty
          ? 'Your transfusion cadence summary will build from local entries.'
          : 'Recent entries are organized into a compact clinical timeline.',
      icon: Icons.timeline_rounded,
      color: AppColors.brand,
      children: [
        _ContinuityMetric(
          label: 'Logged',
          value: '${transfusions.length}',
          icon: Icons.water_drop_rounded,
          color: AppColors.brand,
        ),
        _ContinuityMetric(
          label: 'Last Entry',
          value: latest == null
              ? 'None'
              : DateFormat.MMMd().format(latest.date),
          icon: Icons.event_available_rounded,
          color: AppColors.brand,
        ),
        _ContinuityMetric(
          label: 'Avg Interval',
          value: avgInterval == null ? 'Pending' : '${avgInterval.round()}d',
          icon: Icons.av_timer_rounded,
          color: AppColors.blue,
        ),
        _ContinuityMetric(
          label: 'Expected',
          value: expected == null
              ? 'Learning'
              : '${DateFormat.MMMd().format(expected)} (${source.label})',
          icon: Icons.insights_rounded,
          color: AppColors.blue,
        ),
      ],
    );
  }
}

class _LabContinuityPanel extends StatelessWidget {
  const _LabContinuityPanel({required this.labs});

  final List<LabReport> labs;

  @override
  Widget build(BuildContext context) {
    final latest = labs.firstOrNull;
    final ferritinCount = labs.where((e) => e.ferritin != null).length;
    final latestFerritin = latest?.ferritin;
    return _ContinuityPanel(
      title: 'Lab Coverage',
      subtitle: labs.isEmpty
          ? 'Add reports to keep clinical snapshots ready for sharing.'
          : 'Stored lab reports are ready for trend review and PDF export.',
      icon: Icons.biotech_rounded,
      color: AppColors.brand,
      children: [
        _ContinuityMetric(
          label: 'Reports',
          value: '${labs.length}',
          icon: Icons.science_rounded,
          color: AppColors.blue,
        ),
        _ContinuityMetric(
          label: 'Latest',
          value: latest == null
              ? 'None'
              : DateFormat.MMMd().format(latest.date),
          icon: Icons.event_note_rounded,
          color: AppColors.brand,
        ),
        _ContinuityMetric(
          label: 'Ferritin',
          value: latestFerritin == null
              ? '$ferritinCount tracked'
              : latestFerritin.toStringAsFixed(0),
          icon: Icons.bubble_chart_rounded,
          color: AppColors.orange,
        ),
        _ContinuityMetric(
          label: 'Hb Values',
          value: '${labs.where((e) => e.hemoglobin > 0).length}',
          icon: Icons.favorite_rounded,
          color: AppColors.brand,
        ),
      ],
    );
  }
}

class _ContinuityPanel extends StatelessWidget {
  const _ContinuityPanel({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.children,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => CustomCard(
    padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            PremiumIconSurface(
              icon: icon,
              color: color,
              size: 32,
              iconSize: 17,
              radius: 11,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textStrong,
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      letterSpacing: 0.1,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.slate,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumn = constraints.maxWidth >= 360;
            final itemWidth = twoColumn
                ? (constraints.maxWidth - 8) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: children
                  .map((child) => SizedBox(width: itemWidth, child: child))
                  .toList(),
            );
          },
        ),
      ],
    ),
  );
}

class _ContinuityMetric extends StatelessWidget {
  const _ContinuityMetric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Colors.white, color.withValues(alpha: 0.065)],
      ),
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: color.withValues(alpha: 0.12)),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: 0.055),
          blurRadius: 16,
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
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.slate,
                  fontWeight: FontWeight.w800,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

double? _averageTransfusionInterval(List<Transfusion> transfusions) {
  if (transfusions.length < 2) return null;
  final sorted = [...transfusions]..sort((a, b) => b.date.compareTo(a.date));
  final intervals = <int>[];
  for (var i = 0; i < sorted.length - 1; i++) {
    final diff = sorted[i].date.difference(sorted[i + 1].date).inDays.abs();
    if (diff > 0) intervals.add(diff);
  }
  if (intervals.isEmpty) return null;
  return intervals.reduce((a, b) => a + b) / intervals.length;
}

class _IntelligencePanel extends StatefulWidget {
  const _IntelligencePanel({
    required this.intelligence,
    required this.transfusions,
    required this.labs,
    required this.symptoms,
    required this.medicines,
    required this.doseHistory,
    required this.growthRecords,
    required this.hospitalVisits,
  });

  final CareIntelligenceSnapshot intelligence;
  final List<Transfusion> transfusions;
  final List<LabReport> labs;
  final List<SymptomEntry> symptoms;
  final List<Medicine> medicines;
  final List<DoseHistoryEntry> doseHistory;
  final List<GrowthRecord> growthRecords;
  final List<HospitalVisit> hospitalVisits;

  @override
  State<_IntelligencePanel> createState() => _IntelligencePanelState();
}

class _IntelligencePanelState extends State<_IntelligencePanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _expanded = false;

  CareIntelligenceSnapshot get intelligence => widget.intelligence;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prediction = intelligence.cyclePrediction;
    final provider = context.watch<MedicineProvider>();
    final profile = _CopilotProfile.fromRecords(
      intelligence: intelligence,
      transfusions: widget.transfusions,
      labs: widget.labs,
      symptoms: widget.symptoms,
      medicines: widget.medicines,
      doseHistory: widget.doseHistory,
      growthRecords: widget.growthRecords,
      hospitalVisits: widget.hospitalVisits,
      nextExpected: provider.nextExpectedDate,
      nextSource: provider.nextExpectedSource,
    );
    final details = profile.recommendations.isEmpty
        ? const [
            'Add transfusions, labs, symptoms, medicines, growth, or visits to unlock local intelligence.',
          ]
        : profile.recommendations;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final pulse = (math.sin(_controller.value * math.pi * 2) + 1) / 2;
        return Container(
          padding: const EdgeInsets.all(1.2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.lerp(
                Alignment.topLeft,
                Alignment.centerLeft,
                pulse,
              )!,
              end: Alignment.lerp(
                Alignment.bottomRight,
                Alignment.centerRight,
                pulse,
              )!,
              colors: [
                AppColors.brand.withValues(alpha: 0.38 + pulse * 0.10),
                AppColors.blue.withValues(alpha: 0.22),
                AppColors.purple.withValues(alpha: 0.18 + pulse * 0.08),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.brand.withValues(alpha: 0.14 + pulse * 0.05),
                blurRadius: 30,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(27),
            child: Stack(
              children: [
                Positioned(
                  top: -28 + pulse * 8,
                  right: -18,
                  child: _FloatingGlassHighlight(
                    color: AppColors.brand,
                    size: 116,
                    opacity: 0.12 + pulse * 0.04,
                  ),
                ),
                Positioned(
                  bottom: -36 - pulse * 7,
                  left: -24,
                  child: _FloatingGlassHighlight(
                    color: AppColors.blue,
                    size: 132,
                    opacity: 0.10 + pulse * 0.03,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(27),
                    gradient: LinearGradient(
                      begin: Alignment.lerp(
                        Alignment.topLeft,
                        Alignment.topCenter,
                        pulse,
                      )!,
                      end: Alignment.lerp(
                        Alignment.bottomRight,
                        Alignment.bottomCenter,
                        pulse,
                      )!,
                      colors: [
                        Colors.white.withValues(alpha: 0.98),
                        const Color(0xFFFAFEFC).withValues(alpha: 0.96),
                        const Color(0xFFF5FBF8).withValues(alpha: 0.94),
                      ],
                    ),
                    border: Border.all(
                      color: AppColors.border.withValues(alpha: 0.90),
                    ),
                  ),
                  child: Transform.translate(
                    offset: Offset(0, -1.8 + pulse * 3.6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _CopilotEntrance(
                          index: 0,
                          child: _InsightsHeader(
                            animationValue: _controller.value,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _CopilotEntrance(
                          index: 1,
                          child: _HealthScoreHero(
                            profile: profile,
                            animationValue: _controller.value,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _CopilotEntrance(
                          index: 2,
                          child: _PredictiveTimelineCard(
                            prediction: prediction,
                            nextLabDate: profile.nextLabDate,
                            nextFollowUpDate: profile.nextFollowUpDate,
                            timelineColor: profile.scoreColor,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _CopilotEntrance(
                          index: 3,
                          child: _RiskRadarCard(profile: profile),
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final compact = constraints.maxWidth < 420;
                            final cardWidth = compact
                                ? constraints.maxWidth
                                : (constraints.maxWidth - 10) / 2;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                SizedBox(
                                  width: cardWidth,
                                  child: _CopilotEntrance(
                                    index: 4,
                                    child: _RecommendationCard(
                                      title: 'Recommendations',
                                      color: profile.primaryRiskColor,
                                      items: profile.recommendations
                                          .take(3)
                                          .toList(),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: cardWidth,
                                  child: _CopilotEntrance(
                                    index: 5,
                                    child: _DataQualityCard(profile: profile),
                                  ),
                                ),
                                SizedBox(
                                  width: cardWidth,
                                  child: _CopilotEntrance(
                                    index: 6,
                                    child: _TrendDetectionCard(
                                      intelligence: intelligence,
                                      avgHb: profile.averageHb,
                                      latestHb: profile.latestHb,
                                      previousHb: profile.previousHb,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: cardWidth,
                                  child: _CopilotEntrance(
                                    index: 7,
                                    child: _MilestoneCard(profile: profile),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _CopilotEntrance(
                          index: 8,
                          child: _HealthSourceStrip(profile: profile),
                        ),
                        const SizedBox(height: 12),
                        _CopilotEntrance(
                          index: 9,
                          child: _ClinicalInsightChips(
                            insights: details.take(3).toList(),
                            expanded: _expanded,
                            onTap: () {
                              AppHaptics.selection();
                              setState(() => _expanded = !_expanded);
                            },
                          ),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 320),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            child: _expanded
                                ? Padding(
                                    key: const ValueKey('expanded-details'),
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Column(
                                      children: details
                                          .map(
                                            (text) => _InsightDetailRow(
                                              text: _professionalInsightText(
                                                text,
                                              ),
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('collapsed-details'),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 14,
                              color: AppColors.slate.withValues(alpha: 0.88),
                            ),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'Health Copilot runs fully offline and only analyzes stored records.',
                                style: TextStyle(
                                  color: AppColors.slate,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: _GlassLightSweep(progress: _controller.value),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FloatingGlassHighlight extends StatelessWidget {
  const _FloatingGlassHighlight({
    required this.color,
    required this.size,
    required this.opacity,
  });

  final Color color;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }
}

class _GlassLightSweep extends StatelessWidget {
  const _GlassLightSweep({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final x = -1.4 + progress * 2.8;
    return Opacity(
      opacity: 0.28,
      child: Transform.translate(
        offset: Offset(x * 160, 0),
        child: Transform.rotate(
          angle: -0.38,
          child: Align(
            alignment: Alignment.center,
            child: Container(
              width: 64,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0),
                    Colors.white.withValues(alpha: 0.28),
                    Colors.white.withValues(alpha: 0),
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

class _CopilotEntrance extends StatelessWidget {
  const _CopilotEntrance({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 520 + index * 45),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - value)),
          child: Transform.scale(
            scale: 0.985 + value * 0.015,
            alignment: Alignment.topCenter,
            child: child,
          ),
        ),
      ),
      child: RepaintBoundary(child: child),
    );
  }
}

class _InsightsHeader extends StatelessWidget {
  const _InsightsHeader({required this.animationValue});

  final double animationValue;

  @override
  Widget build(BuildContext context) {
    final pulse = (math.sin(animationValue * math.pi * 2) + 1) / 2;
    return Row(
      children: [
        _CopilotBeaconIcon(
          pulse: pulse,
          child: Transform.scale(
            scale: 1 + pulse * 0.045,
            child: const PremiumIconSurface(
              icon: Icons.health_and_safety_rounded,
              color: AppColors.brand,
              foreground: Colors.white,
              size: 44,
              iconSize: 23,
              radius: 17,
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Health Copilot',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 19,
                  letterSpacing: 0,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Predictive care intelligence',
                style: TextStyle(
                  color: AppColors.slate,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.text.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: AppColors.text.withValues(alpha: 0.14),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PulseDot(color: AppColors.brandSoft),
              SizedBox(width: 7),
              Text(
                'Offline',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CopilotProfile {
  const _CopilotProfile({
    required this.score,
    required this.scoreLabel,
    required this.scoreColor,
    required this.primaryRiskColor,
    required this.riskValues,
    required this.dataQuality,
    required this.sourceCount,
    required this.recommendations,
    required this.milestones,
    required this.latestHb,
    required this.previousHb,
    required this.averageHb,
    required this.nextLabDate,
    required this.nextFollowUpDate,
  });

  final int score;
  final String scoreLabel;
  final Color scoreColor;
  final Color primaryRiskColor;
  final List<_RadarMetric> riskValues;
  final List<_QualityMetric> dataQuality;
  final int sourceCount;
  final List<String> recommendations;
  final List<String> milestones;
  final double? latestHb;
  final double? previousHb;
  final double? averageHb;
  final DateTime? nextLabDate;
  final DateTime? nextFollowUpDate;

  factory _CopilotProfile.fromRecords({
    required CareIntelligenceSnapshot intelligence,
    required List<Transfusion> transfusions,
    required List<LabReport> labs,
    required List<SymptomEntry> symptoms,
    required List<Medicine> medicines,
    required List<DoseHistoryEntry> doseHistory,
    required List<GrowthRecord> growthRecords,
    required List<HospitalVisit> hospitalVisits,
    required DateTime? nextExpected,
    required NextExpectedSource nextSource,
  }) {
    final hbRecords = [
      ...transfusions
          .where((e) => e.hemoglobin > 0)
          .map((e) => (date: e.date, hb: e.hemoglobin)),
      ...labs
          .where((e) => e.hemoglobin > 0)
          .map((e) => (date: e.date, hb: e.hemoglobin)),
    ]..sort((a, b) => b.date.compareTo(a.date));
    final latestHb = hbRecords.isEmpty ? null : hbRecords.first.hb;
    final previousHb = hbRecords.length < 2 ? null : hbRecords[1].hb;
    final averageHb = hbRecords.isEmpty
        ? null
        : hbRecords.fold<double>(0, (sum, e) => sum + e.hb) / hbRecords.length;
    final ferritinRecords = labs.where((e) => e.ferritin != null).length;
    final enabledMeds = medicines.where((e) => e.enabled).length;
    final nextFollowUp =
        hospitalVisits
            .map((e) => e.nextFollowUp)
            .whereType<DateTime>()
            .where((date) => !date.isBefore(DateTime.now()))
            .toList()
          ..sort();
    final sortedLabs = labs.toList()..sort((a, b) => b.date.compareTo(a.date));
    final nextLabDate = sortedLabs.firstOrNull?.date.add(
      const Duration(days: 30),
    );

    final cycleRisk = _urgencyLevel(intelligence.emergencyEscalation) / 5;
    final hbRisk = _hbRiskLevel(intelligence.patterns.lowHbRisk);
    final ferritinRisk = _ferritinLevel(intelligence.patterns.ferritinTrend);
    final adherenceRisk = intelligence.adherence.totalDoses == 0
        ? 0.18
        : (1 - intelligence.adherence.adherencePercent / 100).clamp(0.0, 1.0);
    final symptomRisk = symptoms.isEmpty
        ? 0.16
        : (symptoms.map((e) => e.severity).reduce(math.max) / 3).clamp(
            0.0,
            1.0,
          );
    final visitRisk = hospitalVisits.isEmpty
        ? 0.18
        : (hospitalVisits.where((e) {
                    final days = DateTime.now().difference(e.date).inDays;
                    return days <= 30;
                  }).length /
                  3)
              .clamp(0.0, 1.0);

    var score = 100;
    score -= (cycleRisk * 17).round();
    score -= (hbRisk * 19).round();
    score -= (ferritinRisk * 13).round();
    score -= (adherenceRisk * 16).round();
    score -= (symptomRisk * 11).round();
    if (intelligence.cyclePrediction == null) score -= 8;
    if (hbRecords.length < 2) score -= 8;
    if (ferritinRecords < 2) score -= 5;
    score = score.clamp(0, 100);
    final scoreColor = _scoreColor(score);

    final recommendations = <String>[
      ...intelligence.caregiverSummaries,
      ...intelligence.insights.map(_professionalInsightText),
    ];
    if (intelligence.cyclePrediction == null && transfusions.length < 2) {
      recommendations.add(
        'Log at least two transfusions to unlock cycle prediction.',
      );
    } else if (intelligence.cyclePrediction != null && nextExpected != null) {
      final prediction = intelligence.cyclePrediction!;
      if (nextSource == NextExpectedSource.userSchedule) {
        recommendations.add(
          'Your transfusion schedule: ${DateFormat.MMMd().format(nextExpected)}.',
        );
        recommendations.add(
          'AI prediction from ${prediction.supportingRecords} stored records: ${DateFormat.MMMd().format(prediction.expectedDate)}.',
        );
      } else {
        recommendations.add(
          'Expected transfusion window: ${DateFormat.MMMd().format(nextExpected)} (${nextSource.label}) from ${prediction.supportingRecords} stored records.',
        );
      }
    }
    if (hbRecords.length < 2) {
      recommendations.add(
        'Add another Hb result to detect movement over time.',
      );
    } else if (latestHb != null && previousHb != null) {
      final delta = latestHb - previousHb;
      recommendations.add(
        'Hb changed ${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)} g/dL since the previous record.',
      );
    }
    if (ferritinRecords < 3) {
      recommendations.add(
        'Add ferritin labs to strengthen iron-load trend analysis.',
      );
    }
    if (enabledMeds > 0 && intelligence.adherence.totalDoses == 0) {
      recommendations.add(
        'Mark medicine doses to unlock adherence intelligence.',
      );
    }
    if (growthRecords.isEmpty) {
      recommendations.add(
        'Add growth records to monitor caregiver-visible development trends.',
      );
    }
    if (hospitalVisits.isEmpty) {
      recommendations.add(
        'Add hospital visits or follow up appointments for a complete care timeline.',
      );
    }

    final milestones = <String>[];
    if (transfusions.length >= 2) milestones.add('Cycle learner active');
    if (hbRecords.length >= 3) milestones.add('Hb trend established');
    if (ferritinRecords >= 3) milestones.add('Ferritin trend unlocked');
    if (intelligence.adherence.totalDoses >= 7 &&
        intelligence.adherence.adherencePercent >= 90) {
      milestones.add('Strong medicine adherence');
    }
    if (growthRecords.length >= 2) milestones.add('Growth tracking started');
    if (hospitalVisits.any((e) => e.nextFollowUp != null)) {
      milestones.add('Follow-up plan recorded');
    }

    final dataQuality = [
      _QualityMetric('Transfusions', transfusions.length, 2),
      _QualityMetric('Hb records', hbRecords.length, 3),
      _QualityMetric('Ferritin', ferritinRecords, 3),
      _QualityMetric('Dose history', doseHistory.length, 7),
      _QualityMetric('Symptoms', symptoms.length, 2),
      _QualityMetric('Growth', growthRecords.length, 2),
      _QualityMetric('Visits', hospitalVisits.length, 1),
    ];
    final primaryRisk = [
      cycleRisk,
      hbRisk,
      ferritinRisk,
      adherenceRisk,
      symptomRisk,
      visitRisk,
    ].reduce(math.max);

    return _CopilotProfile(
      score: score,
      scoreLabel: _scoreLabel(score),
      scoreColor: scoreColor,
      primaryRiskColor: _riskScaleColor(primaryRisk),
      riskValues: [
        _RadarMetric('Cycle', cycleRisk, _riskScaleColor(cycleRisk)),
        _RadarMetric('Hb', hbRisk, _riskScaleColor(hbRisk)),
        _RadarMetric('Ferritin', ferritinRisk, _riskScaleColor(ferritinRisk)),
        _RadarMetric('Meds', adherenceRisk, _riskScaleColor(adherenceRisk)),
        _RadarMetric('Symptoms', symptomRisk, _riskScaleColor(symptomRisk)),
        _RadarMetric('Visits', visitRisk, _riskScaleColor(visitRisk)),
      ],
      dataQuality: dataQuality,
      sourceCount:
          transfusions.length +
          labs.length +
          symptoms.length +
          doseHistory.length +
          growthRecords.length +
          hospitalVisits.length,
      recommendations: recommendations.toSet().take(5).toList(),
      milestones: milestones,
      latestHb: latestHb,
      previousHb: previousHb,
      averageHb: averageHb,
      nextLabDate: nextLabDate,
      nextFollowUpDate: nextFollowUp.isEmpty ? null : nextFollowUp.first,
    );
  }
}

class _RadarMetric {
  const _RadarMetric(this.label, this.value, this.color);

  final String label;
  final double value;
  final Color color;
}

class _QualityMetric {
  const _QualityMetric(this.label, this.count, this.target);

  final String label;
  final int count;
  final int target;

  double get progress => target == 0 ? 1 : (count / target).clamp(0.0, 1.0);
}

class _HealthScoreHero extends StatelessWidget {
  const _HealthScoreHero({required this.profile, required this.animationValue});

  final _CopilotProfile profile;
  final double animationValue;

  @override
  Widget build(BuildContext context) {
    final pulse = (math.sin(animationValue * math.pi * 2) + 1) / 2;
    final attention = profile.primaryRiskColor == AppColors.red;
    return AnimatedScale(
      scale: attention ? 1 + pulse * 0.008 : 1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.lerp(
              Alignment.topLeft,
              Alignment.centerLeft,
              pulse,
            )!,
            end: Alignment.lerp(
              Alignment.bottomRight,
              Alignment.centerRight,
              pulse,
            )!,
            colors: [
              AppColors.brandDeep,
              AppColors.brand,
              Color.lerp(AppColors.blue, profile.scoreColor, 0.45)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: profile.scoreColor.withValues(alpha: 0.20 + pulse * 0.06),
              blurRadius: 28 + pulse * 8,
              offset: Offset(0, 14 + pulse * 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              top: -18 + pulse * 6,
              right: -20,
              child: const _FloatingGlassHighlight(
                color: Colors.white,
                size: 104,
                opacity: 0.15,
              ),
            ),
            Row(
              children: [
                _ProgressRing(
                  progress: profile.score / 100,
                  color: Colors.white,
                  center: _CountUpText(
                    value: profile.score,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Unified Health Score',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _MorphingStatusChip(
                            label: profile.scoreLabel,
                            color: Colors.white,
                            foreground: profile.scoreColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${profile.sourceCount} local records analyzed',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.86),
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),
                      _RiskMeter(
                        level: profile.score / 100,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PredictiveTimelineCard extends StatelessWidget {
  const _PredictiveTimelineCard({
    required this.prediction,
    required this.nextLabDate,
    required this.nextFollowUpDate,
    required this.timelineColor,
  });

  final CyclePrediction? prediction;
  final DateTime? nextLabDate;
  final DateTime? nextFollowUpDate;
  final Color timelineColor;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MedicineProvider>();
    final nextExpected = provider.nextExpectedDate;
    final items = <_TimelineItem>[
      _TimelineItem(
        icon: Icons.water_drop_rounded,
        label: 'Transfusion',
        value: nextExpected == null
            ? (prediction == null
                  ? 'Needs 2+ records'
                  : DateFormat.MMMd().format(prediction!.expectedDate))
            : DateFormat.MMMd().format(nextExpected),
        color: nextExpected == null
            ? (prediction == null
                  ? AppColors.slate
                  : _urgencyColor(prediction!.urgency))
            : _urgencyColor(prediction?.urgency ?? CareUrgency.stable),
      ),
      _TimelineItem(
        icon: Icons.science_rounded,
        label: 'Lab check',
        value: nextLabDate == null
            ? 'Add lab record'
            : DateFormat.MMMd().format(nextLabDate!),
        color: nextLabDate == null ? AppColors.slate : AppColors.blue,
      ),
      _TimelineItem(
        icon: Icons.local_hospital_rounded,
        label: 'Follow-up',
        value: nextFollowUpDate == null
            ? 'No visit date'
            : DateFormat.MMMd().format(nextFollowUpDate!),
        color: nextFollowUpDate == null ? AppColors.slate : AppColors.brand,
      ),
    ];
    return _GlassSection(
      icon: Icons.event_available_rounded,
      title: 'Predictive Timeline',
      subtitle: 'Upcoming windows from stored records',
      color: timelineColor,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            Expanded(
              child: _TimelineNode(item: items[i], index: i),
            ),
            if (i != items.length - 1)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: 520 + i * 110),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => Container(
                  width: 20 * value,
                  height: 2,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: AppColors.muted.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TimelineItem {
  const _TimelineItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
}

class _TimelineNode extends StatelessWidget {
  const _TimelineNode({required this.item, required this.index});

  final _TimelineItem item;
  final int index;

  @override
  Widget build(BuildContext context) {
    final empty = item.color == AppColors.slate;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 560 + index * 120),
      curve: Curves.easeOutBack,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - value)),
          child: Transform.scale(scale: 0.92 + value * 0.08, child: child),
        ),
      ),
      child: Column(
        children: [
          _PulsingIconTile(
            icon: item.icon,
            color: item.color,
            pulse: !empty && index == 0,
          ),
          const SizedBox(height: 8),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.slate,
              fontWeight: FontWeight.w900,
              fontSize: 10.5,
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: Text(
              item.value,
              key: ValueKey(item.value),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: item.color,
                fontWeight: FontWeight.w900,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RiskRadarCard extends StatelessWidget {
  const _RiskRadarCard({required this.profile});

  final _CopilotProfile profile;

  @override
  Widget build(BuildContext context) {
    return _GlassSection(
      icon: Icons.radar_rounded,
      title: 'Dynamic Risk Radar',
      subtitle: 'Green, yellow, orange, and red states adapt locally',
      color: profile.primaryRiskColor,
      child: Row(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => SizedBox(
              width: 142,
              height: 142,
              child: CustomPaint(
                painter: _RiskRadarPainter(
                  metrics: profile.riskValues,
                  reveal: value,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: profile.riskValues
                  .map(
                    (metric) => _TrendChip(
                      icon: Icons.circle_rounded,
                      label: '${metric.label} ${(metric.value * 100).round()}%',
                      color: metric.color,
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _RiskRadarPainter extends CustomPainter {
  const _RiskRadarPainter({required this.metrics, required this.reveal});

  final List<_RadarMetric> metrics;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    if (metrics.isEmpty) return;
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) * 0.40;
    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppColors.slate.withValues(alpha: 0.16);
    for (final scale in const [0.33, 0.66, 1.0]) {
      canvas.drawCircle(center, radius * scale, gridPaint);
    }
    final fill = Path();
    for (var i = 0; i < metrics.length; i++) {
      final angle = -math.pi / 2 + (math.pi * 2 * i / metrics.length);
      final revealedValue = metrics[i].value.clamp(0, 1) * reveal;
      final point = Offset(
        center.dx + math.cos(angle) * radius * revealedValue,
        center.dy + math.sin(angle) * radius * revealedValue,
      );
      if (i == 0) {
        fill.moveTo(point.dx, point.dy);
      } else {
        fill.lineTo(point.dx, point.dy);
      }
      canvas.drawLine(
        center,
        Offset(
          center.dx + math.cos(angle) * radius,
          center.dy + math.sin(angle) * radius,
        ),
        gridPaint,
      );
    }
    fill.close();
    final risk = metrics.map((e) => e.value).reduce(math.max);
    final color = _riskScaleColor(risk);
    canvas.drawPath(
      fill,
      Paint()
        ..color = color.withValues(alpha: 0.18 * reveal)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      fill,
      Paint()
        ..color = color
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _RiskRadarPainter oldDelegate) =>
      oldDelegate.metrics != metrics || oldDelegate.reveal != reveal;
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.title,
    required this.color,
    required this.items,
  });

  final String title;
  final Color color;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return _PremiumInsightCard(
      icon: Icons.auto_awesome_rounded,
      title: 'Personalized',
      status: title,
      color: color,
      child: items.isEmpty
          ? _EmptyMotionRow(
              text: 'Add more stored records to generate recommendations.',
              color: color,
            )
          : Column(
              children: items
                  .map((text) => _InsightDetailRow(text: text))
                  .toList(),
            ),
    );
  }
}

class _DataQualityCard extends StatelessWidget {
  const _DataQualityCard({required this.profile});

  final _CopilotProfile profile;

  @override
  Widget build(BuildContext context) {
    final ready = profile.dataQuality.where((e) => e.progress >= 1).length;
    return _PremiumInsightCard(
      icon: Icons.dataset_rounded,
      title: 'Data Quality',
      status: '$ready/${profile.dataQuality.length} sources ready',
      color: ready >= 4 ? AppColors.brand : AppColors.orange,
      child: Column(
        children: profile.dataQuality
            .map(
              (metric) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 82,
                      child: Text(
                        metric.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.slate,
                          fontWeight: FontWeight.w800,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _RiskMeter(
                        level: metric.progress,
                        color: metric.progress >= 1
                            ? AppColors.brand
                            : AppColors.orange,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      '${metric.count}',
                      style: const TextStyle(
                        color: AppColors.text,
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _TrendDetectionCard extends StatelessWidget {
  const _TrendDetectionCard({
    required this.intelligence,
    required this.avgHb,
    required this.latestHb,
    required this.previousHb,
  });

  final CareIntelligenceSnapshot intelligence;
  final double? avgHb;
  final double? latestHb;
  final double? previousHb;

  @override
  Widget build(BuildContext context) {
    final delta = latestHb == null || previousHb == null
        ? null
        : latestHb! - previousHb!;
    final deltaValue = delta;
    final color = deltaValue == null
        ? AppColors.slate
        : deltaValue >= 0
        ? AppColors.brand
        : AppColors.orange;
    return _PremiumInsightCard(
      icon: Icons.trending_up_rounded,
      title: 'Trend Detection',
      status: intelligence.cyclePrediction?.trend == CycleTrend.unknown
          ? 'Learning'
          : _cycleTrendLabel(intelligence.cyclePrediction?.trend),
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TrendChip(
            icon: deltaValue == null
                ? Icons.hourglass_empty_rounded
                : deltaValue >= 0
                ? Icons.trending_up_rounded
                : Icons.trending_down_rounded,
            label: deltaValue == null
                ? 'Hb needs 2 records'
                : 'Hb ${deltaValue >= 0 ? '+' : ''}${deltaValue.toStringAsFixed(1)}',
            color: color,
          ),
          const SizedBox(height: 10),
          Text(
            avgHb == null
                ? 'Add Hb records to reveal movement.'
                : 'Average Hb from stored records: ${avgHb!.toStringAsFixed(1)} g/dL.',
            style: const TextStyle(
              color: AppColors.slate,
              fontWeight: FontWeight.w800,
              fontSize: 11.5,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          _RiskMeter(
            level: deltaValue == null
                ? 0.18
                : deltaValue.abs().clamp(0.0, 2.0) / 2,
            color: color,
          ),
        ],
      ),
    );
  }
}

class _MilestoneCard extends StatelessWidget {
  const _MilestoneCard({required this.profile});

  final _CopilotProfile profile;

  @override
  Widget build(BuildContext context) {
    final items = profile.milestones.isEmpty
        ? const ['Log more records to unlock milestones.']
        : profile.milestones;
    return _PremiumInsightCard(
      icon: Icons.verified_rounded,
      title: 'Milestones',
      status: '${profile.milestones.length} achieved',
      color: profile.milestones.isEmpty ? AppColors.slate : AppColors.brand,
      child: profile.milestones.isEmpty
          ? const _EmptyMotionRow(
              text: 'Log more records to unlock milestones.',
              color: AppColors.slate,
            )
          : Column(
              children: items
                  .take(4)
                  .map(
                    (text) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.brand,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              text,
                              style: const TextStyle(
                                color: AppColors.slate,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
    );
  }
}

class _HealthSourceStrip extends StatelessWidget {
  const _HealthSourceStrip({required this.profile});

  final _CopilotProfile profile;

  @override
  Widget build(BuildContext context) {
    return _GlassSection(
      icon: Icons.privacy_tip_rounded,
      title: 'Private Analysis Layer',
      subtitle:
          '${profile.sourceCount} stored records · no cloud inference · no invented data',
      color: profile.scoreColor,
      child: _RiskMeter(level: profile.score / 100, color: profile.scoreColor),
    );
  }
}

class _GlassSection extends StatelessWidget {
  const _GlassSection({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 20,
            spreadRadius: -12,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PremiumIconSurface(
                icon: icon,
                color: color,
                size: 34,
                iconSize: 19,
                radius: 13,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.slate,
                        fontWeight: FontWeight.w800,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          child,
        ],
      ),
    );
  }
}

class _CopilotBeaconIcon extends StatelessWidget {
  const _CopilotBeaconIcon({required this.pulse, required this.child});

  final double pulse;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 58,
    height: 58,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Transform.rotate(
          angle: pulse * math.pi * 2,
          child: CustomPaint(
            size: const Size.square(56),
            painter: _CopilotBeaconPainter(pulse),
          ),
        ),
        Container(
          width: 52 + pulse * 4,
          height: 52 + pulse * 4,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.brand.withValues(alpha: 0.12 + pulse * 0.08),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

class _CopilotBeaconPainter extends CustomPainter {
  const _CopilotBeaconPainter(this.pulse);

  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 2;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = SweepGradient(
        colors: [
          AppColors.brand.withValues(alpha: 0.0),
          AppColors.brand.withValues(alpha: 0.40),
          AppColors.cyan.withValues(alpha: 0.26),
          AppColors.brand.withValues(alpha: 0.0),
        ],
        stops: const [0, 0.36, 0.62, 1],
      ).createShader(Offset.zero & size);
    canvas.drawCircle(center, radius, ring);

    final scan = Paint()
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..color = AppColors.brandSoft.withValues(alpha: 0.50 + pulse * 0.20);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - 5),
      -math.pi / 2,
      math.pi * (0.34 + pulse * 0.08),
      false,
      scan,
    );
  }

  @override
  bool shouldRepaint(covariant _CopilotBeaconPainter oldDelegate) =>
      oldDelegate.pulse != pulse;
}

class _PremiumInsightCard extends StatefulWidget {
  const _PremiumInsightCard({
    required this.icon,
    required this.title,
    required this.status,
    required this.color,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String status;
  final Color color;
  final Widget child;

  @override
  State<_PremiumInsightCard> createState() => _PremiumInsightCardState();
}

class _PremiumInsightCardState extends State<_PremiumInsightCard> {
  bool _pressed = false;
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        AppHaptics.selection();
        setState(() {
          _pressed = false;
          _open = !_open;
        });
      },
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1,
        duration: const Duration(milliseconds: 190),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(13),
          constraints: BoxConstraints(minHeight: _open ? 158 : 92),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.98),
                Color.lerp(Colors.white, widget.color, 0.08)!,
              ],
            ),
            border: Border.all(
              color: widget.color.withValues(
                alpha: _pressed || !_open ? 0.34 : 0.18,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: _pressed ? 0.16 : 0.10),
                blurRadius: _pressed ? 16 : 24,
                spreadRadius: -10,
                offset: Offset(0, _pressed ? 8 : 13),
              ),
            ],
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _PulsingIconTile(
                      icon: widget.icon,
                      color: widget.color,
                      pulse: widget.color == AppColors.red,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.slate,
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 280),
                            child: Text(
                              widget.status,
                              key: ValueKey(widget.status),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: widget.color,
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: widget.color,
                      ),
                    ),
                  ],
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 360),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: _open
                      ? Padding(
                          key: const ValueKey('open-card'),
                          padding: const EdgeInsets.only(top: 13),
                          child: widget.child,
                        )
                      : const SizedBox.shrink(key: ValueKey('closed-card')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClinicalInsightChips extends StatelessWidget {
  const _ClinicalInsightChips({
    required this.insights,
    required this.expanded,
    required this.onTap,
  });

  final List<String> insights;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: expanded ? 0.96 : 0.92),
          borderRadius: BorderRadius.circular(expanded ? 20 : 18),
          border: Border.all(
            color: AppColors.brand.withValues(alpha: expanded ? 0.24 : 0.16),
          ),
          boxShadow: expanded
              ? [
                  BoxShadow(
                    color: AppColors.brand.withValues(alpha: 0.08),
                    blurRadius: 18,
                    spreadRadius: -10,
                    offset: const Offset(0, 10),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Why this insight?',
                  style: TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
                const Spacer(),
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: AppColors.slate,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: insights
                  .map(
                    (text) =>
                        _InsightChip(text: _professionalInsightText(text)),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightChip extends StatelessWidget {
  const _InsightChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, value, child) => Transform.scale(
        scale: 0.96 + value * 0.04,
        child: Opacity(opacity: value.clamp(0.0, 1.0), child: child),
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.brand.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.brand.withValues(alpha: 0.12)),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.brandDeep,
            fontWeight: FontWeight.w900,
            fontSize: 11,
          ),
        ),
      ),
    );
  }
}

class _InsightDetailRow extends StatelessWidget {
  const _InsightDetailRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(8 * (1 - value), 0),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 3),
              child: _PulseDot(color: AppColors.brand),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: AppColors.slate,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PulsingIconTile extends StatefulWidget {
  const _PulsingIconTile({
    required this.icon,
    required this.color,
    this.pulse = false,
  });

  final IconData icon;
  final Color color;
  final bool pulse;

  @override
  State<_PulsingIconTile> createState() => _PulsingIconTileState();
}

class _PulsingIconTileState extends State<_PulsingIconTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    if (widget.pulse) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _PulsingIconTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulse && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.pulse && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final glow = widget.pulse
            ? (math.sin(_controller.value * math.pi * 2) + 1) / 2
            : 0.0;
        return PremiumIconSurface(
          icon: widget.icon,
          color: widget.color,
          size: 38,
          iconSize: 20,
          radius: 15,
          pulseGlow: glow,
        );
      },
    );
  }
}

class _MorphingStatusChip extends StatelessWidget {
  const _MorphingStatusChip({
    required this.label,
    required this.color,
    required this.foreground,
  });

  final String label;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: foreground.withValues(alpha: 0.18),
            blurRadius: 14,
            spreadRadius: -8,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        child: Text(
          label,
          key: ValueKey(label),
          style: TextStyle(
            color: foreground,
            fontWeight: FontWeight.w900,
            fontSize: 11,
          ),
        ),
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.color});

  final Color color;

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(_controller),
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: widget.color.withValues(alpha: 0.36),
              blurRadius: 8,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({
    required this.progress,
    required this.color,
    required this.center,
  });

  final double progress;
  final Color color;
  final Widget center;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: progress.clamp(0, 1)),
      duration: const Duration(milliseconds: 850),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => SizedBox(
        width: 66,
        height: 66,
        child: CustomPaint(
          painter: _RingPainter(progress: value, color: color),
          child: Center(child: center),
        ),
      ),
    );
  }
}

class _CountUpText extends StatelessWidget {
  const _CountUpText({required this.value, required this.style});

  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 950),
      curve: Curves.easeOutCubic,
      builder: (context, animatedValue, _) =>
          Text(animatedValue.round().toString(), style: style),
    );
  }
}

class _ShimmerOverlay extends StatefulWidget {
  const _ShimmerOverlay({required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<_ShimmerOverlay> createState() => _ShimmerOverlayState();
}

class _ShimmerOverlayState extends State<_ShimmerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (widget.enabled) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _ShimmerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.enabled && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) {
          final shimmerWidth = rect.width * 0.35;
          final dx =
              -shimmerWidth +
              (rect.width + shimmerWidth * 2) * _controller.value;
          return LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.34),
              Colors.white.withValues(alpha: 0),
            ],
            stops: const [0, 0.5, 1],
          ).createShader(Rect.fromLTWH(dx, 0, shimmerWidth, rect.height));
        },
        child: child,
      ),
    );
  }
}

class _EmptyMotionRow extends StatelessWidget {
  const _EmptyMotionRow({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return _ShimmerOverlay(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PulsingIconTile(
            icon: Icons.add_chart_rounded,
            color: color,
            pulse: true,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                text,
                style: const TextStyle(
                  color: AppColors.slate,
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  height: 1.25,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 5;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = AppColors.muted.withValues(alpha: 0.18);
    final active = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [color.withValues(alpha: 0.35), color],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, track);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      active,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _RiskMeter extends StatelessWidget {
  const _RiskMeter({required this.level, required this.color});

  final double level;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: level.clamp(0, 1)),
      duration: const Duration(milliseconds: 780),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => _ShimmerOverlay(
        enabled: value < 0.24,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Stack(
            children: [
              Container(
                height: 10,
                color: AppColors.muted.withValues(alpha: 0.16),
              ),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 10,
                      color: AppColors.brand.withValues(alpha: 0.08),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 10,
                      color: AppColors.orange.withValues(alpha: 0.07),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 10,
                      color: AppColors.red.withValues(alpha: 0.06),
                    ),
                  ),
                ],
              ),
              FractionallySizedBox(
                widthFactor: value,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  height: 10,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color.lerp(color, Colors.white, 0.22) ?? color,
                        color,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.24),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrendChip extends StatelessWidget {
  const _TrendChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 12,
            spreadRadius: -8,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PremiumGlyph(icon: icon, color: color, size: 14),
            const SizedBox(width: 5),
            Flexible(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  label,
                  key: ValueKey(label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _scoreColor(int score) {
  if (score >= 82) return AppColors.brand;
  if (score >= 66) return const Color(0xFFEAB308);
  if (score >= 48) return AppColors.orange;
  return AppColors.red;
}

String _scoreLabel(int score) {
  if (score >= 82) return 'Strong';
  if (score >= 66) return 'Watchful';
  if (score >= 48) return 'Needs attention';
  return 'High priority';
}

Color _riskScaleColor(double value) {
  if (value < 0.34) return AppColors.brand;
  if (value < 0.58) return const Color(0xFFEAB308);
  if (value < 0.78) return AppColors.orange;
  return AppColors.red;
}

String _cycleTrendLabel(CycleTrend? trend) {
  switch (trend) {
    case CycleTrend.stable:
      return 'Cycle Stable';
    case CycleTrend.becomingMoreFrequent:
      return 'Shortening Cycle';
    case CycleTrend.becomingLessFrequent:
      return 'Extending Cycle';
    case CycleTrend.unknown:
    case null:
      return 'Learning';
  }
}

double _hbRiskLevel(LowHbRiskLevel risk) {
  switch (risk) {
    case LowHbRiskLevel.low:
      return 0.28;
    case LowHbRiskLevel.moderate:
      return 0.58;
    case LowHbRiskLevel.elevated:
      return 0.92;
    case LowHbRiskLevel.unknown:
      return 0.14;
  }
}

double _ferritinLevel(FerritinTrend trend) {
  switch (trend) {
    case FerritinTrend.stable:
      return 0.35;
    case FerritinTrend.rising:
      return 0.72;
    case FerritinTrend.falling:
      return 0.42;
    case FerritinTrend.elevatedRecently:
      return 0.90;
    case FerritinTrend.unknown:
      return 0.16;
  }
}

int _urgencyLevel(CareUrgency urgency) {
  switch (urgency) {
    case CareUrgency.stable:
      return 1;
    case CareUrgency.approaching:
      return 2;
    case CareUrgency.dueSoon:
      return 3;
    case CareUrgency.delayed:
      return 4;
    case CareUrgency.criticalAttention:
      return 5;
  }
}

String _professionalInsightText(String text) {
  return text
      .replaceAll('Pattern detected:', 'Local pattern:')
      .replaceAll(
        'low Hb risk has been elevated recently.',
        'Hb risk is elevated recently.',
      )
      .replaceAll(
        'transfusions are becoming more frequent.',
        'transfusion intervals are shortening.',
      )
      .replaceAll(
        'transfusions are becoming less frequent.',
        'transfusion intervals are extending.',
      )
      .replaceAll(
        'Tracking incomplete recently; prediction confidence is lower.',
        'Recent tracking is incomplete; confidence is reduced.',
      )
      .replaceAll(
        'Ferritin trend remained elevated recently.',
        'Ferritin remains elevated in recent records.',
      );
}

Color _urgencyColor(CareUrgency urgency) {
  switch (urgency) {
    case CareUrgency.stable:
      return AppColors.brand;
    case CareUrgency.approaching:
    case CareUrgency.dueSoon:
      return AppColors.orange;
    case CareUrgency.delayed:
    case CareUrgency.criticalAttention:
      return AppColors.red;
  }
}

class _HbChart extends StatelessWidget {
  const _HbChart({required this.reports, required this.transfusions});
  final List<LabReport> reports;
  final List<Transfusion> transfusions;
  @override
  Widget build(BuildContext context) {
    final vals = [
      ...transfusions
          .where((e) => e.hemoglobin > 0)
          .map((e) => (date: e.date, hb: e.hemoglobin)),
      ...reports
          .where((e) => e.hemoglobin > 0)
          .map((e) => (date: e.date, hb: e.hemoglobin)),
    ]..sort((a, b) => a.date.compareTo(b.date));
    if (vals.length < 2) {
      return const EmptyState(
        icon: Icons.show_chart_rounded,
        title: 'Add 2+ Hb records',
        subtitle: 'Trends appear after multiple transfusions or lab reports',
      );
    }
    final visible = vals.length > 10 ? vals.sublist(vals.length - 10) : vals;
    final spots = visible
        .asMap()
        .entries
        .map((e) => FlSpot(e.key.toDouble(), e.value.hb))
        .toList();
    final latest = visible.last;
    final previous = visible.length > 1 ? visible[visible.length - 2] : null;
    final avgHb =
        visible.fold<double>(0, (sum, item) => sum + item.hb) / visible.length;
    final inRangeCount = visible
        .where((item) => item.hb >= 9.0 && item.hb <= 10.5)
        .length;
    final inRangePercent = inRangeCount / visible.length * 100;
    final delta = previous == null ? 0.0 : latest.hb - previous.hb;
    final minY = spots.map((e) => e.y).reduce((a, b) => a < b ? a : b);
    final maxY = spots.map((e) => e.y).reduce((a, b) => a > b ? a : b);
    final chartMinY = (minY - 0.8).clamp(0.0, 20.0).toDouble();
    final chartMaxY = (maxY + 0.8).clamp(chartMinY + 1.0, 20.0).toDouble();
    return RepaintBoundary(
      child: CustomCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hemoglobin Trend',
                        style: TextStyle(
                          color: AppColors.text,
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Latest clinical readings',
                        style: TextStyle(
                          color: AppColors.slate,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                _ValueBadge(
                  label: 'Latest Hb',
                  value: '${latest.hb.toStringAsFixed(1)} g/dL',
                  color: AppColors.brand,
                ),
              ],
            ),
            const SizedBox(height: 14),
            RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 720),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, 10 * (1 - value)),
                    child: child,
                  ),
                ),
                child: SizedBox(
                  height: 174,
                  child: LineChart(
                    LineChartData(
                      minY: chartMinY,
                      maxY: chartMaxY,
                      minX: 0,
                      maxX: (spots.length - 1).toDouble(),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipItems: (items) => items
                              .map(
                                (spot) => LineTooltipItem(
                                  '${spot.y.toStringAsFixed(1)} g/dL\n${DateFormat.MMMd().format(visible[spot.x.round()].date)}',
                                  const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: 1,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: const Color(
                            0xFFE2E8F0,
                          ).withValues(alpha: 0.72),
                          strokeWidth: 1,
                          dashArray: [5, 5],
                        ),
                      ),
                      rangeAnnotations: RangeAnnotations(
                        horizontalRangeAnnotations: [
                          HorizontalRangeAnnotation(
                            y1: 9.0,
                            y2: 10.5,
                            color: AppColors.brand.withValues(alpha: 0.075),
                          ),
                        ],
                      ),
                      extraLinesData: ExtraLinesData(
                        horizontalLines: [
                          HorizontalLine(
                            y: 9.0,
                            color: AppColors.brand.withValues(alpha: 0.28),
                            strokeWidth: 1,
                            dashArray: [4, 5],
                          ),
                          HorizontalLine(
                            y: 10.5,
                            color: AppColors.brand.withValues(alpha: 0.22),
                            strokeWidth: 1,
                            dashArray: [4, 5],
                          ),
                        ],
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 32,
                            interval: 1,
                            getTitlesWidget: (value, meta) => Text(
                              value.toStringAsFixed(0),
                              style: const TextStyle(
                                color: AppColors.slate,
                                fontWeight: FontWeight.w800,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 26,
                            interval: (spots.length / 3).ceilToDouble(),
                            getTitlesWidget: (value, meta) {
                              final index = value.round();
                              if (index < 0 || index >= visible.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  DateFormat.MMMd().format(visible[index].date),
                                  style: const TextStyle(
                                    color: AppColors.slate,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 10,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          gradient: const LinearGradient(
                            colors: [AppColors.brandDeep, AppColors.brand],
                          ),
                          barWidth: 3.5,
                          isCurved: true,
                          curveSmoothness: 0.42,
                          isStrokeCapRound: true,
                          dotData: FlDotData(
                            show: true,
                            getDotPainter: (spot, percent, bar, index) =>
                                FlDotCirclePainter(
                                  radius: index == spots.length - 1 ? 5 : 3.4,
                                  color: Colors.white,
                                  strokeColor: AppColors.brand,
                                  strokeWidth: index == spots.length - 1
                                      ? 3
                                      : 2.2,
                                ),
                          ),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                AppColors.brand.withValues(alpha: 0.18),
                                AppColors.brand.withValues(alpha: 0.02),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    duration: const Duration(milliseconds: 650),
                    curve: Curves.easeOutCubic,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _HbInsightSummary(
              averageHb: avgHb,
              delta: delta,
              inRangePercent: inRangePercent,
              latestDate: latest.date,
            ),
          ],
        ),
      ),
    );
  }
}

class _HbInsightSummary extends StatelessWidget {
  const _HbInsightSummary({
    required this.averageHb,
    required this.delta,
    required this.inRangePercent,
    required this.latestDate,
  });

  final double averageHb;
  final double delta;
  final double inRangePercent;
  final DateTime latestDate;

  @override
  Widget build(BuildContext context) {
    final trendColor = delta >= 0 ? AppColors.brand : AppColors.orange;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _ChartInsightPill(
          icon: Icons.monitor_heart_rounded,
          label: 'Avg Hb',
          value: '${averageHb.toStringAsFixed(1)} g/dL',
          color: AppColors.brand,
        ),
        _ChartInsightPill(
          icon: delta >= 0
              ? Icons.trending_up_rounded
              : Icons.trending_down_rounded,
          label: 'Change',
          value: '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)} g/dL',
          color: trendColor,
        ),
        _ChartInsightPill(
          icon: Icons.health_and_safety_rounded,
          label: 'Safe Range',
          value: '${inRangePercent.round()}%',
          color: AppColors.brand,
        ),
        _ChartInsightPill(
          icon: Icons.event_available_rounded,
          label: 'Latest',
          value: DateFormat.MMMd().format(latestDate),
          color: AppColors.blue,
        ),
      ],
    );
  }
}

class _ChartInsightPill extends StatelessWidget {
  const _ChartInsightPill({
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
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [color.withValues(alpha: 0.10), Colors.white],
      ),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: 0.13)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PremiumGlyph(icon: icon, color: color, size: 16, accent: color),
        const SizedBox(width: 6),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.text,
            fontWeight: FontWeight.w900,
            fontSize: 12,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.slate,
            fontWeight: FontWeight.w800,
            fontSize: 10,
          ),
        ),
      ],
    ),
  );
}

class _ValueBadge extends StatelessWidget {
  const _ValueBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: 0.16)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: 15,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.muted,
            fontWeight: FontWeight.w800,
            fontSize: 10,
          ),
        ),
      ],
    ),
  );
}

class _TransfusionTimelineCard extends StatelessWidget {
  const _TransfusionTimelineCard({
    required this.transfusion,
    required this.previous,
    required this.isLatest,
  });

  final Transfusion transfusion;
  final Transfusion? previous;
  final bool isLatest;

  @override
  Widget build(BuildContext context) {
    final interval = previous == null
        ? null
        : transfusion.date.difference(previous!.date).inDays.abs();
    final hbText = transfusion.hemoglobin == 0
        ? '-'
        : transfusion.hemoglobin.toStringAsFixed(1);
    final status = isLatest ? 'Latest' : 'Recorded';
    final intervalLabel = interval == null
        ? 'Baseline entry'
        : 'Cycle interval ${_intervalText(interval)}';
    final provider = context.watch<MedicineProvider>();
    final expected = isLatest ? provider.nextExpectedDate : null;
    final expectedSource = isLatest ? provider.nextExpectedSource : null;
    return CustomCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.brand.withValues(alpha: 0.16),
                      AppColors.brand.withValues(alpha: 0.10),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.brand.withValues(alpha: 0.12),
                  ),
                ),
                child: const Icon(
                  Icons.water_drop_rounded,
                  color: AppColors.brand,
                  size: 20,
                ),
              ),
              if (previous != null)
                Container(
                  width: 2,
                  height: 48,
                  margin: const EdgeInsets.only(top: 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.brand.withValues(alpha: 0.42),
                        const Color(0xFFE2E8F0),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        DateFormat.yMMMd().format(transfusion.date),
                        style: const TextStyle(
                          color: AppColors.text,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    _StatusBadge(label: status, active: isLatest),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  intervalLabel,
                  style: const TextStyle(
                    color: AppColors.slate,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MetricChip(label: 'Hb', value: '$hbText g/dL'),
                    _MetricChip(
                      label: 'Interval',
                      value: _intervalText(interval),
                    ),
                    _MetricChip(
                      label: 'Volume',
                      value: transfusion.volume == 0
                          ? '-'
                          : '${transfusion.volume} mL',
                    ),
                    if (expected != null)
                      _MetricChip(
                        label: expectedSource == NextExpectedSource.userSchedule
                            ? 'Your next'
                            : 'Next',
                        value: DateFormat.MMMd().format(expected),
                      ),
                  ],
                ),
                if (transfusion.hospital.trim().isNotEmpty) ...[
                  const SizedBox(height: 9),
                  Text(
                    transfusion.hospital,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.slate,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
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

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: (active ? AppColors.brand : AppColors.slate).withValues(
        alpha: 0.10,
      ),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(
        color: (active ? AppColors.brand : AppColors.slate).withValues(
          alpha: 0.14,
        ),
      ),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: active ? AppColors.brandDeep : AppColors.slate,
        fontWeight: FontWeight.w900,
        fontSize: 10,
      ),
    ),
  );
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFE2E8F0)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.muted,
            fontWeight: FontWeight.w900,
            fontSize: 10,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.text,
            fontWeight: FontWeight.w900,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

class _ActionIconButton extends StatelessWidget {
  const _ActionIconButton({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color.withValues(alpha: 0.09),
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 36,
        height: 36,
        child: PremiumIconSurface(
          icon: icon,
          color: color,
          size: 36,
          iconSize: 18,
          radius: 12,
        ),
      ),
    ),
  );
}

class _LabCard extends StatelessWidget {
  const _LabCard({required this.lab});
  final LabReport lab;
  @override
  Widget build(BuildContext context) => CustomCard(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.blue.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.blue.withValues(alpha: 0.12),
                ),
              ),
              child: const Icon(
                Icons.science_rounded,
                color: AppColors.blue,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Lab Report',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: AppColors.text,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat.yMMMd().format(lab.date),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            _ActionIconButton(
              icon: Icons.edit_rounded,
              color: AppColors.brand,
              onTap: () {
                AppHaptics.light();
                _showLabSheet(context, lab: lab);
              },
            ),
            const SizedBox(width: 8),
            _ActionIconButton(
              icon: Icons.delete_rounded,
              color: AppColors.red,
              onTap: () {
                AppHaptics.medium();
                context.read<MedicineProvider>().deleteLab(lab.id);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _MetricChip(
              label: 'Hb',
              value: lab.hemoglobin == 0
                  ? '-'
                  : '${lab.hemoglobin.toStringAsFixed(1)} g/dL',
            ),
            _MetricChip(
              label: 'Ferritin',
              value: lab.ferritin == null
                  ? '-'
                  : '${lab.ferritin!.toStringAsFixed(0)} ng/mL',
            ),
            _MetricChip(
              label: 'WBC',
              value: lab.wbc == null ? '-' : lab.wbc!.toStringAsFixed(1),
            ),
            _MetricChip(
              label: 'Platelets',
              value: lab.platelets?.toString() ?? '-',
            ),
          ],
        ),
      ],
    ),
  );
}

Future<void> _showLabSheet(BuildContext context, {LabReport? lab}) {
  final hb = TextEditingController(
    text: lab?.hemoglobin == 0 ? '' : lab?.hemoglobin.toString() ?? '',
  );
  final ferritin = TextEditingController(text: lab?.ferritin?.toString() ?? '');
  final wbc = TextEditingController(text: lab?.wbc?.toString() ?? '');
  final platelets = TextEditingController(
    text: lab?.platelets?.toString() ?? '',
  );
  final notes = TextEditingController(text: lab?.notes ?? '');
  var date = _safeLabDate(lab?.date);
  var saving = false;
  final sheet = showPremiumBottomSheet(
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
              Text(
                lab == null ? 'Add Lab Report' : 'Edit Lab Report',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                title: Text(DateFormat.yMMMd().format(date)),
                trailing: const Icon(Icons.calendar_month),
                onTap: () async {
                  AppHaptics.selection();
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now(),
                    initialDate: date,
                  );
                  if (picked != null) setModal(() => date = picked);
                },
              ),
              _ResponsiveFieldPair(
                first: TextField(
                  controller: hb,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Hemoglobin *'),
                ),
                second: TextField(
                  controller: ferritin,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Ferritin'),
                ),
              ),
              const SizedBox(height: 12),
              _ResponsiveFieldPair(
                first: TextField(
                  controller: wbc,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'WBC'),
                ),
                second: TextField(
                  controller: platelets,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Platelets'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notes,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                label: lab == null ? 'Add Report' : 'Save Changes',
                onPressed: () async {
                  if (saving) return;
                  final provider = context.read<MedicineProvider>();
                  setModal(() => saving = true);
                  try {
                    final item = lab == null
                        ? provider.newLab(
                            date: date,
                            hemoglobin: double.tryParse(hb.text) ?? 0,
                            ferritin: double.tryParse(ferritin.text),
                            wbc: double.tryParse(wbc.text),
                            platelets: int.tryParse(platelets.text),
                            notes: notes.text.trim(),
                          )
                        : lab.copyWith(
                            date: date,
                            hemoglobin: double.tryParse(hb.text) ?? 0,
                            ferritin: double.tryParse(ferritin.text),
                            wbc: double.tryParse(wbc.text),
                            platelets: int.tryParse(platelets.text),
                            notes: notes.text.trim(),
                          );
                    await provider.saveLab(item);
                    if (context.mounted) Navigator.pop(context);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Could not save report')),
                      );
                    }
                  } finally {
                    if (context.mounted) setModal(() => saving = false);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return sheet.whenComplete(() {
    hb.dispose();
    ferritin.dispose();
    wbc.dispose();
    platelets.dispose();
    notes.dispose();
  });
}

class _ResponsiveFieldPair extends StatelessWidget {
  const _ResponsiveFieldPair({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 340) {
        return Column(children: [first, const SizedBox(height: 12), second]);
      }
      return Row(
        children: [
          Expanded(child: first),
          const SizedBox(width: 12),
          Expanded(child: second),
        ],
      );
    },
  );
}

DateTime _safeLabDate(DateTime? value) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  if (value == null) return today;
  final date = DateTime(value.year, value.month, value.day);
  if (date.isAfter(today) || date.isBefore(DateTime(2000))) return today;
  return date;
}

String _intervalText(int? days) {
  if (days == null || days == 0) return '-';
  return days == 1 ? '1 day' : '$days days';
}
