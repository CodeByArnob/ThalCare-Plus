import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/providers/medicine_provider.dart';
import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/models/app_models.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/liquid_glass.dart';
import 'widgets/schedule_post_save_sheet.dart';

class TransfusionScreen extends StatelessWidget {
  const TransfusionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final view = context
        .select<
          MedicineProvider,
          ({
            List<Transfusion> transfusions,
            List<HospitalVisit> hospitalVisits,
            int threshold,
            CyclePrediction? prediction,
          })
        >(
          (data) => (
            transfusions: data.transfusions,
            hospitalVisits: data.hospitalVisits,
            threshold: data.settings.transfusionThreshold,
            prediction: data.cyclePrediction,
          ),
        );
    final last = view.transfusions.firstOrNull;
    final data = context.read<MedicineProvider>();
    // Threshold/interval used for label and window math prefers the
    // user-defined cycle, then the AI's learned interval, then the
    // settings fallback. The user-defined next-expected date is the
    // single source of truth for the date itself.
    final threshold =
        data.settings.userCycleIntervalDays ??
        view.prediction?.learnedIntervalDays ??
        view.threshold;
    final dayCount = last == null ? null : daysSince(last.date);
    final expected = data.nextExpectedDate;
    final expectedSource = data.nextExpectedSource;
    final daysLeft = data.nextExpectedDaysLeft;
    final pct =
        data.nextExpectedPercent ??
        (dayCount == null
            ? 0.0
            : (dayCount / threshold * 100).clamp(0, 100).toDouble());
    final tone = _CycleTone.from(
      percent: pct,
      daysLeft: daysLeft,
      threshold: threshold,
      urgency: expectedSource == NextExpectedSource.userSchedule
          ? null
          : view.prediction?.urgency,
    );
    final color = tone.color;
    final ringTone = ringToneForDaysLeft(daysLeft);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          GradientHeader(
            kicker: 'Track your',
            title: 'Blood Transfusions',
            action: _AddButton(onTap: () => _showTransfusionSheet(context)),
            stats: [
              StatChip(
                icon: Icons.water_drop_rounded,
                value: '${view.transfusions.length}',
                label: 'Total',
              ),
              StatChip(
                icon: Icons.calendar_month_rounded,
                value: dayCount?.toString() ?? 'N/A',
                label: 'Days Since',
              ),
              StatChip(
                icon: Icons.sync_rounded,
                value: daysLeft == null
                    ? 'N/A'
                    : daysLeft < 0
                    ? '0'
                    : '$daysLeft',
                label: 'Days Left',
              ),
            ],
          ),
          ScreenShell(
            children: [
              CustomCard(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 330;
                    final ring = RingProgress(
                      percent: pct,
                      color: color,
                      trackColor: tone.trackColor,
                      tone: ringTone,
                      visualStyle: RingVisualStyle.cycleTimeline,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            dayCount?.toString() ?? 'N/A',
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              height: 0.95,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            'Days Ago',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF0F766E),
                              fontWeight: FontWeight.w800,
                              height: 1,
                            ),
                          ),
                        ],
                      ),
                    );
                    final status = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'CYCLE STATUS',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0,
                          ),
                        ),
                        Text(
                          '${pct.toStringAsFixed(0)}%',
                          style: TextStyle(
                            color: color,
                            fontSize: 30,
                            height: 1.02,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          last == null ? 'No records yet' : tone.message,
                          style: const TextStyle(
                            color: AppColors.slate,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                        if (expected != null) ...[
                          const SizedBox(height: 7),
                          Text(
                            'Next expected: ${DateFormat.yMMMd().format(expected)}',
                            style: const TextStyle(
                              color: AppColors.text,
                              fontWeight: FontWeight.w900,
                              height: 1.15,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        _CompactActionButton(
                          label: 'Log Transfusion',
                          icon: Icons.add,
                          color: color,
                          onPressed: () => _showTransfusionSheet(context),
                        ),
                      ],
                    );
                    if (compact) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [ring, const SizedBox(height: 16), status],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        ring,
                        const SizedBox(width: 22),
                        Expanded(child: status),
                      ],
                    );
                  },
                ),
              ),
              const SectionTitle('History'),
              if (view.transfusions.isEmpty)
                EmptyState(
                  icon: Icons.water_drop_rounded,
                  title: 'No records yet',
                  subtitle:
                      'Tap the button above to log your first transfusion',
                  action: PrimaryButton(
                    label: 'Log First Transfusion',
                    onPressed: () => _showTransfusionSheet(context),
                  ),
                )
              else
                ...view.transfusions.map((t) => _TransfusionCard(t: t)),
              const SectionTitle('Hospital Visits'),
              PrimaryButton(
                label: 'Add Hospital Visit',
                icon: Icons.local_hospital_rounded,
                onPressed: () => _showHospitalVisitSheet(context),
              ),
              const SizedBox(height: 12),
              if (view.hospitalVisits.isEmpty)
                const EmptyState(
                  icon: Icons.local_hospital_rounded,
                  title: 'No hospital visits yet',
                  subtitle:
                      'Track consultations, follow up appointments and care notes',
                  minHeight: 150,
                )
              else
                ...view.hospitalVisits.map((v) => _HospitalVisitCard(visit: v)),
            ],
          ),
        ],
      ),
    );
  }
}

class _HospitalVisitCard extends StatelessWidget {
  const _HospitalVisitCard({required this.visit});
  final HospitalVisit visit;
  @override
  Widget build(BuildContext context) {
    final followUp = visit.nextFollowUp;
    final dueSoon = followUp != null && daysUntil(followUp) <= 7;
    return CustomCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PremiumIconSurface(
            icon: Icons.local_hospital_rounded,
            color: dueSoon ? AppColors.orange : AppColors.purple,
            size: 46,
            iconSize: 24,
            radius: 15,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  visit.reason.isEmpty ? 'Hospital visit' : visit.reason,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                Text(
                  DateFormat.yMMMd().format(visit.date),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (visit.hospital.isNotEmpty)
                  Text(
                    visit.hospital,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                if (followUp != null)
                  Text(
                    'Follow up ${DateFormat.MMMd().format(followUp)}',
                    style: TextStyle(
                      color: dueSoon ? AppColors.orange : AppColors.brand,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _showHospitalVisitSheet(context, visit: visit),
            icon: const Icon(Icons.edit_rounded, color: AppColors.brand),
          ),
          IconButton(
            onPressed: () {
              AppHaptics.medium();
              context.read<MedicineProvider>().deleteHospitalVisit(visit.id);
            },
            icon: const Icon(Icons.delete_rounded, color: AppColors.red),
          ),
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => LiquidGlassPillButton(
    onTap: onTap,
    semanticLabel: 'Add transfusion',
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

class _CycleTone {
  const _CycleTone({
    required this.color,
    required this.trackColor,
    required this.message,
  });

  final Color color;
  final Color trackColor;
  final String message;

  static const _stable = Color(0xFF059669);
  static const _amber = Color(0xFFD6A13A);
  static const _orange = Color(0xFFE98243);
  static const _red = Color(0xFFD96A6A);

  factory _CycleTone.from({
    required double percent,
    required int? daysLeft,
    required int threshold,
    CareUrgency? urgency,
  }) {
    final urgencyValue = (percent / 100).clamp(0.0, 1.0);
    final color = _colorFor(urgencyValue, daysLeft);
    return _CycleTone(
      color: color,
      trackColor: color.withValues(alpha: 0.15),
      message: _messageFor(
        urgencyValue,
        daysLeft,
        threshold,
        careUrgency: urgency,
      ),
    );
  }

  static Color _colorFor(double urgency, int? daysLeft) {
    if (daysLeft != null && daysLeft < 0) return _red;
    if (urgency < 0.68) {
      return Color.lerp(_stable, _amber, urgency / 0.68) ?? _stable;
    }
    if (urgency < 0.86) {
      return Color.lerp(_amber, _orange, (urgency - 0.68) / 0.18) ?? _amber;
    }
    return Color.lerp(_orange, _red, (urgency - 0.86) / 0.14) ?? _orange;
  }

  static String _messageFor(
    double urgency,
    int? daysLeft,
    int threshold, {
    CareUrgency? careUrgency,
  }) {
    switch (careUrgency) {
      case CareUrgency.stable:
        return 'Cycle is within expected range';
      case CareUrgency.approaching:
        return 'Approaching expected transfusion window';
      case CareUrgency.dueSoon:
        return 'Expected transfusion window is near';
      case CareUrgency.delayed:
        return 'Expected transfusion appears delayed';
      case CareUrgency.criticalAttention:
        return 'Expected transfusion needs attention';
      case null:
        break;
    }
    if (daysLeft != null && daysLeft < 0) {
      return 'Expected transfusion appears delayed';
    }
    final nearWindow = threshold <= 10 ? 1 : 3;
    final approachingWindow = threshold <= 14 ? 3 : 7;
    if (daysLeft != null && daysLeft <= nearWindow) {
      return 'Upcoming transfusion support needed';
    }
    if (daysLeft != null && daysLeft <= approachingWindow) {
      return 'Approaching transfusion window';
    }
    if (urgency >= 0.86) return 'Upcoming transfusion support needed';
    if (urgency >= 0.68) return 'Approaching transfusion window';
    return 'Cycle is within normal range';
  }
}

class _CompactActionButton extends StatelessWidget {
  const _CompactActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.98, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (context, scale, child) => Transform.scale(
        scale: scale,
        alignment: Alignment.centerLeft,
        child: child,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(color, Colors.white, 0.08) ?? color,
                  color,
                  Color.lerp(color, Colors.black, 0.10) ?? color,
                ],
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.18),
                  blurRadius: 14,
                  spreadRadius: -8,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 18),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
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

class _TransfusionCard extends StatelessWidget {
  const _TransfusionCard({required this.t});
  final Transfusion t;
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MedicineProvider>();
    final settings = provider.settings;
    final isLatest = provider.transfusions.firstOrNull?.id == t.id;
    final userNext = isLatest ? settings.userNextExpectedDate : null;
    final threshold = isLatest
        ? settings.userCycleIntervalDays ?? settings.transfusionThreshold
        : settings.transfusionThreshold;
    final next =
        userNext ?? expectedTransfusionDate(t, settings.transfusionThreshold);
    final left = daysUntil(next);
    final tone = _CycleTone.from(
      percent: (daysSince(t.date) / threshold * 100).clamp(0, 100).toDouble(),
      daysLeft: left,
      threshold: threshold,
    );
    return CustomCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  DateFormat.yMMMMd().format(t.date),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: AppColors.text,
                    fontSize: 16,
                    height: 1.12,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  AppHaptics.light();
                  _showTransfusionSheet(context, transfusion: t);
                },
                icon: const Icon(Icons.edit_rounded, color: AppColors.brand),
              ),
              IconButton(
                onPressed: () {
                  AppHaptics.medium();
                  context.read<MedicineProvider>().deleteTransfusion(t.id);
                },
                icon: const Icon(Icons.delete_rounded, color: AppColors.red),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _Pill(
                  label: 'Hb',
                  value: t.hemoglobin > 0 ? '${t.hemoglobin} g/dL' : 'N/A',
                  color: AppColors.red,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Pill(
                  label: 'Vol',
                  value: t.volume > 0 ? '${t.volume} mL' : 'N/A',
                  color: AppColors.blue,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Pill(
                  label: 'Type',
                  value: t.bloodType.isEmpty ? 'N/A' : t.bloodType,
                  color: AppColors.orange,
                ),
              ),
            ],
          ),
          if (t.hospital.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                t.hospital,
                style: const TextStyle(
                  color: AppColors.slate,
                  fontWeight: FontWeight.w700,
                  height: 1.16,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Next expected: ${DateFormat.yMMMd().format(next)} (${userNext == null ? '' : 'your schedule, '}${left < 0 ? 'overdue' : '$left days left'})',
              style: TextStyle(
                color: tone.color,
                fontWeight: FontWeight.w800,
                height: 1.18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.value, required this.color});
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.14)),
    ),
    child: Column(
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Color.lerp(color, AppColors.text, 0.12) ?? color,
            fontWeight: FontWeight.w900,
            fontSize: 13,
            height: 1.08,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: color.withValues(alpha: 0.78),
            fontWeight: FontWeight.w800,
            fontSize: 11,
            height: 1.1,
          ),
        ),
      ],
    ),
  );
}

const _transfusionQuickNotes = [
  'Patient stable',
  'Mild weakness',
  'Fever observed',
  'No reaction',
  'Follow up needed',
  'Delayed transfusion',
  'Low Hb symptoms',
  'Fatigue reported',
  'Iron chelation ongoing',
  'Doctor advised review',
];

Future<void> _showTransfusionSheet(
  BuildContext context, {
  Transfusion? transfusion,
}) {
  final hb = TextEditingController(
    text: transfusion?.hemoglobin == 0
        ? ''
        : transfusion?.hemoglobin.toString() ?? '',
  );
  final volume = TextEditingController(
    text: transfusion?.volume == 0 ? '' : transfusion?.volume.toString() ?? '',
  );
  final hospital = TextEditingController(text: transfusion?.hospital ?? '');
  final notes = TextEditingController(text: transfusion?.notes ?? '');
  var date = _safePickerDate(transfusion?.date);
  var nextDate = _safeNextDate(date, transfusion?.nextDate);
  var bloodType = transfusion?.bloodType ?? '';
  const bloodTypes = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
  final threshold = context
      .read<MedicineProvider>()
      .settings
      .transfusionThreshold;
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
                transfusion == null ? 'Log Transfusion' : 'Edit Record',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(DateFormat.yMMMd().format(date)),
                subtitle: const Text('Transfusion date'),
                trailing: const Icon(Icons.calendar_month),
                onTap: () async {
                  AppHaptics.selection();
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now(),
                    initialDate: date,
                  );
                  if (picked != null) {
                    setModal(() {
                      date = picked;
                      if (nextDate != null && nextDate!.isBefore(date)) {
                        nextDate = null;
                      }
                    });
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  DateFormat.yMMMd().format(
                    nextDate ??
                        DateTime(date.year, date.month, date.day + threshold),
                  ),
                ),
                subtitle: Text(
                  nextDate == null
                      ? 'Per-record next expected (auto: $threshold days)'
                      : 'Per-record next expected date',
                ),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    if (nextDate != null)
                      IconButton(
                        tooltip: 'Use automatic date',
                        onPressed: () {
                          AppHaptics.medium();
                          setModal(() => nextDate = null);
                        },
                        icon: const Icon(Icons.restart_alt_rounded),
                      ),
                    const Icon(Icons.event_available_rounded),
                  ],
                ),
                onTap: () async {
                  AppHaptics.selection();
                  final initial =
                      nextDate ??
                      DateTime(date.year, date.month, date.day + threshold);
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: date,
                    lastDate: DateTime(date.year + 2, date.month, date.day),
                    initialDate: initial.isBefore(date) ? date : initial,
                  );
                  if (picked != null) setModal(() => nextDate = picked);
                },
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final fields = [
                    TextField(
                      controller: hb,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Hemoglobin',
                      ),
                    ),
                    TextField(
                      controller: volume,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Volume'),
                    ),
                  ];
                  if (constraints.maxWidth < 340) {
                    return Column(
                      children: [
                        fields[0],
                        const SizedBox(height: 12),
                        fields[1],
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: fields[0]),
                      const SizedBox(width: 12),
                      Expanded(child: fields[1]),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: bloodTypes
                    .map(
                      (bt) => ChoiceChip(
                        label: Text(bt),
                        selected: bloodType == bt,
                        onSelected: (_) {
                          AppHaptics.selection();
                          setModal(() => bloodType = bt);
                        },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: hospital,
                decoration: const InputDecoration(
                  labelText: 'Hospital / Clinic',
                ),
              ),
              const SizedBox(height: 12),
              const _QuickNotesLabel(),
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: _transfusionQuickNotes.map((note) {
                  final selected = _noteContains(notes.text, note);
                  return FilterChip(
                    label: Text(note),
                    selected: selected,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    labelStyle: TextStyle(
                      color: selected ? AppColors.brandDeep : AppColors.slate,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    side: BorderSide(
                      color: selected
                          ? AppColors.brand.withValues(alpha: 0.28)
                          : const Color(0xFFE2E8F0),
                    ),
                    backgroundColor: const Color(0xFFF8FAFC),
                    selectedColor: AppColors.brand.withValues(alpha: 0.12),
                    onSelected: (_) {
                      AppHaptics.selection();
                      setModal(() => _toggleQuickNote(notes, note));
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: TextField(
                  controller: notes,
                  minLines: 2,
                  maxLines: 5,
                  textInputAction: TextInputAction.newline,
                  decoration: const InputDecoration(labelText: 'Notes'),
                  onChanged: (_) => setModal(() {}),
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: transfusion == null ? 'Log Transfusion' : 'Save Changes',
                icon: Icons.save_rounded,
                onPressed: () async {
                  if (saving) return;
                  final provider = context.read<MedicineProvider>();
                  setModal(() => saving = true);
                  try {
                    final item = transfusion == null
                        ? provider.newTransfusion(
                            date: date,
                            nextDate: nextDate,
                            hemoglobin: double.tryParse(hb.text) ?? 0,
                            bloodType: bloodType,
                            volume: int.tryParse(volume.text) ?? 0,
                            hospital: hospital.text.trim(),
                            notes: notes.text.trim(),
                          )
                        : transfusion.copyWith(
                            date: date,
                            nextDate: nextDate,
                            clearNextDate: nextDate == null,
                            hemoglobin: double.tryParse(hb.text) ?? 0,
                            bloodType: bloodType,
                            volume: int.tryParse(volume.text) ?? 0,
                            hospital: hospital.text.trim(),
                            notes: notes.text.trim(),
                          );
                    final scheduled = await provider.saveTransfusion(item);
                    if (!context.mounted) return;
                    Navigator.pop(context);
                    if (provider.settings.notificationsEnabled) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            scheduled
                                ? 'Transfusion reminder scheduled successfully'
                                : 'Transfusion saved, but reminder scheduling needs notification and exact alarm permission',
                          ),
                        ),
                      );
                    }
                    // After saving, prompt the user about their standing
                    // schedule only if a user-defined schedule is in effect
                    // and the saved record is the new latest transfusion.
                    if (!context.mounted) return;
                    final isNewLatest =
                        provider.transfusions.isNotEmpty &&
                        provider.transfusions.first.id == item.id;
                    if (isNewLatest &&
                        provider.scheduleAfterTransfusionDisposition ==
                            ScheduleAfterTransfusionDisposition.prompt) {
                      final userDate = provider.settings.userNextExpectedDate;
                      final prediction = provider.cyclePrediction;
                      if (userDate != null && prediction != null) {
                        final result = await showSchedulePostSaveSheet(
                          context,
                          currentUserDate: userDate,
                          predictedDate: prediction.expectedDate,
                        );
                        if (!context.mounted) return;
                        if (result == SchedulePostSaveResult.reset) {
                          await provider.clearUserSchedule();
                        }
                      }
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not save transfusion'),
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
      ),
    ),
  );
  return sheet.whenComplete(() {
    hb.dispose();
    volume.dispose();
    hospital.dispose();
    notes.dispose();
  });
}

class _QuickNotesLabel extends StatelessWidget {
  const _QuickNotesLabel();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        Icons.note_alt_rounded,
        size: 16,
        color: AppColors.brand.withValues(alpha: 0.86),
      ),
      const SizedBox(width: 6),
      const Text(
        'Quick notes',
        style: TextStyle(
          color: AppColors.slate,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    ],
  );
}

bool _noteContains(String text, String note) {
  return text
      .split(RegExp(r'[;\n]'))
      .map((part) => part.trim().toLowerCase())
      .contains(note.toLowerCase());
}

void _toggleQuickNote(TextEditingController controller, String note) {
  final parts = controller.text
      .split(RegExp(r'[;\n]'))
      .map((part) => part.trim())
      .where(
        (part) => part.isNotEmpty && part.toLowerCase() != note.toLowerCase(),
      )
      .toList();
  if (!_noteContains(controller.text, note)) {
    parts.add(note);
  }
  final next = parts.join('; ');
  controller.value = TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: next.length),
  );
}

DateTime _safePickerDate(DateTime? value) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  if (value == null) return today;
  final date = DateTime(value.year, value.month, value.day);
  if (date.isAfter(today) || date.isBefore(DateTime(2000))) return today;
  return date;
}

DateTime? _safeNextDate(DateTime transfusionDate, DateTime? value) {
  if (value == null) return null;
  final date = DateTime(value.year, value.month, value.day);
  final lastDate = DateTime(
    transfusionDate.year + 2,
    transfusionDate.month,
    transfusionDate.day,
  );
  if (date.isBefore(transfusionDate) || date.isAfter(lastDate)) return null;
  return date;
}

Future<void> _showHospitalVisitSheet(
  BuildContext context, {
  HospitalVisit? visit,
}) {
  final hospital = TextEditingController(text: visit?.hospital ?? '');
  final doctor = TextEditingController(text: visit?.doctor ?? '');
  final reason = TextEditingController(text: visit?.reason ?? '');
  final notes = TextEditingController(text: visit?.notes ?? '');
  var date = _safePickerDate(visit?.date);
  var followUp = visit?.nextFollowUp;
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
              Text(
                visit == null ? 'Add Hospital Visit' : 'Edit Hospital Visit',
                style: const TextStyle(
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
                  AppHaptics.selection();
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
                trailing: Wrap(
                  children: [
                    if (followUp != null)
                      IconButton(
                        onPressed: () => setModal(() => followUp = null),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    const Icon(Icons.event_available_rounded),
                  ],
                ),
                onTap: () async {
                  AppHaptics.selection();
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
                label: visit == null ? 'Save Visit' : 'Save Changes',
                icon: Icons.save_rounded,
                onPressed: () async {
                  AppHaptics.medium();
                  final provider = context.read<MedicineProvider>();
                  final item = visit == null
                      ? provider.newHospitalVisit(
                          date: date,
                          nextFollowUp: followUp,
                          hospital: hospital.text,
                          doctor: doctor.text,
                          reason: reason.text,
                          notes: notes.text,
                        )
                      : visit.copyWith(
                          date: date,
                          nextFollowUp: followUp,
                          clearFollowUp: followUp == null,
                          hospital: hospital.text,
                          doctor: doctor.text,
                          reason: reason.text,
                          notes: notes.text,
                        );
                  await provider.saveHospitalVisit(item);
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
