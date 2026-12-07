import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/providers/medicine_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/patient_id_format.dart';
import '../../shared/models/app_models.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/patient_avatar.dart';
import '../about/about_screen.dart';
import '../baby_age/baby_age_screen.dart';
import '../care_chat/care_chat_screen.dart';
import '../emergency/emergency_screen.dart';
import '../settings/settings_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<MedicineProvider>();
    final settings = data.settings;
    final name = settings.patientName;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          const GradientHeader(kicker: 'Quick access to', title: 'More'),
          ScreenShell(
            children: [
              CustomCard(
                padding: const EdgeInsets.all(16),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
                child: Row(
                  children: [
                    PatientAvatar(
                      gender: settings.gender,
                      dateOfBirth: settings.dateOfBirth,
                      customPhotoPath: settings.patientPhotoPath,
                      size: 62,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PATIENT PROFILE',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            name.isEmpty ? 'Tap to set up profile' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.text,
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ProfileInfoChip(
                                icon: Icons.bloodtype_rounded,
                                label: 'Blood',
                                value: settings.bloodType.isEmpty
                                    ? 'Unset'
                                    : settings.bloodType,
                                color: AppColors.red,
                              ),
                              ProfileInfoChip(
                                icon: Icons.cake_rounded,
                                label: 'Age',
                                value: _profileAgeLabel(settings.dateOfBirth),
                                color: AppColors.blue,
                              ),
                              ProfileInfoChip(
                                icon: Icons.medical_information_rounded,
                                label: 'Care',
                                value: settings.condition.isEmpty
                                    ? 'Beta Major'
                                    : settings.condition,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppColors.muted),
                  ],
                ),
              ),
              const SectionTitle('Quick Access'),
              CustomCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    MenuRow(
                      icon: Icons.forum_rounded,
                      color: AppColors.teal,
                      title: 'CareChat Assistant',
                      subtitle:
                          'Offline smart data chat for questions and confirmed updates',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CareChatScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    MenuRow(
                      icon: Icons.badge_rounded,
                      color: AppColors.red,
                      title: 'Emergency Medical Card',
                      subtitle: 'Share your medical ID in an emergency',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const EmergencyScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    MenuRow(
                      icon: Icons.child_care_rounded,
                      color: AppColors.purple,
                      title: 'Baby Age Counter',
                      subtitle: "Track your child's exact age",
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const BabyAgeScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    MenuRow(
                      icon: Icons.picture_as_pdf_rounded,
                      color: AppColors.blue,
                      title: 'Export Medical PDF',
                      subtitle: 'Share medicines, transfusions and reports',
                      onTap: () async {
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
                  ],
                ),
              ),
              const SectionTitle('Care Platform'),
              CustomCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _CaregiverModeTile(
                      enabled: settings.caregiverMode,
                      onChanged: (value) =>
                          context.read<MedicineProvider>().saveSettings(
                            settings.copyWith(caregiverMode: value),
                          ),
                    ),
                    const Divider(height: 1),
                    MenuRow(
                      icon: Icons.groups_rounded,
                      color: AppColors.purple,
                      title: 'Patient Profiles',
                      subtitle:
                          '${data.patientProfiles.length} profile${data.patientProfiles.length == 1 ? '' : 's'} prepared locally',
                      onTap: () => _showProfileSheet(context),
                    ),
                    const Divider(height: 1),
                    MenuRow(
                      icon: Icons.bloodtype_rounded,
                      color: AppColors.red,
                      title: 'Blood Donor Tracking',
                      subtitle:
                          '${data.availableDonorCount} likely available of ${data.bloodDonors.length} saved donors',
                      onTap: () => _showDonorSheet(context),
                    ),
                    const Divider(height: 1),
                    MenuRow(
                      icon: Icons.monitor_weight_rounded,
                      color: AppColors.blue,
                      title: 'Growth & Weight Tracking',
                      subtitle: _growthSubtitle(data),
                      onTap: () => _showGrowthSheet(context),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Configuration'),
              CustomCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    MenuRow(
                      icon: Icons.settings_rounded,
                      color: AppColors.brand,
                      title: 'Settings',
                      subtitle: 'Profile, notifications, medical preferences',
                      premiumIcon: true,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SettingsScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    MenuRow(
                      icon: Icons.download_rounded,
                      color: AppColors.blue,
                      title: 'Backup & Restore',
                      subtitle: 'Export or import your data',
                      premiumIcon: true,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SettingsScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              PremiumAppear(
                delay: const Duration(milliseconds: 80),
                child: _DeveloperPrivacyCard(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AboutScreen()),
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

class _CaregiverModeTile extends StatelessWidget {
  const _CaregiverModeTile({required this.enabled, required this.onChanged});

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(AppRadius.lg),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: () => onChanged(!enabled),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.all(8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(
                Colors.white,
                AppColors.purple,
                enabled ? 0.11 : 0.06,
              )!,
              Colors.white,
            ],
          ),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: AppColors.purple.withValues(alpha: enabled ? 0.28 : 0.18),
          ),
        ),
        child: MenuRow(
          icon: Icons.supervisor_account_rounded,
          color: AppColors.purple,
          title: 'Caregiver Mode',
          subtitle: enabled
              ? 'Caregiver summaries and safer sharing are on'
              : 'Turn on simplified care handoff summaries',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                enabled ? 'On' : 'Off',
                style: TextStyle(
                  color: enabled ? AppColors.brandDeep : AppColors.slate,
                  fontWeight: FontWeight.w900,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: 4),
              Switch(value: enabled, onChanged: onChanged),
            ],
          ),
        ),
      ),
    ),
  );
}

String _growthSubtitle(MedicineProvider data) {
  final latest = data.latestGrowthRecord;
  if (latest == null) return 'Add weight and height trends for clinical visits';
  final pieces = <String>[
    if (latest.weightKg != null) '${latest.weightKg!.toStringAsFixed(1)} kg',
    if (latest.heightCm != null) '${latest.heightCm!.toStringAsFixed(1)} cm',
  ];
  final change = data.recentWeightChangeKg;
  if (change != null && change.abs() >= 0.1) {
    pieces.add('${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)} kg');
  }
  return '${pieces.join(' | ')} on ${DateFormat.MMMd().format(latest.date)}';
}

class _DeveloperPrivacyCard extends StatelessWidget {
  const _DeveloperPrivacyCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badges = const [
      _PrivacyBadge(
        icon: Icons.storage_rounded,
        color: AppColors.brand,
        title: 'Local',
        subtitle: 'On device',
      ),
      _PrivacyBadge(
        icon: Icons.wifi_off_rounded,
        color: AppColors.blue,
        title: 'Offline',
        subtitle: 'Works anywhere',
      ),
      _PrivacyBadge(
        icon: Icons.shield_rounded,
        color: AppColors.purple,
        title: 'Private',
        subtitle: 'No tracking',
      ),
    ];
    final cardRadius = BorderRadius.circular(AppRadius.lg);
    return Material(
      color: Colors.transparent,
      borderRadius: cardRadius,
      child: InkWell(
        borderRadius: cardRadius,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: cardRadius,
            gradient: AppGradients.header,
            boxShadow: [
              BoxShadow(
                color: AppColors.brand.withValues(alpha: 0.25),
                blurRadius: 18,
                spreadRadius: -8,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: CustomPaint(
            foregroundPainter: LiquidGlassRimPainter(
              borderRadius: cardRadius,
              strokeWidth: 1.1,
              topAlpha: 0.52,
              midAlpha: 0.18,
              bottomAlpha: 0.28,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        child: const PremiumIconSurface(
                          icon: Icons.code_rounded,
                          color: AppColors.brand,
                          foreground: Colors.white,
                          size: 42,
                          iconSize: 25,
                          radius: 15,
                        ),
                      ),
                      const SizedBox(width: 13),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DEVELOPED BY',
                              style: TextStyle(
                                color: Colors.white70,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              'Arnobrazz',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                height: 1.05,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white70,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        'Privacy',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.86),
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth < 330) {
                        return Column(
                          children: badges
                              .map(
                                (badge) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: badge,
                                ),
                              )
                              .toList(),
                        );
                      }
                      return Row(
                        children: [
                          for (var i = 0; i < badges.length; i++) ...[
                            Expanded(child: badges[i]),
                            if (i != badges.length - 1)
                              const SizedBox(width: 8),
                          ],
                        ],
                      );
                    },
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

class _PrivacyBadge extends StatelessWidget {
  const _PrivacyBadge({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.94, end: 1),
    duration: const Duration(milliseconds: 380),
    curve: Curves.easeOutCubic,
    builder: (context, value, child) => Transform.scale(
      scale: value,
      alignment: Alignment.center,
      child: child,
    ),
    child: Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 14),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.90),
                    fontWeight: FontWeight.w700,
                    fontSize: 9.5,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

String _profileAgeLabel(String dateOfBirth) {
  final parsed = DateTime.tryParse(dateOfBirth.trim());
  if (parsed == null) return 'Unset';
  final age = calcAge(parsed);
  if (!age.valid) return 'Unset';
  if (age.years > 0) return '${age.years}y';
  if (age.months > 0) return '${age.months}m';
  return '${age.days}d';
}

Future<void> _showProfileSheet(BuildContext context) {
  final name = TextEditingController();
  final relationship = TextEditingController(text: 'Family');
  return showPremiumBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final data = context.watch<MedicineProvider>();
      return Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 22,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Patient Profiles',
                style: TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                ),
              ),
              const SizedBox(height: 12),
              ...data.patientProfiles.map(
                (profile) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const PremiumIconSurface(
                    icon: Icons.person_rounded,
                    color: AppColors.brand,
                    size: 40,
                    iconSize: 22,
                    radius: 20,
                  ),
                  title: Text(
                    profile.name,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  subtitle: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${profile.relationship} • ID: ${compactPatientId(profile.patientId)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy full Patient ID',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: profile.patientId),
                          );
                        },
                      ),
                    ],
                  ),
                  trailing: profile.isDefault
                      ? const Chip(label: Text('Primary'))
                      : null,
                ),
              ),
              const Divider(),
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'New profile name',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: relationship,
                decoration: const InputDecoration(labelText: 'Relationship'),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Add Profile',
                icon: Icons.add_rounded,
                onPressed: () async {
                  final provider = context.read<MedicineProvider>();
                  await provider.savePatientProfile(
                    provider.newPatientProfile(
                      name: name.text,
                      relationship: relationship.text,
                    ),
                  );
                  name.clear();
                  relationship.text = 'Family';
                },
              ),
            ],
          ),
        ),
      );
    },
  ).whenComplete(() {
    name.dispose();
    relationship.dispose();
  });
}

Future<void> _showDonorSheet(BuildContext context) {
  final name = TextEditingController();
  final phone = TextEditingController();
  final notes = TextEditingController();
  var bloodType = '';
  DateTime? lastDonation;
  return showPremiumBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setModal) {
        final data = context.watch<MedicineProvider>();
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 22,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Blood Donors',
                  style: TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                  ),
                ),
                const SizedBox(height: 12),
                if (data.bloodDonors.isEmpty)
                  const Text(
                    'No donors saved yet.',
                    style: TextStyle(color: AppColors.muted),
                  )
                else
                  ...data.bloodDonors
                      .take(4)
                      .map(
                        (donor) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            donor.isLikelyEligible()
                                ? Icons.verified_rounded
                                : Icons.schedule_rounded,
                            color: donor.isLikelyEligible()
                                ? AppColors.brand
                                : AppColors.orange,
                          ),
                          title: Text(
                            donor.name,
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          subtitle: Text('${donor.bloodType} | ${donor.phone}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_rounded),
                            onPressed: () => context
                                .read<MedicineProvider>()
                                .deleteBloodDonor(donor.id),
                          ),
                        ),
                      ),
                const Divider(),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Donor name'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: bloodType,
                  isExpanded: true,
                  menuMaxHeight: 280,
                  dropdownColor: AppColors.surfaceTint,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  decoration: const InputDecoration(labelText: 'Blood type'),
                  items:
                      const [
                            '',
                            'A+',
                            'A-',
                            'B+',
                            'B-',
                            'AB+',
                            'AB-',
                            'O+',
                            'O-',
                          ]
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(
                                value.isEmpty ? 'Select' : value,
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
                  onChanged: (value) => setModal(() => bloodType = value ?? ''),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone'),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    lastDonation == null
                        ? 'Last donation unknown'
                        : DateFormat.yMMMd().format(lastDonation!),
                  ),
                  trailing: const Icon(Icons.calendar_month_rounded),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                      initialDate: lastDonation ?? DateTime.now(),
                    );
                    if (picked != null) {
                      setModal(() => lastDonation = picked);
                    }
                  },
                ),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: 'Save Donor',
                  icon: Icons.save_rounded,
                  onPressed: () async {
                    final provider = context.read<MedicineProvider>();
                    await provider.saveBloodDonor(
                      provider.newBloodDonor(
                        name: name.text,
                        bloodType: bloodType,
                        phone: phone.text,
                        lastDonationDate: lastDonation,
                        notes: notes.text,
                      ),
                    );
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
              ],
            ),
          ),
        );
      },
    ),
  ).whenComplete(() {
    name.dispose();
    phone.dispose();
    notes.dispose();
  });
}

Future<void> _showGrowthSheet(BuildContext context) {
  final weight = TextEditingController();
  final height = TextEditingController();
  final notes = TextEditingController();
  var date = DateTime.now();
  return showPremiumBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setModal) {
        final data = context.watch<MedicineProvider>();
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 22,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Growth Tracking',
                  style: TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                  ),
                ),
                const SizedBox(height: 12),
                if (data.growthRecords.isNotEmpty)
                  ...data.growthRecords
                      .take(3)
                      .map(
                        (record) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.monitor_weight_rounded,
                            color: AppColors.purple,
                          ),
                          title: Text(
                            DateFormat.yMMMd().format(record.date),
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          subtitle: Text(
                            [
                              if (record.weightKg != null)
                                '${record.weightKg!.toStringAsFixed(1)} kg',
                              if (record.heightCm != null)
                                '${record.heightCm!.toStringAsFixed(1)} cm',
                            ].join(' | '),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_rounded),
                            onPressed: () => context
                                .read<MedicineProvider>()
                                .deleteGrowthRecord(record.id),
                          ),
                        ),
                      ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(DateFormat.yMMMd().format(date)),
                  trailing: const Icon(Icons.calendar_month_rounded),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                      initialDate: date,
                    );
                    if (picked != null) setModal(() => date = picked);
                  },
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: weight,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Weight kg',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: height,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Height cm',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: 'Save Growth Record',
                  icon: Icons.save_rounded,
                  onPressed: () async {
                    final provider = context.read<MedicineProvider>();
                    await provider.saveGrowthRecord(
                      provider.newGrowthRecord(
                        date: date,
                        weightKg: double.tryParse(weight.text),
                        heightCm: double.tryParse(height.text),
                        notes: notes.text,
                      ),
                    );
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
              ],
            ),
          ),
        );
      },
    ),
  ).whenComplete(() {
    weight.dispose();
    height.dispose();
    notes.dispose();
  });
}
