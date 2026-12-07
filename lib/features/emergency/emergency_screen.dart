import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers/medicine_provider.dart';
import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/medicine_schedule.dart';
import '../../shared/models/app_models.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/liquid_glass.dart';

class EmergencyScreen extends StatelessWidget {
  const EmergencyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<MedicineProvider>();
    final s = data.settings;
    final last = data.transfusions.firstOrNull;
    final escalation = data.careIntelligence.emergencyEscalation;
    final name = s.patientName.isEmpty ? 'Patient' : s.patientName;
    final initials = name
        .split(' ')
        .where((e) => e.isNotEmpty)
        .map((e) => e[0])
        .join()
        .toUpperCase();
    return LiquidGlassBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            GradientHeader(
              kicker: 'In case of emergency',
              title: 'Emergency Medical ID',
              red: true,
              back: () => Navigator.pop(context),
            ),
            ScreenShell(
              children: [
                Container(
                  padding: AppSpacing.cardLarge,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF1A1A2E),
                        Color(0xFF16213E),
                        Color(0xFF0F3460),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x660F3460),
                        blurRadius: 32,
                        offset: Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MEDICAL ID • THALCARE+',
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      Row(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: AppColors.red,
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.red.withValues(alpha: 0.35),
                                  blurRadius: 20,
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                initials.isEmpty ? 'P' : initials,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.lg),
                          Text(
                            name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 26,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      LayoutBuilder(
                        builder: (context, constraints) => GridView.count(
                          crossAxisCount: constraints.maxWidth < 330 ? 1 : 2,
                          crossAxisSpacing: AppSpacing.xs,
                          mainAxisSpacing: AppSpacing.xs,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          childAspectRatio: constraints.maxWidth < 330
                              ? 3.1
                              : 2.15,
                          children: [
                            _Fact(
                              label: 'Condition',
                              value: s.condition.isEmpty
                                  ? 'Beta Thalassemia Major'
                                  : s.condition,
                              icon: Icons.biotech_rounded,
                              color: Colors.redAccent,
                            ),
                            _Fact(
                              label: 'Blood Type',
                              value: s.bloodType.isEmpty ? 'N/A' : s.bloodType,
                              icon: Icons.water_drop_rounded,
                              color: AppColors.red,
                            ),
                            _Fact(
                              label: 'Treating Doctor',
                              value: s.doctorName.isEmpty
                                  ? 'N/A'
                                  : s.doctorName,
                              icon: Icons.medical_services_rounded,
                              color: AppColors.blue,
                            ),
                            _Fact(
                              label: 'Last Transfusion',
                              value: last == null
                                  ? 'N/A'
                                  : DateFormat.MMMd().format(last.date),
                              icon: Icons.calendar_month_rounded,
                              color: Colors.greenAccent,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                CustomCard(
                  child: Row(
                    children: [
                      PremiumIconSurface(
                        icon: Icons.emergency_share_rounded,
                        color: _escalationColor(escalation),
                        size: 42,
                        iconSize: 22,
                        radius: 14,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Emergency Escalation Score',
                              style: TextStyle(
                                color: AppColors.text,
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                              ),
                            ),
                            Text(
                              _escalationText(escalation),
                              style: const TextStyle(
                                color: AppColors.slate,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Chip(
                        label: Text(_escalationLabel(escalation)),
                        backgroundColor: _escalationColor(
                          escalation,
                        ).withValues(alpha: 0.10),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                CustomCard(
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PremiumIconSurface(
                        icon: Icons.warning_rounded,
                        color: AppColors.red,
                        size: 42,
                        iconSize: 22,
                        radius: 14,
                      ),
                      SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          'For Medical Personnel\nThis patient requires packed red blood cells (PRBC) transfusions. Please contact their haematologist before any surgical procedure or invasive intervention.',
                          style: TextStyle(
                            color: Color(0xFF7F1D1D),
                            height: 1.45,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                CustomCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Current Medicines',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (data.medicines.where((m) => m.enabled).isEmpty)
                        const Text(
                          'No medicines added yet. Go to the Meds tab to add.',
                          style: TextStyle(color: AppColors.muted),
                        )
                      else
                        ...data.medicines
                            .where((m) => m.enabled)
                            .map(
                              (m) => Text(
                                '${m.name} • ${m.dosage} (${medicineScheduleLabel(m)})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                PrimaryButton(
                  label: 'Share Emergency Card',
                  icon: Icons.share_rounded,
                  color: AppColors.red,
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('Share medical information?'),
                        content: const Text(
                          'The emergency card includes patient and health details. '
                          'It will be shared as readable text with the app or person '
                          'you choose. Continue only with a trusted recipient.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(dialogContext, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dialogContext, true),
                            child: const Text('Continue to share'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true || !context.mounted) return;
                    await SharePlus.instance.share(
                      ShareParams(
                        text: _shareText(data),
                        subject: 'Emergency Medical ID',
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                PrimaryButton(
                  label: 'Fullscreen Medical Card',
                  icon: Icons.fullscreen_rounded,
                  color: const Color(0xFF1F2937),
                  onPressed: () {
                    AppHaptics.medium();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        fullscreenDialog: true,
                        builder: (_) => const _FullscreenEmergencyCard(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: () {
                    AppHaptics.selection();
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Go Back'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _shareText(MedicineProvider data) {
    final s = data.settings;
    final meds = data.medicines
        .where((m) => m.enabled)
        .map((m) => '- ${m.name} ${m.dosage}')
        .join('\n');
    return 'EMERGENCY MEDICAL ID - ThalCare+\nPatient: ${s.patientName.isEmpty ? 'Patient' : s.patientName}\nBlood Type: ${s.bloodType.isEmpty ? 'N/A' : s.bloodType}\nCondition: ${s.condition.isEmpty ? 'Beta Thalassemia Major' : s.condition}\nDoctor: ${s.doctorName.isEmpty ? 'N/A' : s.doctorName}\n\nCURRENT MEDICINES:\n${meds.isEmpty ? 'None recorded' : meds}\n\nThis patient requires packed red blood cells (PRBC) transfusions.';
  }
}

Color _escalationColor(CareUrgency urgency) {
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

String _escalationLabel(CareUrgency urgency) {
  switch (urgency) {
    case CareUrgency.stable:
      return 'Stable';
    case CareUrgency.approaching:
      return 'Watch';
    case CareUrgency.dueSoon:
      return 'Soon';
    case CareUrgency.delayed:
      return 'Delayed';
    case CareUrgency.criticalAttention:
      return 'Attention';
  }
}

String _escalationText(CareUrgency urgency) {
  switch (urgency) {
    case CareUrgency.stable:
      return 'No urgent pattern detected from local records.';
    case CareUrgency.approaching:
      return 'Care cycle is approaching a watch window.';
    case CareUrgency.dueSoon:
      return 'Transfusion or clinical follow-up may be needed soon.';
    case CareUrgency.delayed:
      return 'Local records suggest care may be delayed.';
    case CareUrgency.criticalAttention:
      return 'Show this card and contact the care team promptly.';
  }
}

class _FullscreenEmergencyCard extends StatelessWidget {
  const _FullscreenEmergencyCard();

  @override
  Widget build(BuildContext context) {
    final data = context.watch<MedicineProvider>();
    final s = data.settings;
    final last = data.transfusions.firstOrNull;
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: SafeArea(
        child: Padding(
          padding: AppSpacing.cardLarge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'SHOW TO MEDICAL STAFF',
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  IconButton.filled(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Expanded(
                child: Container(
                  padding: AppSpacing.cardLarge,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF7F1D1D), Color(0xFF111827)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.patientName.isEmpty ? 'Patient' : s.patientName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 34,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        '${s.bloodType.isEmpty ? 'Blood type unknown' : s.bloodType}  |  ${s.condition.isEmpty ? 'Thalassemia' : s.condition}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _FullFact(
                        label: 'Doctor',
                        value: s.doctorName.isEmpty ? '-' : s.doctorName,
                      ),
                      _FullFact(
                        label: 'Hospital',
                        value: s.hospitalName.isEmpty ? '-' : s.hospitalName,
                      ),
                      _FullFact(
                        label: 'Contact',
                        value: s.contactPhone.isEmpty ? '-' : s.contactPhone,
                      ),
                      _FullFact(
                        label: 'Last transfusion',
                        value: last == null
                            ? '-'
                            : DateFormat.yMMMMd().format(last.date),
                      ),
                      const Spacer(),
                      const Text(
                        'Requires PRBC transfusion care. Contact treating haematologist before invasive procedures.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          height: 1.35,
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
    );
  }
}

class _FullFact extends StatelessWidget {
  const _FullFact({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            color: Colors.white54,
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 19,
          ),
        ),
      ],
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  final String label, value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: Colors.white10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          children: [
            PremiumGlyph(icon: icon, color: color, size: 14, accent: color),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                label.toUpperCase(),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    ),
  );
}
