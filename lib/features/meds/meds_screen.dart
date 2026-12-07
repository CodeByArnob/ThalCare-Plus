import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/providers/medicine_provider.dart';
import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/time_format.dart';
import '../../core/utils/medicine_schedule.dart';
import '../../shared/models/app_models.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/liquid_glass.dart';

const _colors = [
  0xFF059669,
  0xFFF97316,
  0xFF3B82F6,
  0xFF8B5CF6,
  0xFFEF4444,
  0xFF06B6D4,
  0xFFF59E0B,
  0xFFEC4899,
];
const _frequencies = [
  'Once daily',
  'Twice daily',
  'Three times daily',
  'Four times daily',
  'Weekly',
  'Custom Weekly',
  'As needed',
];

const _defaultTimesByFrequency = {
  'Once daily': ['09:00'],
  'Twice daily': ['09:00', '21:00'],
  'Three times daily': ['09:00', '14:00', '21:00'],
  'Four times daily': ['09:00', '13:00', '17:00', '21:00'],
};

List<String> _defaultTimesForFrequency(String frequency) {
  return List<String>.from(
    _defaultTimesByFrequency[frequency] ?? const ['09:00'],
  );
}

// ignore: unused_element
String _medicineScheduleText(Medicine medicine) {
  if (medicine.frequency == 'Custom Weekly') {
    if (medicine.weeklySchedule.isEmpty) return 'No days selected';
    return medicine.weeklySchedule
        .map(
          (slot) =>
              '${weekdayName(slot.weekday, short: true)} ${formatReminderTime(slot.time)}',
        )
        .join(' • ');
  }
  return formatReminderSchedule(medicine.times);
}

class DefaultMed {
  const DefaultMed(
    this.name,
    this.genericName,
    this.dosage,
    this.frequency,
    this.times,
    this.color,
    this.icon,
    this.notes,
  );

  /// The prescription-style name saved to the patient's medicine record.
  final String name;

  /// Generic reference shown below the familiar prescription name when known.
  final String? genericName;
  final String dosage, frequency, icon, notes;
  final List<String> times;
  final int color;

  String get displayName => '$name $dosage';

  String? get secondaryLabel =>
      genericName == null ? null : 'Generic: $genericName';
}

/// Display-only lookup for saved medicine cards: maps recognizable
/// brand/generic names to their generic label so saved cards continue to
/// present Bangladesh-patient familiar prescription-style labeling
/// ("Desferal 500 mg → Generic: Deferoxamine") without adding any new
/// persisted field or changing existing Medicine storage.
const _genericByMedicineName = <String, String>{
  'chelova': 'Deferasirox',
  'desferal': 'Deferoxamine',
  'deferasirox': 'Deferasirox',
  'deferoxamine': 'Deferoxamine',
  'defera': 'Deferiprone',
  'deferiprone': 'Deferiprone',
  'kelfer': 'Deferiprone',
  'thalidomide': 'Thalidomide',
  'hydrea': 'Hydroxyurea',
  'hydroxyurea': 'Hydroxyurea',
  'hydroxy carbamide': 'Hydroxyurea',
  'folic acid': 'Folic Acid',
  'vitamin b9': 'Folic Acid',
};

String? _genericForMedicineName(String name) {
  final key = name.trim().toLowerCase();
  if (key.isEmpty) return null;
  for (final entry in _genericByMedicineName.entries) {
    if (key.contains(entry.key)) return entry.value;
  }
  return null;
}

/// Built-in choices are presets only: after selection, users can edit every
/// field before the normal medicine save path is used.
const defaultMedicineLibrary = [
  DefaultMed(
    'Chelova',
    'Deferasirox',
    '250 mg',
    'Once daily',
    ['09:00'],
    0xFFF97316,
    'pill',
    'Take on empty stomach or with light meal.',
  ),
  DefaultMed(
    'Desferal',
    'Deferoxamine',
    '500 mg',
    'As needed',
    ['21:00'],
    0xFF3B82F6,
    'needle',
    'Subcutaneous infusion over 8-12 hours.',
  ),
  DefaultMed(
    'Defera',
    'Deferiprone',
    '500 mg',
    'Three times daily',
    ['09:00', '14:00', '21:00'],
    0xFF8B5CF6,
    'pill',
    'Take with food. Monitor neutrophil count.',
  ),
  DefaultMed(
    'Thalidomide',
    'Thalidomide',
    '50 mg',
    'Once daily',
    ['21:00'],
    0xFF0EA5E9,
    'pill',
    'Take exactly as prescribed. Strict birth defect precautions.',
  ),
  DefaultMed(
    'Hydrea',
    'Hydroxyurea',
    '500 mg',
    'Once daily',
    ['09:00'],
    0xFFEF4444,
    'pill',
    'Regular blood tests needed.',
  ),
  DefaultMed(
    'Folic Acid',
    'Folic Acid',
    '5 mg',
    'Once daily',
    ['09:00'],
    0xFF059669,
    'leaf',
    'Essential for red blood cell production.',
  ),
];

class MedsScreen extends StatelessWidget {
  const MedsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<MedicineProvider>();
    final active = data.medicines.where((m) => m.enabled).length;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          GradientHeader(
            kicker: 'Manage your',
            title: 'Medicines',
            action: _HeaderPlus(onTap: () => _showMedicineSheet(context)),
            stats: [
              StatChip(
                icon: Icons.medication_rounded,
                value: data.medicines.length.toString(),
                label: 'Total',
              ),
              StatChip(
                icon: Icons.check_circle_rounded,
                value: active.toString(),
                label: 'Active',
              ),
              StatChip(
                icon: Icons.pause_rounded,
                value: (data.medicines.length - active).toString(),
                label: 'Paused',
              ),
            ],
          ),
          ScreenShell(
            children: [
              if (data.shouldShowPermissionWarning)
                _PermissionWarningBanner(
                  notificationGranted:
                      data.permissionStatus?.isNotificationGranted ?? false,
                  exactAlarmGranted:
                      data.permissionStatus?.isExactAlarmGranted ?? false,
                  approximateFallbackActive:
                      data.areRemindersScheduledWithFallback,
                  isLoading: data.isMutating,
                  onFixTap: () => _handleFixPermissions(context, data),
                ),
              if (data.isBatteryOptimizationWarningVisible)
                _BatteryOptimizationBanner(
                  isLoading: data.isMutating,
                  onAllowTap: () =>
                      _handleBatteryOptimizationTap(context, data),
                ),
              _RemindersToggleCard(
                isEnabled: data.areRemindersActive,
                isActive: data.areRemindersActive,
                approximateFallbackActive:
                    data.areRemindersScheduledWithFallback,
                isLoading: data.isMutating,
                onToggle: (value) => _handleToggle(context, data, value),
              ),
              const SectionTitle('Quick Add'),
              const _QuickAddCarousel(),
              const SizedBox(height: 12),
              PrimaryButton(
                label: 'Add Custom Medicine',
                icon: Icons.add,
                onPressed: () => _showMedicineSheet(context),
              ),
              const SectionTitle('Your Medicines'),
              if (data.medicines.isNotEmpty) ...[
                _AdherenceSummaryCard(
                  percent: data.dashboardSummary.completionPercent,
                  taken: data.dashboardSummary.takenDoses,
                  total: data.dashboardSummary.totalDoses,
                  missed: data.dashboardSummary.skippedDoses,
                  improved: data.careIntelligence.adherence.improvedThisWeek,
                ),
                const SizedBox(height: 12),
              ],
              if (data.medicines.isEmpty)
                const EmptyState(
                  icon: Icons.medication_rounded,
                  title: 'No medicines yet',
                  subtitle:
                      'Tap a chip above to quick-add, or add a custom medicine',
                )
              else
                ...data.medicines.map((m) => _MedicineCard(medicine: m)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _handleToggle(
    BuildContext context,
    MedicineProvider data,
    bool value,
  ) async {
    if (data.isMutating) {
      debugPrint('[MedsScreen] Toggle ignored - operation in progress');
      return;
    }

    AppHaptics.selection();
    ScaffoldMessenger.of(context).clearSnackBars();

    if (value) {
      await _handleEnableReminders(context, data);
    } else {
      debugPrint('[MedsScreen] User toggled OFF reminders');
      await data.disableReminders();
    }
  }

  Future<void> _handleFixPermissions(
    BuildContext context,
    MedicineProvider data,
  ) async {
    if (data.isMutating) return;
    final status = data.permissionStatus;
    if ((status?.isNotificationGranted ?? false) &&
        !(status?.isExactAlarmGranted ?? false) &&
        data.settings.notificationsEnabled) {
      final granted = await data.requestExactAlarmPermission();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            granted
                ? 'Exact alarms enabled for ThalCare+'
                : 'Exact alarms are off. Allow Alarms & reminders in system settings for exact delivery',
          ),
          duration: const Duration(seconds: 3),
          backgroundColor: granted ? AppColors.brand : null,
        ),
      );
      return;
    }
    await _handleEnableReminders(context, data);
  }

  Future<void> _handleBatteryOptimizationTap(
    BuildContext context,
    MedicineProvider data,
  ) async {
    if (data.isMutating) return;
    final exempted = await data.requestBatteryOptimizationExemption();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          exempted
              ? 'Battery optimization disabled for reliable closed-app reminders'
              : 'Battery optimization is still on. Choose Unrestricted battery in system settings',
        ),
        duration: const Duration(seconds: 4),
        backgroundColor: exempted ? AppColors.brand : null,
      ),
    );
  }

  Future<void> _handleEnableReminders(
    BuildContext context,
    MedicineProvider data,
  ) async {
    debugPrint('[MedsScreen] User toggled ON reminders');

    final ok = await data.enableReminders();

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).clearSnackBars();

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Medicine reminders are now active'),
          duration: Duration(seconds: 3),
          backgroundColor: AppColors.brand,
        ),
      );
    } else {
      final diagnostics = await data.refreshNotificationDiagnostics();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(diagnostics.bestFailureMessage),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }
}

/// Horizontal Quick Add carousel.
///
/// Cards are first laid out at their natural height so the tallest card can be
/// measured, then every card is stretched to that shared height. This keeps the
/// row compact (no fixed-height empty band) while all cards stay visually
/// aligned at any system text size.
class _QuickAddCarousel extends StatefulWidget {
  const _QuickAddCarousel();

  @override
  State<_QuickAddCarousel> createState() => _QuickAddCarouselState();
}

class _QuickAddCarouselState extends State<_QuickAddCarousel> {
  static const _cardWidth = 142.0;
  static const _gap = 8.0;
  static const _maxMeasureRetries = 3;

  final List<GlobalKey> _cardKeys = [
    for (final _ in defaultMedicineLibrary) GlobalKey(debugLabel: 'quick-add'),
  ];

  double? _height;
  double? _measuredScale;
  int _retries = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    if (_measuredScale != scale) {
      _measuredScale = scale;
      _height = null;
      _retries = 0;
      _scheduleMeasure();
    }
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    var tallest = 0.0;
    for (final key in _cardKeys) {
      final renderObject = key.currentContext?.findRenderObject();
      if (renderObject is RenderBox && renderObject.hasSize) {
        final height = renderObject.size.height;
        if (height > tallest) tallest = height;
      }
    }
    if (tallest <= 0) {
      if (_retries < _maxMeasureRetries) {
        _retries += 1;
        _scheduleMeasure();
      }
      return;
    }
    if (_height == null || (tallest - _height!).abs() > 0.5) {
      setState(() => _height = tallest);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      for (var i = 0; i < defaultMedicineLibrary.length; i++) ...[
        if (i > 0) const SizedBox(width: _gap),
        SizedBox(
          key: _cardKeys[i],
          width: _cardWidth,
          child: _QuickAddCard(medicine: defaultMedicineLibrary[i]),
        ),
      ],
    ];
    final height = _height;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      clipBehavior: Clip.none,
      scrollDirection: Axis.horizontal,
      child: height == null
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: cards)
          : SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: cards,
              ),
            ),
    );
  }
}

class _QuickAddCard extends StatelessWidget {
  const _QuickAddCard({required this.medicine});

  final DefaultMed medicine;

  @override
  Widget build(BuildContext context) {
    final d = medicine;
    return CustomCard(
      key: ValueKey('quick-add-${d.name}'),
      onTap: () => _showMedicineSheet(context, preset: d),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _MedicineIcon(icon: d.icon, color: d.color),
          const SizedBox(height: 2),
          Text(
            d.displayName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              color: AppColors.text,
              fontSize: 13,
              height: 1.1,
            ),
          ),
          if (d.secondaryLabel != null)
            Text(
              d.secondaryLabel!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
                fontSize: 10.5,
                height: 1.1,
              ),
            ),
          Text(
            d.frequency,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Color(d.color),
              fontWeight: FontWeight.w800,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdherenceSummaryCard extends StatelessWidget {
  const _AdherenceSummaryCard({
    required this.percent,
    required this.taken,
    required this.total,
    required this.missed,
    required this.improved,
  });

  final double percent;
  final int taken;
  final int total;
  final int missed;
  final bool improved;

  @override
  Widget build(BuildContext context) {
    final color = percent >= 85
        ? AppColors.brand
        : percent >= 60
        ? AppColors.orange
        : AppColors.red;
    return CustomCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          RingProgress(
            size: 58,
            percent: percent,
            color: color,
            trackColor: color.withValues(alpha: 0.13),
            child: Text(
              '${percent.round()}%',
              style: TextStyle(
                color: color,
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
                  'Adherence today',
                  style: TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  total == 0
                      ? 'No scheduled doses yet'
                      : '$taken of $total doses completed',
                  style: const TextStyle(
                    color: AppColors.slate,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _AdherenceBadge(
                      icon: improved
                          ? Icons.local_fire_department_rounded
                          : Icons.stacked_line_chart_rounded,
                      label: improved ? 'Improving streak' : 'Steady tracking',
                      color: improved ? AppColors.orange : AppColors.brand,
                    ),
                    _AdherenceBadge(
                      icon: missed == 0
                          ? Icons.check_circle_rounded
                          : Icons.info_rounded,
                      label: missed == 0 ? 'No missed doses' : '$missed missed',
                      color: missed == 0 ? AppColors.brand : AppColors.orange,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdherenceBadge extends StatelessWidget {
  const _AdherenceBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: 0.12)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: 11,
          ),
        ),
      ],
    ),
  );
}

class _PermissionWarningBanner extends StatelessWidget {
  final bool notificationGranted;
  final bool exactAlarmGranted;
  final bool approximateFallbackActive;
  final bool isLoading;
  final VoidCallback onFixTap;

  const _PermissionWarningBanner({
    required this.notificationGranted,
    required this.exactAlarmGranted,
    required this.approximateFallbackActive,
    required this.isLoading,
    required this.onFixTap,
  });

  @override
  Widget build(BuildContext context) {
    final title = !notificationGranted
        ? 'Notification permission needed'
        : 'Exact alarm permission needed';
    final subtitle = !notificationGranted
        ? 'Allow notifications for ThalCare+ in system settings'
        : approximateFallbackActive
        ? 'Reminders active with approximate timing; allow Alarms & reminders for exact delivery'
        : 'Allow Alarms & reminders in system settings so doses never delay or drop';

    return CustomCard(
      color: AppColors.red.withValues(alpha: 0.05),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.red,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.red,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.red,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: isLoading
                ? null
                : () {
                    AppHaptics.light();
                    onFixTap();
                  },
            child: Text(!notificationGranted ? 'Enable' : 'Fix'),
          ),
        ],
      ),
    );
  }
}

class _BatteryOptimizationBanner extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onAllowTap;

  const _BatteryOptimizationBanner({
    required this.isLoading,
    required this.onAllowTap,
  });

  @override
  Widget build(BuildContext context) {
    return CustomCard(
      color: AppColors.orange.withValues(alpha: 0.07),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Icon(
            Icons.battery_alert_rounded,
            color: AppColors.orange,
            size: 24,
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Battery optimization active',
                  style: TextStyle(
                    color: AppColors.orange,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Allow unrestricted battery so closed-app & Doze reminders fire on time',
                  style: TextStyle(
                    color: AppColors.slate,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: isLoading
                ? null
                : () {
                    AppHaptics.light();
                    onAllowTap();
                  },
            child: const Text('Allow'),
          ),
        ],
      ),
    );
  }
}

class _RemindersToggleCard extends StatelessWidget {
  final bool isEnabled;
  final bool isActive;
  final bool approximateFallbackActive;
  final bool isLoading;
  final ValueChanged<bool> onToggle;

  const _RemindersToggleCard({
    required this.isEnabled,
    required this.isActive,
    required this.approximateFallbackActive,
    required this.isLoading,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final bool isFullyActive = isEnabled && isActive;

    return CustomCard(
      margin: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: isFullyActive
                  ? AppColors.brand.withValues(alpha: 0.12)
                  : AppColors.slate.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(
              isFullyActive
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_off_rounded,
              color: isFullyActive ? AppColors.brand : AppColors.slate,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isFullyActive
                      ? 'Reminders Active'
                      : approximateFallbackActive
                      ? 'Approximate Reminders Active'
                      : 'Enable Reminders',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                    color: AppColors.text,
                  ),
                ),
                Text(
                  isFullyActive
                      ? 'Medicine reminders are active'
                      : approximateFallbackActive
                      ? 'Allow exact alarms above for exact-minute delivery'
                      : 'Get notified when it is time for each dose',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          isLoading
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Transform.scale(
                  scale: 0.88,
                  alignment: Alignment.centerRight,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: isFullyActive
                          ? [
                              BoxShadow(
                                color: AppColors.brand.withValues(alpha: 0.12),
                                blurRadius: 16,
                                spreadRadius: -8,
                                offset: const Offset(0, 8),
                              ),
                            ]
                          : const [],
                    ),
                    child: Switch(
                      value: isEnabled,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: onToggle,
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}

class _MedicineIcon extends StatelessWidget {
  final String icon;
  final int color;

  const _MedicineIcon({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    IconData iconData;
    switch (icon) {
      case 'pill':
        iconData = Icons.medication_rounded;
        break;
      case 'needle':
        iconData = Icons.vaccines_rounded;
        break;
      case 'leaf':
        iconData = Icons.eco_rounded;
        break;
      default:
        iconData = Icons.medication_rounded;
    }
    final accent = Color(color);
    return PremiumIconSurface(
      icon: iconData,
      color: accent,
      size: 50,
      iconSize: 28,
      radius: 13,
    );
  }
}

class _HeaderPlus extends StatelessWidget {
  const _HeaderPlus({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => LiquidGlassPillButton(
    onTap: onTap,
    semanticLabel: 'Add medicine',
    borderRadius: BorderRadius.circular(18),
    padding: EdgeInsets.zero,
    child: const SizedBox(
      width: 54,
      height: 54,
      child: Center(
        child: Icon(Icons.add_rounded, color: Colors.white, size: 30),
      ),
    ),
  );
}

class _MedicineCard extends StatelessWidget {
  const _MedicineCard({required this.medicine});
  final Medicine medicine;
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MedicineProvider>();
    final stock = provider.stockFor(medicine.id);
    final doseStatus = provider.doseStatus;
    final scheduleTimes = medicineTimesForDate(medicine, DateTime.now());
    final totalSlots = scheduleTimes.length;
    final takenSlots = scheduleTimes
        .where((time) => doseStatus.takenSlots.contains('${medicine.id}|$time'))
        .length;
    final skippedSlots = scheduleTimes
        .where(
          (time) => doseStatus.skippedSlots.contains('${medicine.id}|$time'),
        )
        .length;
    final percent = totalSlots == 0 ? 0.0 : takenSlots / totalSlots * 100;
    return Dismissible(
      key: ValueKey('medicine-${medicine.id}'),
      confirmDismiss: (direction) async {
        final provider = context.read<MedicineProvider>();
        if (direction == DismissDirection.startToEnd) {
          AppHaptics.selection();
          await provider.toggleMedicine(medicine.id);
        } else {
          AppHaptics.medium();
          await provider.deleteMedicine(medicine.id);
        }
        return false;
      },
      background: _SwipeActionBackground(
        color: AppColors.brand,
        icon: medicine.enabled ? Icons.pause_rounded : Icons.play_arrow_rounded,
        label: medicine.enabled ? 'Pause' : 'Resume',
        alignStart: true,
      ),
      secondaryBackground: const _SwipeActionBackground(
        color: AppColors.red,
        icon: Icons.delete_rounded,
        label: 'Delete',
        alignStart: false,
      ),
      child: CustomCard(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.zero,
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color(medicine.color).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      Icons.medication_rounded,
                      color: Color(medicine.color),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${medicine.name} ${medicine.dosage}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: AppColors.text,
                            height: 1.1,
                          ),
                        ),
                        () {
                          final generic = _genericForMedicineName(
                            medicine.name,
                          );
                          if (generic == null) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              'Generic: $generic',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontWeight: FontWeight.w800,
                                fontSize: 10.5,
                                height: 1.1,
                              ),
                            ),
                          );
                        }(),
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            medicine.frequency,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color(medicine.color),
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Transform.scale(
                    scale: 0.70,
                    alignment: Alignment.centerRight,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: medicine.enabled
                            ? [
                                BoxShadow(
                                  color: AppColors.brand.withValues(
                                    alpha: 0.10,
                                  ),
                                  blurRadius: 14,
                                  spreadRadius: -8,
                                  offset: const Offset(0, 7),
                                ),
                              ]
                            : const [],
                      ),
                      child: Switch(
                        value: medicine.enabled,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (_) {
                          AppHaptics.selection();
                          context.read<MedicineProvider>().toggleMedicine(
                            medicine.id,
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (medicine.frequency == 'Custom Weekly'
                ? medicine.weeklySchedule.isNotEmpty
                : medicine.times.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 2,
                  children: medicine.frequency == 'Custom Weekly'
                      ? medicine.weeklySchedule
                            .map(
                              (slot) => _MedicineScheduleChip(
                                label:
                                    '${weekdayName(slot.weekday, short: true)} • ${formatReminderTime(slot.time)}',
                              ),
                            )
                            .toList()
                      : medicine.times
                            .map(
                              (time) => _MedicineScheduleChip(
                                label: formatReminderTime(time),
                              ),
                            )
                            .toList(),
                ),
              ),
            if (medicine.enabled && totalSlots > 0) ...[
              const SizedBox(height: 5),
              _MedicineAdherenceStrip(
                percent: percent,
                taken: takenSlots,
                skipped: skippedSlots,
                total: totalSlots,
              ),
            ],
            if (stock.quantity > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(
                      stock.isLow
                          ? Icons.inventory_2_rounded
                          : Icons.inventory_rounded,
                      color: stock.isLow ? AppColors.orange : AppColors.brand,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        stock.isLow
                            ? 'Low: ${stock.quantity} left · refill ${stock.refillThreshold}'
                            : 'Stock: ${stock.quantity} · refill ${stock.refillThreshold}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _showStockSheet(context, medicine),
                      style: TextButton.styleFrom(
                        visualDensity: const VisualDensity(
                          horizontal: -2,
                          vertical: -3,
                        ),
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      child: const Text('Update'),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: OutlinedButton.icon(
                  onPressed: () => _showStockSheet(context, medicine),
                  icon: const Icon(Icons.inventory_2_rounded, size: 16),
                  label: const Text('Add stock tracker'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            const Divider(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      AppHaptics.light();
                      _showMedicineSheet(context, medicine: medicine);
                    },
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text('Edit'),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      AppHaptics.medium();
                      context.read<MedicineProvider>().deleteMedicine(
                        medicine.id,
                      );
                    },
                    icon: const Icon(
                      Icons.delete_rounded,
                      color: AppColors.red,
                    ),
                    label: const Text(
                      'Delete',
                      style: TextStyle(color: AppColors.red),
                    ),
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

class _MedicineScheduleChip extends StatelessWidget {
  const _MedicineScheduleChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: AppColors.brand.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AppColors.brand.withValues(alpha: 0.12)),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: AppColors.slate,
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _MedicineAdherenceStrip extends StatelessWidget {
  const _MedicineAdherenceStrip({
    required this.percent,
    required this.taken,
    required this.skipped,
    required this.total,
  });

  final double percent;
  final int taken;
  final int skipped;
  final int total;

  @override
  Widget build(BuildContext context) {
    final color = skipped > 0
        ? AppColors.orange
        : taken == total
        ? AppColors.brand
        : AppColors.blue;
    final label = skipped > 0
        ? '$skipped missed today'
        : taken == total
        ? 'Streak protected'
        : '$taken/$total taken';
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Stack(
              children: [
                Container(
                  height: 7,
                  color: AppColors.muted.withValues(alpha: 0.14),
                ),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: percent.clamp(0, 100) / 100),
                  duration: const Duration(milliseconds: 520),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => FractionallySizedBox(
                    widthFactor: value,
                    child: Container(
                      height: 7,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [color.withValues(alpha: 0.68), color],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _SwipeActionBackground extends StatelessWidget {
  const _SwipeActionBackground({
    required this.color,
    required this.icon,
    required this.label,
    required this.alignStart,
  });
  final Color color;
  final IconData icon;
  final String label;
  final bool alignStart;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 22),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(20),
    ),
    alignment: alignStart ? Alignment.centerLeft : Alignment.centerRight,
    child: Row(
      mainAxisAlignment: alignStart
          ? MainAxisAlignment.start
          : MainAxisAlignment.end,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w900),
        ),
      ],
    ),
  );
}

Future<void> _showStockSheet(BuildContext context, Medicine medicine) {
  final stock = context.read<MedicineProvider>().stockFor(medicine.id);
  final quantity = TextEditingController(
    text: stock.quantity == 0 ? '' : stock.quantity.toString(),
  );
  final threshold = TextEditingController(
    text: stock.refillThreshold.toString(),
  );
  return showPremiumBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${medicine.name} stock',
            style: const TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w900,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: quantity,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Current quantity'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: threshold,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Refill threshold'),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: 'Save Stock',
            icon: Icons.save_rounded,
            onPressed: () async {
              AppHaptics.medium();
              await context.read<MedicineProvider>().saveMedicineStock(
                MedicineStock(
                  medicineId: medicine.id,
                  quantity: int.tryParse(quantity.text) ?? 0,
                  refillThreshold: int.tryParse(threshold.text) ?? 5,
                  updatedAt: DateTime.now(),
                ),
              );
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    quantity.dispose();
    threshold.dispose();
  });
}

Future<void> _showMedicineSheet(
  BuildContext context, {
  Medicine? medicine,
  DefaultMed? preset,
}) {
  final name = TextEditingController(
    text: medicine?.name ?? preset?.name ?? '',
  );
  final dosage = TextEditingController(
    text: medicine?.dosage ?? preset?.dosage ?? '',
  );
  final notes = TextEditingController(
    text: medicine?.notes ?? preset?.notes ?? '',
  );
  var frequency =
      medicine?.frequency ?? preset?.frequency ?? _frequencies.first;
  var color = medicine?.color ?? preset?.color ?? _colors.first;
  var times = [
    ...(medicine?.times ??
        preset?.times ??
        _defaultTimesForFrequency(frequency)),
  ];
  var weeklySchedule = List<WeeklyReminderSlot>.from(
    medicine?.weeklySchedule ?? const [],
  );
  var timesManuallyEdited = medicine != null;
  var saving = false;
  final sheet = showPremiumBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setModal) {
        return Padding(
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
                  medicine == null ? 'Add Medicine' : 'Edit Medicine',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: AppColors.text,
                  ),
                ),
                if (preset?.genericName != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Generic: ${preset!.genericName}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('medicine-name-field'),
                  controller: name,
                  decoration: const InputDecoration(
                    labelText: 'Medicine Name *',
                  ),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final dosageField = TextField(
                      key: const ValueKey('medicine-dosage-field'),
                      controller: dosage,
                      decoration: const InputDecoration(labelText: 'Dosage'),
                    );
                    final frequencyField = DropdownButtonFormField(
                      initialValue: frequency,
                      isExpanded: true,
                      menuMaxHeight: 280,
                      dropdownColor: AppColors.surfaceTint,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      selectedItemBuilder: (context) => _frequencies
                          .map(
                            (e) => Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                e,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.text,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      items: _frequencies
                          .map(
                            (e) => DropdownMenuItem(
                              value: e,
                              child: Text(
                                e,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.text,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        AppHaptics.selection();
                        setModal(() {
                          frequency = v!;
                          if (!timesManuallyEdited) {
                            times = _defaultTimesForFrequency(frequency);
                          }
                          if (frequency == 'Custom Weekly' &&
                              weeklySchedule.isEmpty) {
                            weeklySchedule = [
                              WeeklyReminderSlot(
                                weekday: DateTime.now().weekday,
                                time: '09:00',
                              ),
                            ];
                          }
                        });
                      },
                      decoration: const InputDecoration(labelText: 'Frequency'),
                    );
                    if (constraints.maxWidth < 340) {
                      return Column(
                        children: [
                          dosageField,
                          const SizedBox(height: 12),
                          frequencyField,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: dosageField),
                        const SizedBox(width: 12),
                        Expanded(child: frequencyField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  children: _colors
                      .map(
                        (c) => ChoiceChip(
                          selected: color == c,
                          label: const SizedBox(width: 20, height: 20),
                          backgroundColor: Color(c),
                          selectedColor: Color(c),
                          onSelected: (_) {
                            AppHaptics.selection();
                            setModal(() => color = c);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                if (frequency == 'Custom Weekly') ...[
                  const Text(
                    'Selected days & reminder times',
                    style: TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...weeklySchedule.asMap().entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              key: ValueKey(
                                'weekday-${entry.key}-${entry.value.weekday}',
                              ),
                              initialValue: entry.value.weekday,
                              decoration: const InputDecoration(
                                labelText: 'Day',
                              ),
                              items: weekdayNames.entries
                                  .map(
                                    (e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Text(e.value),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (day) {
                                if (day == null) return;
                                setModal(
                                  () => weeklySchedule[entry.key] = entry.value
                                      .copyWith(weekday: day),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final selected = await _pickReminderTime(
                                  context,
                                  entry.value.time,
                                );
                                if (selected == null || !context.mounted) {
                                  return;
                                }
                                setModal(
                                  () => weeklySchedule[entry.key] = entry.value
                                      .copyWith(time: selected),
                                );
                              },
                              icon: const Icon(Icons.access_time_rounded),
                              label: Text(formatReminderTime(entry.value.time)),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete schedule',
                            onPressed: () => setModal(
                              () => weeklySchedule.removeAt(entry.key),
                            ),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => setModal(
                      () => weeklySchedule.add(
                        const WeeklyReminderSlot(
                          weekday: DateTime.monday,
                          time: '09:00',
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Add day & time'),
                  ),
                ] else ...[
                  ...times.asMap().entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              key: ValueKey(
                                'reminder-${entry.key}-${entry.value}',
                              ),
                              initialValue: formatReminderTime(entry.value),
                              decoration: InputDecoration(
                                labelText: 'Reminder Time',
                                helperText: formatReminderTime(entry.value),
                              ),
                              onChanged: (v) {
                                timesManuallyEdited = true;
                                times[entry.key] = v;
                              },
                            ),
                          ),
                          IconButton(
                            onPressed: times.length == 1
                                ? null
                                : () {
                                    AppHaptics.medium();
                                    setModal(() {
                                      timesManuallyEdited = true;
                                      times.removeAt(entry.key);
                                    });
                                  },
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      AppHaptics.light();
                      setModal(() {
                        timesManuallyEdited = true;
                        times.add('12:00');
                      });
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Add Time'),
                  ),
                ],
                TextField(
                  controller: notes,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Notes / Instructions',
                  ),
                ),
                const SizedBox(height: 20),
                PrimaryButton(
                  label: medicine == null ? 'Add Medicine' : 'Save Changes',
                  icon: medicine == null ? Icons.add : Icons.save_rounded,
                  onPressed: () async {
                    if (saving || name.text.trim().isEmpty) return;
                    final provider = context.read<MedicineProvider>();
                    setModal(() => saving = true);
                    try {
                      final cleanTimes = frequency == 'Custom Weekly'
                          ? <String>[]
                          : times.where((e) => e.trim().isNotEmpty).toList();
                      final item = medicine == null
                          ? provider.newMedicine(
                              name: name.text.trim(),
                              dosage: dosage.text.trim(),
                              frequency: frequency,
                              times: cleanTimes,
                              color: color,
                              notes: notes.text.trim(),
                              weeklySchedule: weeklySchedule,
                            )
                          : medicine.copyWith(
                              name: name.text.trim(),
                              dosage: dosage.text.trim(),
                              frequency: frequency,
                              times: cleanTimes,
                              color: color,
                              notes: notes.text.trim(),
                              weeklySchedule: weeklySchedule,
                            );
                      final scheduled = await provider.saveMedicine(item);
                      if (context.mounted) {
                        Navigator.pop(context);
                        if (provider.settings.notificationsEnabled) {
                          ScaffoldMessenger.of(context).clearSnackBars();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                scheduled
                                    ? (provider.areRemindersScheduledWithFallback
                                          ? 'Medicine saved — reminder scheduled with approximate timing (allow Exact Alarms for precision)'
                                          : 'Reminder scheduled successfully')
                                    : 'Medicine saved, but reminder scheduling needs notification permission',
                              ),
                            ),
                          );
                        }
                      }
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Could not save medicine'),
                          ),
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
        );
      },
    ),
  );
  return sheet.whenComplete(() {
    name.dispose();
    dosage.dispose();
    notes.dispose();
  });
}

Future<String?> _pickReminderTime(BuildContext context, String current) async {
  final normalized = canonicalTime(current).split(':');
  final hour = int.tryParse(normalized.first) ?? 9;
  final minute = normalized.length > 1 ? int.tryParse(normalized[1]) ?? 0 : 0;
  final selected = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: hour, minute: minute),
  );
  if (selected == null) return null;
  return '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
}
