import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers/medicine_provider.dart';
import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/models/app_models.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/patient_avatar.dart';
import '../../shared/widgets/smart_medical_selector.dart';
import '../transfusion/widgets/schedule_edit_sheet.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _patientName = TextEditingController();
  final _dateOfBirth = TextEditingController();
  final _doctorName = TextEditingController();
  final _hospitalName = TextEditingController();
  final _contactPhone = TextEditingController();
  String _bloodType = '';
  String _condition = '';
  String _gender = '';
  String _settingsSignature = '';
  bool _profileSaving = false;
  String? _lastSnackMessage;
  DateTime? _lastSnackAt;

  @override
  void initState() {
    super.initState();
    for (final controller in [
      _patientName,
      _dateOfBirth,
      _doctorName,
      _hospitalName,
      _contactPhone,
    ]) {
      controller.addListener(_onFormChanged);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = context.watch<MedicineProvider>().settings;
    final signature = [
      settings.patientName,
      settings.dateOfBirth,
      settings.gender,
      settings.bloodType,
      settings.condition,
      settings.patientPhotoPath,
      settings.doctorName,
      settings.hospitalName,
      settings.contactPhone,
    ].join('|');
    if (signature != _settingsSignature) {
      _settingsSignature = signature;
      _patientName.text = settings.patientName;
      _dateOfBirth.text = settings.dateOfBirth;
      _gender = settings.gender;
      _doctorName.text = settings.doctorName;
      _hospitalName.text = settings.hospitalName;
      _contactPhone.text = settings.contactPhone;
      _bloodType = settings.bloodType;
      _condition = settings.condition;
    }
  }

  @override
  void dispose() {
    _patientName.dispose();
    _dateOfBirth.dispose();
    _doctorName.dispose();
    _hospitalName.dispose();
    _contactPhone.dispose();
    super.dispose();
  }

  void _onFormChanged() {
    if (mounted) setState(() {});
  }

  bool get _canSaveProfile =>
      _patientName.text.trim().isNotEmpty &&
      _dateOfBirth.text.trim().isNotEmpty &&
      _bloodType.trim().isNotEmpty &&
      _condition.trim().isNotEmpty &&
      _doctorName.text.trim().isNotEmpty &&
      _hospitalName.text.trim().isNotEmpty &&
      _contactPhone.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<MedicineProvider>();
    final s = data.settings;
    final busy = data.isMutating || _profileSaving;
    return LiquidGlassBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            GradientHeader(
              kicker: 'Profile, medical & data preferences',
              title: 'Settings',
              back: () => Navigator.pop(context),
            ),
            ScreenShell(
              children: [
                const SectionTitle('Patient Profile'),
                _SettingsCard(
                  children: [
                    _ProfileAvatarPreview(
                      gender: _gender,
                      dateOfBirth: _dateOfBirth.text,
                      customPhotoPath: s.patientPhotoPath,
                    ),
                    _Field(label: 'Patient Name', controller: _patientName),
                    _DateField(
                      label: 'Date of Birth',
                      controller: _dateOfBirth,
                      hint: 'YYYY-MM-DD',
                    ),
                    _Picker(
                      label: 'Gender',
                      value: _gender,
                      values: const ['', 'Male', 'Female'],
                      onChanged: (v) => setState(() => _gender = v),
                    ),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 390;
                        final bloodType = _Picker(
                          label: 'Blood Type',
                          value: _bloodType,
                          values: const [
                            '',
                            'A+',
                            'A-',
                            'B+',
                            'B-',
                            'AB+',
                            'AB-',
                            'O+',
                            'O-',
                          ],
                          onChanged: (v) => setState(() => _bloodType = v),
                        );
                        final condition = _Picker(
                          label: 'Condition',
                          value: _condition,
                          values: const [
                            '',
                            'Beta Thalassemia Major',
                            'Beta Thalassemia Intermedia',
                            'Alpha Thalassemia',
                            'Sickle Cell Thalassemia',
                            'Other',
                          ],
                          onChanged: (v) => setState(() => _condition = v),
                        );
                        if (compact) {
                          return Column(
                            children: [
                              bloodType,
                              const SizedBox(height: 12),
                              condition,
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: bloodType),
                            const SizedBox(width: 12),
                            Expanded(child: condition),
                          ],
                        );
                      },
                    ),
                  ],
                ),
                const SectionTitle('Medical Contacts'),
                _SettingsCard(
                  children: [
                    SmartMedicalSelector(
                      label: 'Doctor Name',
                      controller: _doctorName,
                      type: MedicalContactType.doctor,
                      loadSuggestions: (type, query) =>
                          data.medicalContactSuggestions(type, query: query),
                      loadRecent: data.recentMedicalContacts,
                      loadFrequent: data.frequentMedicalContacts,
                      onSelected: (value) {
                        unawaited(
                          data.recordMedicalContactSelection(
                            MedicalContactType.doctor,
                            value,
                          ),
                        );
                      },
                    ),
                    SmartMedicalSelector(
                      label: 'Hospital Name',
                      controller: _hospitalName,
                      type: MedicalContactType.hospital,
                      loadSuggestions: (type, query) =>
                          data.medicalContactSuggestions(type, query: query),
                      loadRecent: data.recentMedicalContacts,
                      loadFrequent: data.frequentMedicalContacts,
                      onSelected: (value) {
                        unawaited(
                          data.recordMedicalContactSelection(
                            MedicalContactType.hospital,
                            value,
                          ),
                        );
                      },
                    ),
                    _Field(
                      label: 'Contact Phone',
                      controller: _contactPhone,
                      keyboardType: TextInputType.phone,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _SaveProfileButton(
                  enabled: _canSaveProfile && !busy,
                  loading: busy,
                  onPressed: () => _saveProfile(context, s),
                ),
                const SectionTitle('Reminders'),
                CustomCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: const Icon(
                          Icons.notifications_rounded,
                          color: AppColors.orange,
                        ),
                        title: const Text(
                          'Notifications',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                        subtitle: Text(
                          data.areRemindersActive
                              ? (data.permissionStatus
                                            ?.batteryOptimizationIgnored ==
                                        false
                                    ? 'Enabled (allow unrestricted battery below)'
                                    : 'Medicine reminders enabled')
                              : data.areRemindersScheduledWithFallback
                              ? 'Approximate timing active (allow Exact Alarms below)'
                              : 'Permission required',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        value: data.areRemindersActive,
                        onChanged: busy
                            ? null
                            : (v) async {
                                if (busy) {
                                  debugPrint(
                                    '[SettingsScreen] Toggle ignored, busy',
                                  );
                                  return;
                                }

                                AppHaptics.selection();
                                try {
                                  if (v) {
                                    debugPrint(
                                      '[SettingsScreen] User toggled enable',
                                    );
                                    final provider = context
                                        .read<MedicineProvider>();
                                    final ok = await provider.enableReminders();
                                    if (!context.mounted) return;
                                    if (ok) {
                                      _showSnack(
                                        context,
                                        'Medicine reminders are now active',
                                      );
                                    } else {
                                      final diagnostics = await provider
                                          .refreshNotificationDiagnostics();
                                      if (context.mounted) {
                                        _showSnack(
                                          context,
                                          diagnostics.bestFailureMessage,
                                        );
                                      }
                                    }
                                  } else {
                                    debugPrint(
                                      '[SettingsScreen] User toggled disable',
                                    );
                                    await context
                                        .read<MedicineProvider>()
                                        .disableReminders();
                                  }
                                } catch (_) {
                                  if (context.mounted) {
                                    _showSnack(
                                      context,
                                      'Could not update notifications',
                                    );
                                  }
                                }
                              },
                      ),
                      if (data.shouldShowPermissionWarning)
                        _SettingsPermissionAlertTile(
                          icon: Icons.warning_amber_rounded,
                          color: AppColors.red,
                          title:
                              !(data.permissionStatus?.isNotificationGranted ??
                                  false)
                              ? 'Allow Notifications'
                              : 'Allow Exact Alarms',
                          subtitle:
                              !(data.permissionStatus?.isNotificationGranted ??
                                  false)
                              ? 'Required for medicine alerts when the app is closed'
                              : data.areRemindersScheduledWithFallback
                              ? 'Approximate fallback active; allow Alarms & reminders for exact delivery'
                              : 'Allow Alarms & reminders in system settings so doses fire on time',
                          actionLabel:
                              !(data.permissionStatus?.isNotificationGranted ??
                                  false)
                              ? 'Enable'
                              : 'Fix',
                          onPressed: busy
                              ? null
                              : () async {
                                  AppHaptics.light();
                                  final provider = context
                                      .read<MedicineProvider>();
                                  final notifGranted =
                                      provider
                                          .permissionStatus
                                          ?.isNotificationGranted ??
                                      false;
                                  if (notifGranted &&
                                      provider.settings.notificationsEnabled) {
                                    final granted = await provider
                                        .requestExactAlarmPermission();
                                    if (!context.mounted) return;
                                    _showSnack(
                                      context,
                                      granted
                                          ? 'Exact alarms enabled for ThalCare+'
                                          : 'Exact alarms are off. Allow Alarms & reminders in system settings',
                                    );
                                  } else {
                                    final ok = await provider.enableReminders();
                                    if (!context.mounted) return;
                                    if (ok) {
                                      _showSnack(
                                        context,
                                        'Medicine reminders are now active',
                                      );
                                    } else {
                                      final diagnostics = await provider
                                          .refreshNotificationDiagnostics();
                                      if (context.mounted) {
                                        _showSnack(
                                          context,
                                          diagnostics.bestFailureMessage,
                                        );
                                      }
                                    }
                                  }
                                },
                        ),
                      if (data.isBatteryOptimizationWarningVisible)
                        _SettingsPermissionAlertTile(
                          icon: Icons.battery_alert_rounded,
                          color: AppColors.orange,
                          title: 'Battery Optimization Active',
                          subtitle:
                              'Exempt ThalCare+ so closed-app & Doze reminders are not delayed',
                          actionLabel: 'Allow',
                          onPressed: busy
                              ? null
                              : () async {
                                  AppHaptics.light();
                                  final ok = await context
                                      .read<MedicineProvider>()
                                      .requestBatteryOptimizationExemption();
                                  if (!context.mounted) return;
                                  _showSnack(
                                    context,
                                    ok
                                        ? 'Battery optimization disabled for reliable closed-app reminders'
                                        : 'Battery optimization is still enabled; set Unrestricted in system settings',
                                  );
                                },
                        ),
                      SwitchListTile(
                        secondary: const Icon(
                          Icons.volume_up_rounded,
                          color: AppColors.blue,
                        ),
                        title: const Text(
                          'Reminder Sound',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                        subtitle: const Text('Play sound with alerts'),
                        value: s.reminderSound,
                        onChanged: busy
                            ? null
                            : (v) {
                                AppHaptics.selection();
                                _save(context, s.copyWith(reminderSound: v));
                              },
                      ),
                      _NumberTile(
                        icon: Icons.water_drop_rounded,
                        color: AppColors.red,
                        title: 'Transfusion Threshold',
                        value: s.transfusionThreshold,
                        onChanged: (v) =>
                            _save(context, s.copyWith(transfusionThreshold: v)),
                      ),
                      _NumberTile(
                        icon: Icons.calendar_month_rounded,
                        color: AppColors.purple,
                        title: 'Alert Days Before',
                        value: s.alertDaysBefore,
                        onChanged: (v) =>
                            _save(context, s.copyWith(alertDaysBefore: v)),
                      ),
                    ],
                  ),
                ),
                const SectionTitle('Transfusion Schedule'),
                CustomCard(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: _TransfusionScheduleSettings(settings: s),
                ),
                const SectionTitle('Data'),
                CustomCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      MenuRow(
                        icon: Icons.notifications_active_rounded,
                        color: AppColors.brand,
                        title: 'Send Test Notification',
                        subtitle: 'Confirm reminders are working',
                        onTap: busy
                            ? null
                            : () async {
                                AppHaptics.light();
                                try {
                                  final provider = context
                                      .read<MedicineProvider>();
                                  final result = await provider
                                      .sendTestNotification();
                                  if (!context.mounted) return;
                                  _showSnack(context, result.message);
                                } catch (_) {
                                  if (context.mounted) {
                                    _showSnack(
                                      context,
                                      'Test notification failed. Check notification settings and try again',
                                    );
                                  }
                                }
                              },
                      ),
                      const Divider(height: 1),
                      MenuRow(
                        icon: Icons.build_circle_rounded,
                        color: AppColors.orange,
                        title: 'Repair Reminder System',
                        subtitle: 'Recheck permissions and restore schedules',
                        onTap: busy
                            ? null
                            : () async {
                                AppHaptics.medium();
                                final provider = context
                                    .read<MedicineProvider>();
                                if (!(provider
                                            .permissionStatus
                                            ?.isNotificationGranted ??
                                        false) ||
                                    !(provider
                                            .permissionStatus
                                            ?.isExactAlarmGranted ??
                                        false)) {
                                  await provider.enableReminders();
                                } else if (provider
                                        .permissionStatus
                                        ?.batteryOptimizationIgnored ==
                                    false) {
                                  await provider
                                      .requestBatteryOptimizationExemption();
                                }
                                if (!context.mounted) return;
                                final result = await provider
                                    .repairReminderSystem();
                                if (!context.mounted) return;
                                _showSnack(context, result.message);
                              },
                      ),
                      const Divider(height: 1),
                      MenuRow(
                        icon: Icons.download_rounded,
                        color: AppColors.brand,
                        title: 'Export Backup',
                        subtitle:
                            'Save unencrypted local backup (.thalcarebackup)',
                        onTap: () {
                          AppHaptics.light();
                          _showExportBackupSheet(context);
                        },
                      ),
                      const Divider(height: 1),
                      MenuRow(
                        icon: Icons.upload_rounded,
                        color: AppColors.purple,
                        title: 'Import Backup',
                        subtitle: 'Select .thalcarebackup file from storage',
                        onTap: busy
                            ? null
                            : () {
                                AppHaptics.medium();
                                _startImportBackupFlow(context);
                              },
                      ),
                      const Divider(height: 1),
                      MenuRow(
                        icon: Icons.delete_rounded,
                        color: AppColors.red,
                        title: 'Clear All Data',
                        subtitle: 'Reset medicines, reports and transfusions',
                        danger: true,
                        onTap: busy
                            ? null
                            : () async {
                                final provider = context
                                    .read<MedicineProvider>();
                                final ok = await showDialog<bool>(
                                  context: context,
                                  barrierColor: AppColors.text.withValues(
                                    alpha: 0.26,
                                  ),
                                  builder: (_) => AlertDialog(
                                    title: const Text('Clear All Data?'),
                                    content: const Text(
                                      'This permanently removes local ThalCare data.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () {
                                          AppHaptics.selection();
                                          Navigator.pop(context, false);
                                        },
                                        child: const Text('Cancel'),
                                      ),
                                      FilledButton(
                                        onPressed: () {
                                          AppHaptics.medium();
                                          Navigator.pop(context, true);
                                        },
                                        child: const Text('Clear'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true && context.mounted) {
                                  try {
                                    await provider.clearAll();
                                  } catch (_) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text('Could not clear data'),
                                        ),
                                      );
                                    }
                                  }
                                }
                              },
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

  Future<void> _save(BuildContext context, AppSettings settings) async {
    try {
      await context.read<MedicineProvider>().saveSettings(settings);
    } catch (_) {
      if (context.mounted) {
        _showSnack(context, 'Could not save settings');
      }
    }
  }

  void _showSnack(BuildContext context, String message) {
    final now = DateTime.now();
    if (_lastSnackMessage == message &&
        _lastSnackAt != null &&
        now.difference(_lastSnackAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastSnackMessage = message;
    _lastSnackAt = now;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _saveProfile(BuildContext context, AppSettings current) async {
    if (_profileSaving) return;
    AppHaptics.light();
    final dob = _dateOfBirth.text.trim();
    final parsedDob = DateTime.tryParse(dob);
    if (parsedDob == null ||
        isoDate(parsedDob) != dob ||
        parsedDob.isAfter(DateTime.now())) {
      AppHaptics.medium();
      _showSnack(context, 'Enter a valid date of birth');
      return;
    }
    setState(() => _profileSaving = true);
    try {
      await context.read<MedicineProvider>().saveSettings(
        current.copyWith(
          patientName: _patientName.text.trim(),
          dateOfBirth: dob,
          gender: _gender.trim(),
          bloodType: _bloodType.trim(),
          condition: _condition.trim(),
          doctorName: _doctorName.text.trim(),
          hospitalName: _hospitalName.text.trim(),
          contactPhone: _contactPhone.text.trim(),
        ),
      );
      if (!context.mounted) return;
      AppHaptics.selection();
      _showSnack(context, 'Profile saved successfully');
    } catch (_) {
      if (context.mounted) {
        _showSnack(context, 'Could not save profile');
      }
    } finally {
      if (mounted) setState(() => _profileSaving = false);
    }
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => CustomCard(
    child: Column(
      children: children.expand((w) => [w, const SizedBox(height: 12)]).toList()
        ..removeLast(),
    ),
  );
}

class _SettingsPermissionAlertTile extends StatelessWidget {
  const _SettingsPermissionAlertTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onPressed,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: color.withValues(alpha: 0.22)),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.slate,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        TextButton(onPressed: onPressed, child: Text(actionLabel)),
      ],
    ),
  );
}

class _TransfusionScheduleSettings extends StatelessWidget {
  const _TransfusionScheduleSettings({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final userDate = settings.userNextExpectedDate;
    final userCycle = settings.userCycleIntervalDays;
    final isUserSchedule = userDate != null;
    final next = context.watch<MedicineProvider>().nextExpectedDate;
    final nextText = next == null
        ? 'No upcoming date'
        : DateFormat.yMMMEd().format(next);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const PremiumIconSurface(
              icon: Icons.event_available_rounded,
              color: AppColors.brandDeep,
              size: 36,
              iconSize: 18,
              radius: 12,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Your schedule',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: AppColors.text,
                ),
              ),
            ),
            _SourceBadge(isUser: isUserSchedule),
          ],
        ),
        const SizedBox(height: 12),
        _ScheduleRow(label: 'Next expected', value: nextText),
        if (isUserSchedule) ...[
          const SizedBox(height: 6),
          _ScheduleRow(
            label: 'Pinned date',
            value: DateFormat.yMMMEd().format(userDate),
          ),
        ],
        if (userCycle != null) ...[
          const SizedBox(height: 6),
          _ScheduleRow(label: 'Cycle length', value: '$userCycle days'),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.brandDeep,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                label: Text(
                  isUserSchedule ? 'Edit schedule' : 'Set schedule',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                onPressed: () async {
                  AppHaptics.selection();
                  await showScheduleEditSheet(
                    context,
                    initialDate: userDate,
                    initialCycle: userCycle,
                  );
                },
              ),
            ),
            if (isUserSchedule) ...[
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.red,
                    side: const BorderSide(color: AppColors.red),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text(
                    'Reset',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  onPressed: () async {
                    AppHaptics.medium();
                    await context.read<MedicineProvider>().clearUserSchedule();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Schedule reset to AI prediction'),
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.isUser});

  final bool isUser;

  @override
  Widget build(BuildContext context) {
    final color = isUser ? AppColors.brandDeep : AppColors.teal;
    final label = isUser ? 'YOUR SCHEDULE' : 'AI PREDICTED';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.text,
            fontWeight: FontWeight.w900,
            fontSize: 14,
          ),
        ),
      ],
    );
  }
}

class _ProfileAvatarPreview extends StatelessWidget {
  const _ProfileAvatarPreview({
    required this.gender,
    required this.dateOfBirth,
    required this.customPhotoPath,
  });

  final String gender;
  final String dateOfBirth;
  final String customPhotoPath;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      PatientAvatar(
        gender: gender,
        dateOfBirth: dateOfBirth,
        customPhotoPath: customPhotoPath,
        size: 74,
      ),
      const SizedBox(width: 16),
      const Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Profile Avatar',
              style: TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.w900,
                fontSize: 17,
              ),
            ),
            SizedBox(height: 3),
            Text(
              'Built-in healthcare illustration',
              style: TextStyle(
                color: AppColors.slate,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _Field extends StatefulWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.keyboardType,
  });
  final String label;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    keyboardType: widget.keyboardType,
    decoration: InputDecoration(labelText: widget.label),
    onTap: () => AppHaptics.selection(),
  );
}

class _DateField extends StatelessWidget {
  const _DateField({required this.label, required this.controller, this.hint});

  final String label;
  final TextEditingController controller;
  final String? hint;

  Future<void> _pickDate(BuildContext context) async {
    AppHaptics.selection();
    final today = DateTime.now();
    final current = DateTime.tryParse(controller.text.trim());
    final initialDate = current != null && !current.isAfter(today)
        ? current
        : today;
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: today,
      initialDate: initialDate,
    );
    if (picked == null) return;
    controller.text = isoDate(picked);
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    readOnly: true,
    showCursor: false,
    keyboardType: TextInputType.none,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      suffixIcon: const Icon(Icons.calendar_month_rounded),
    ),
    onTap: () => _pickDate(context),
  );
}

class _SaveProfileButton extends StatelessWidget {
  const _SaveProfileButton({
    required this.enabled,
    required this.loading,
    required this.onPressed,
  });

  final bool enabled;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: AppMotion.fast,
    opacity: enabled ? 1 : 0.55,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: enabled
            ? LinearGradient(
                colors: AppGradients.header.colors,
                stops: AppGradients.header.stops,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : const LinearGradient(
                colors: [Color(0xFFCBD5E1), Color(0xFF94A3B8)],
              ),
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: AppColors.brand.withValues(alpha: 0.20),
                  blurRadius: 28,
                  spreadRadius: -14,
                  offset: const Offset(0, 16),
                ),
              ]
            : const [],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                else
                  const Icon(
                    Icons.verified_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  loading ? 'Saving...' : 'Save Profile',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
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

class _Picker extends StatelessWidget {
  const _Picker({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
  });
  final String label, value;
  final List<String> values;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: values.contains(value) ? value : '',
    isExpanded: true,
    menuMaxHeight: 300,
    dropdownColor: AppColors.surfaceTint,
    borderRadius: BorderRadius.circular(AppRadius.md),
    decoration: InputDecoration(labelText: label),
    selectedItemBuilder: (context) => values
        .map(
          (v) => Align(
            alignment: Alignment.centerLeft,
            child: Text(
              v.isEmpty ? 'Select' : v,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        )
        .toList(),
    items: values
        .map(
          (v) => DropdownMenuItem(
            value: v,
            child: Text(
              v.isEmpty ? 'Select' : v,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        )
        .toList(),
    onChanged: (v) {
      AppHaptics.selection();
      onChanged(v ?? '');
    },
  );
}

class _NumberTile extends StatelessWidget {
  const _NumberTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final Color color;
  final String title;
  final int value;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xs,
    ),
    child: Row(
      children: [
        PremiumIconSurface(
          icon: icon,
          color: color,
          size: 36,
          iconSize: 19,
          radius: 12,
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              Text(
                '$value days',
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 72, maxWidth: 96),
          child: TextFormField(
            initialValue: '$value',
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(isDense: true),
            onTap: () => AppHaptics.selection(),
            onChanged: (v) => onChanged(int.tryParse(v) ?? value),
          ),
        ),
      ],
    ),
  );
}

class _BackupSummary {
  const _BackupSummary({
    required this.version,
    this.exportedAt,
    this.patientName,
    required this.medicines,
    required this.reports,
    required this.transfusions,
    required this.doseHistory,
    required this.symptoms,
    required this.visits,
    required this.stocks,
    required this.profiles,
    required this.bloodDonors,
    required this.growthRecords,
    required this.medicalContacts,
  });
  final int version;
  final DateTime? exportedAt;
  final String? patientName;
  final int medicines;
  final int reports;
  final int transfusions;
  final int doseHistory;
  final int symptoms;
  final int visits;
  final int stocks;
  final int profiles;
  final int bloodDonors;
  final int growthRecords;
  final int medicalContacts;

  factory _BackupSummary.fromExportData(MedicineProvider data) =>
      _BackupSummary(
        version: 1,
        exportedAt: DateTime.now(),
        patientName: data.settings.patientName,
        medicines: data.medicines.length,
        reports: data.labs.length,
        transfusions: data.transfusions.length,
        doseHistory: data.doseHistory.length,
        symptoms: data.symptoms.length,
        visits: data.hospitalVisits.length,
        stocks: data.medicineStocks.length,
        profiles: data.patientProfiles.length,
        bloodDonors: data.bloodDonors.length,
        growthRecords: data.growthRecords.length,
        medicalContacts: data.medicalContactHistory.length,
      );

  factory _BackupSummary.fromParsed(Map<String, dynamic> map) {
    final settingsMap = map['settings'] is Map
        ? Map<String, dynamic>.from(map['settings'] as Map)
        : null;
    final meds = map['medicines'] is List
        ? (map['medicines'] as List).length
        : 0;
    final reports = map['labs'] is List ? (map['labs'] as List).length : 0;
    final trans = map['transfusions'] is List
        ? (map['transfusions'] as List).length
        : 0;
    final dh = map['doseHistory'] is List
        ? (map['doseHistory'] as List).length
        : 0;
    final sym = map['symptoms'] is List ? (map['symptoms'] as List).length : 0;
    final vis = map['hospitalVisits'] is List
        ? (map['hospitalVisits'] as List).length
        : 0;
    final st = map['medicineStocks'] is List
        ? (map['medicineStocks'] as List).length
        : 0;
    final pr = map['patientProfiles'] is List
        ? (map['patientProfiles'] as List).length
        : 0;
    final bd = map['bloodDonors'] is List
        ? (map['bloodDonors'] as List).length
        : 0;
    final gr = map['growthRecords'] is List
        ? (map['growthRecords'] as List).length
        : 0;
    final mc = map['medicalContactHistory'] is List
        ? (map['medicalContactHistory'] as List).length
        : 0;
    return _BackupSummary(
      version: (map['version'] as num?)?.toInt() ?? 0,
      exportedAt: DateTime.tryParse(map['exportedAt'] as String? ?? ''),
      patientName: settingsMap?['patientName'] as String?,
      medicines: meds,
      reports: reports,
      transfusions: trans,
      doseHistory: dh,
      symptoms: sym,
      visits: vis,
      stocks: st,
      profiles: pr,
      bloodDonors: bd,
      growthRecords: gr,
      medicalContacts: mc,
    );
  }
}

void _showExportBackupSheet(BuildContext context) {
  context.read<MedicineProvider>();
  showPremiumBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _ExportBackupSheet(),
  );
}

Future<bool> _confirmPlaintextBackup(
  BuildContext context, {
  required bool share,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          share ? 'Share unencrypted backup?' : 'Export unencrypted backup?',
        ),
        content: const Text(
          'This backup contains sensitive medical information and is not encrypted. '
          'Anyone who can access the file may read it. Continue only if you can '
          'save or share it in a private, trusted place.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(share ? 'Share backup' : 'Save backup'),
          ),
        ],
      ),
    ) ??
    false;

enum _ExportPhase { summary, saving, success, error }

class _ExportBackupSheet extends StatefulWidget {
  const _ExportBackupSheet();

  @override
  State<_ExportBackupSheet> createState() => _ExportBackupSheetState();
}

class _ExportBackupSheetState extends State<_ExportBackupSheet> {
  _ExportPhase _phase = _ExportPhase.summary;
  String? _errorMessage;
  String? _savedFileName;
  String? _savedLocationHint;
  late final _BackupSummary _summary;
  String? _cachedJson;

  @override
  void initState() {
    super.initState();
    final data = context.read<MedicineProvider>();
    _summary = _BackupSummary.fromExportData(data);
  }

  Future<void> _onSaveBackup() async {
    if (!mounted) return;
    final confirmed = await _confirmPlaintextBackup(context, share: false);
    if (!mounted || !confirmed) return;
    AppHaptics.medium();
    setState(() => _phase = _ExportPhase.saving);
    try {
      final provider = context.read<MedicineProvider>();
      final json = provider.exportBackupString();
      _cachedJson = json;
      final now = DateTime.now();
      final defaultName =
          'thalcare_backup_${DateFormat('yyyyMMdd_HHmm').format(now)}.thalcarebackup';
      final bytes = Uint8List.fromList(utf8.encode(json));

      String? outputPath;
      String? fileName = defaultName;

      if (kIsWeb || !Platform.isAndroid) {
        outputPath = await _fallbackShare(json, defaultName, bytes);
        if (outputPath == null) {
          if (mounted) setState(() => _phase = _ExportPhase.summary);
          return;
        }
        fileName = defaultName;
      } else {
        try {
          final picked = await FilePicker.saveFile(
            fileName: defaultName,
            bytes: bytes,
            mimeType: 'application/json',
            dialogTitle: 'Save ThalCare+ Backup',
            type: FileType.custom,
            allowedExtensions: ['thalcarebackup', 'json'],
          );
          outputPath = picked?.toString();
          if (picked != null) {
            final rawPath = picked.toString();
            final sep = rawPath.lastIndexOf('/');
            fileName = sep >= 0 && sep < rawPath.length - 1
                ? rawPath.substring(sep + 1)
                : defaultName;
            if (sep > 0) {
              final hint = rawPath.substring(0, sep);
              final lastSlash = hint.lastIndexOf('/');
              _savedLocationHint = lastSlash >= 0 && lastSlash < hint.length - 1
                  ? '…/${hint.substring(lastSlash + 1)}'
                  : hint;
            }
          }
        } catch (e) {
          final fallback = await _fallbackShare(json, defaultName, bytes);
          outputPath = fallback;
          fileName = defaultName;
        }
      }

      if (outputPath == null) {
        if (!mounted) return;
        setState(() {
          _phase = _ExportPhase.summary;
        });
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Backup save canceled')));
        }
        return;
      }

      if (!mounted) return;
      setState(() {
        _phase = _ExportPhase.success;
        _savedFileName = fileName;
      });
      AppHaptics.selection();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _ExportPhase.error;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<String?> _fallbackShare(
    String json,
    String defaultName,
    Uint8List bytes,
  ) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/$defaultName');
      await file.writeAsBytes(bytes);
      final path = file.path;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              path,
              mimeType: 'application/json',
              name: defaultName,
              length: bytes.length,
            ),
          ],
          subject: 'ThalCare+ Backup',
          text: defaultName,
          fileNameOverrides: [defaultName],
        ),
      );
      return path;
    } catch (_) {
      return null;
    }
  }

  Future<void> _onShareBackup() async {
    if (!mounted) return;
    final confirmed = await _confirmPlaintextBackup(context, share: true);
    if (!mounted || !confirmed) return;
    AppHaptics.light();
    final json =
        _cachedJson ?? context.read<MedicineProvider>().exportBackupString();
    final now = DateTime.now();
    final name =
        'thalcare_backup_${DateFormat('yyyyMMdd_HHmm').format(now)}.thalcarebackup';
    final bytes = Uint8List.fromList(utf8.encode(json));
    try {
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/$name');
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              file.path,
              mimeType: 'application/json',
              name: name,
              length: bytes.length,
            ),
          ],
          subject: 'ThalCare+ Backup',
          text: name,
          fileNameOverrides: [name],
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not share backup file')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.viewInsetsOf(context).bottom + 22;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, safeBottom),
        child: AnimatedSwitcher(
          duration: AppMotion.standard,
          switchInCurve: AppMotion.spring,
          switchOutCurve: AppMotion.exitCurve,
          child: switch (_phase) {
            _ExportPhase.summary => _SummaryView(
              key: const ValueKey('summary'),
              summary: _summary,
              onSave: _onSaveBackup,
            ),
            _ExportPhase.saving => const _LoadingView(
              key: ValueKey('saving'),
              message: 'Preparing backup file…',
            ),
            _ExportPhase.success => _SuccessView(
              key: const ValueKey('success'),
              fileName: _savedFileName ?? 'backup',
              locationHint: _savedLocationHint,
              onDone: () => Navigator.pop(context),
              onShare: _onShareBackup,
            ),
            _ExportPhase.error => _ErrorView(
              key: const ValueKey('error'),
              message: _errorMessage ?? 'Could not save backup',
              onRetry: _onSaveBackup,
              onCancel: () => Navigator.pop(context),
            ),
          },
        ),
      ),
    );
  }
}

class _SummaryView extends StatelessWidget {
  const _SummaryView({super.key, required this.summary, required this.onSave});
  final _BackupSummary summary;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const PremiumIconSurface(
                icon: Icons.backup_rounded,
                color: AppColors.brand,
                size: 48,
                iconSize: 26,
                radius: 16,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Export ThalCare+ Backup',
                      style: TextStyle(
                        color: AppColors.textStrong,
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Unencrypted local snapshot of your records',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          CustomCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _CountRow(
                  icon: Icons.medication_rounded,
                  color: AppColors.brand,
                  title: 'Medicines',
                  count: summary.medicines,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.analytics_rounded,
                  color: AppColors.blue,
                  title: 'Reports',
                  count: summary.reports,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.bloodtype_rounded,
                  color: AppColors.red,
                  title: 'Transfusions',
                  count: summary.transfusions,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.history_rounded,
                  color: AppColors.orange,
                  title: 'Dose History',
                  count: summary.doseHistory,
                ),
                const Divider(height: 1),
                _CountRow(
                  icon: Icons.settings_rounded,
                  color: AppColors.purple,
                  title: 'Settings & Preferences',
                  count: summary.profiles > 0 ? summary.profiles : 1,
                ),
                if (summary.symptoms > 0 ||
                    summary.visits > 0 ||
                    summary.stocks > 0 ||
                    summary.bloodDonors > 0 ||
                    summary.growthRecords > 0) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (summary.symptoms > 0)
                          _MiniChip(
                            label: '${summary.symptoms} Symptoms',
                            color: AppColors.orange,
                          ),
                        if (summary.visits > 0)
                          _MiniChip(
                            label: '${summary.visits} Visits',
                            color: AppColors.purple,
                          ),
                        if (summary.stocks > 0)
                          _MiniChip(
                            label: '${summary.stocks} Medicine Stocks',
                            color: AppColors.teal,
                          ),
                        if (summary.bloodDonors > 0)
                          _MiniChip(
                            label: '${summary.bloodDonors} Blood Donors',
                            color: AppColors.red,
                          ),
                        if (summary.growthRecords > 0)
                          _MiniChip(
                            label: '${summary.growthRecords} Growth Records',
                            color: AppColors.blue,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.brandSoft.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: AppColors.brand.withValues(alpha: 0.18),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: AppColors.brandDeep,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'This backup is unencrypted and contains sensitive medical information. Anyone who can access the saved file can read it. Choose a private location and share it only with someone you trust.',
                    style: TextStyle(
                      color: AppColors.brandDeep,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: 'Save Backup',
            icon: Icons.save_rounded,
            onPressed: onSave,
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text(
              'Cancel',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.count,
  });
  final IconData icon;
  final Color color;
  final String title;
  final int count;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      children: [
        PremiumIconSurface(
          icon: icon,
          color: color,
          size: 36,
          iconSize: 18,
          radius: 12,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
              color: AppColors.text,
            ),
          ),
        ),
        Container(
          constraints: const BoxConstraints(minWidth: 38),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            '$count',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 13,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ],
    ),
  );
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label, required this.color});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: 0.22)),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: 11.5,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}

class _LoadingView extends StatelessWidget {
  const _LoadingView({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 36),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 48,
          height: 48,
          child: CircularProgressIndicator(
            strokeWidth: 3.5,
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.brand),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          message,
          style: const TextStyle(
            color: AppColors.text,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'This should only take a moment',
          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class _SuccessView extends StatelessWidget {
  const _SuccessView({
    super.key,
    required this.fileName,
    this.locationHint,
    required this.onDone,
    required this.onShare,
  });
  final String fileName;
  final String? locationHint;
  final VoidCallback onDone;
  final VoidCallback onShare;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const Center(
          child: PremiumIconSurface(
            icon: Icons.check_circle_rounded,
            color: AppColors.brand,
            size: 68,
            iconSize: 38,
            radius: 999,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Backup saved successfully',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textStrong,
            fontWeight: FontWeight.w900,
            fontSize: 20,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Your records are securely stored',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 18),
        CustomCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'File',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.description_rounded,
                    color: AppColors.brand,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      fileName,
                      style: const TextStyle(
                        color: AppColors.textStrong,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
              if (locationHint != null) ...[
                const SizedBox(height: 12),
                const Text(
                  'Saved to',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.folder_rounded,
                      color: AppColors.blue,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        locationHint!,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        PrimaryButton(
          label: 'Done',
          icon: Icons.done_rounded,
          onPressed: onDone,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: onShare,
          icon: const Icon(Icons.share_rounded, size: 18),
          label: const Text(
            'Share Backup',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.brand,
            side: BorderSide(color: AppColors.brand.withValues(alpha: 0.40)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            minimumSize: const Size(double.infinity, 48),
          ),
        ),
      ],
    ),
  );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onCancel,
  });
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onCancel;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Center(
          child: PremiumIconSurface(
            icon: Icons.error_outline_rounded,
            color: AppColors.red.withValues(alpha: 0.90),
            size: 68,
            iconSize: 38,
            radius: 999,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Could not save backup',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textStrong,
            fontWeight: FontWeight.w900,
            fontSize: 20,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.muted,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 22),
        PrimaryButton(
          label: 'Try Again',
          icon: Icons.refresh_rounded,
          onPressed: onRetry,
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: onCancel,
          icon: const Icon(Icons.close_rounded, size: 18),
          label: const Text(
            'Cancel',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}

Future<void> _startImportBackupFlow(BuildContext context) async {
  try {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Select ThalCare+ Backup',
      type: FileType.any,
    );
    if (file == null) return;
    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selected file could not be read. Nothing changed.'),
          ),
        );
      }
      return;
    }
    if (bytes.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selected file could not be read. Nothing changed.'),
          ),
        );
      }
      return;
    }
    String raw;
    try {
      raw = utf8.decode(bytes);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Invalid backup file: Not a readable text/JSON file. Nothing changed.',
            ),
          ),
        );
      }
      return;
    }
    if (!context.mounted) return;
    unawaited(
      showPremiumBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        isDismissible: true,
        enableDrag: true,
        builder: (_) => _BackupPreviewSheet(rawJson: raw, fileName: file.name),
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not pick backup file: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
    }
  }
}

enum _PreviewState { checking, valid, invalid, importing, done }

class _BackupPreviewSheet extends StatefulWidget {
  const _BackupPreviewSheet({required this.rawJson, required this.fileName});
  final String rawJson;
  final String fileName;

  @override
  State<_BackupPreviewSheet> createState() => _BackupPreviewSheetState();
}

class _BackupPreviewSheetState extends State<_BackupPreviewSheet> {
  _PreviewState _state = _PreviewState.checking;
  _BackupSummary? _summary;
  String? _errorTitle;
  String? _errorBody;

  @override
  void initState() {
    super.initState();
    _validate();
  }

  void _validate() {
    setState(() => _state = _PreviewState.checking);
    Future<void>.delayed(Duration.zero, () {
      if (!mounted) return;
      try {
        final decoded = jsonDecode(widget.rawJson);
        if (decoded is! Map) {
          _setInvalid(
            'Invalid Backup File',
            'Not a valid ThalCare+ backup: File is not valid JSON or has an unexpected format.',
          );
          return;
        }
        final map = Map<String, dynamic>.from(decoded);
        final hasMeds = map.containsKey('medicines');
        final hasTrans = map.containsKey('transfusions');
        final hasLabs = map.containsKey('labs');
        final hasSettings = map.containsKey('settings');
        if (!hasMeds || !hasTrans || !hasLabs || !hasSettings) {
          _setInvalid(
            'Wrong Backup Format',
            'This file is missing required backup sections (medicines, reports, transfusions, or settings). It may not be a ThalCare+ backup.',
          );
          return;
        }
        final version = (map['version'] as num?)?.toInt() ?? 0;
        if (version > 1) {
          _setInvalid(
            'Unsupported Backup Version',
            'This backup was created with a newer version of ThalCare+ (version $version). Please update ThalCare+ to the latest version and try again.',
          );
          return;
        }
        final summary = _BackupSummary.fromParsed(map);
        setState(() {
          _summary = summary;
          _state = _PreviewState.valid;
        });
      } catch (_) {
        _setInvalid(
          'Corrupted or Invalid Backup',
          'Backup file appears corrupted. JSON could not be parsed. Nothing has been changed.',
        );
      }
    });
  }

  void _setInvalid(String title, String body) {
    if (!mounted) return;
    setState(() {
      _errorTitle = title;
      _errorBody = body;
      _state = _PreviewState.invalid;
    });
  }

  Future<void> _onConfirmImport() async {
    AppHaptics.medium();
    setState(() => _state = _PreviewState.importing);
    try {
      final provider = context.read<MedicineProvider>();
      final ok = await provider.importBackupString(widget.rawJson);
      if (!mounted) return;
      if (ok) {
        setState(() => _state = _PreviewState.done);
        AppHaptics.selection();
        await Future<void>.delayed(const Duration(milliseconds: 900));
        if (!mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup imported successfully')),
        );
      } else {
        setState(() {
          _state = _PreviewState.invalid;
          _errorTitle = 'Restore Failed';
          _errorBody =
              provider.backupImportError ??
              'The backup file could not be restored. Local data has not been changed. Try a different backup file.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _state = _PreviewState.invalid;
        _errorTitle = 'Restore Failed';
        _errorBody =
            'The backup file could not be restored. Local data has not been changed. Try a different backup file.';
      });
    }
  }

  Future<void> _onPickDifferent() async {
    Navigator.pop(context);
    _startImportBackupFlow(context);
  }

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.viewInsetsOf(context).bottom + 22;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, safeBottom),
        child: AnimatedSwitcher(
          duration: AppMotion.standard,
          switchInCurve: AppMotion.spring,
          switchOutCurve: AppMotion.exitCurve,
          child: switch (_state) {
            _PreviewState.checking => const _LoadingView(
              key: ValueKey('checking'),
              message: 'Checking backup file…',
            ),
            _PreviewState.valid => _ValidPreview(
              key: const ValueKey('valid'),
              summary: _summary!,
              fileName: widget.fileName,
              importing: false,
              onConfirm: _onConfirmImport,
              onCancel: () => Navigator.pop(context),
            ),
            _PreviewState.importing => _ValidPreview(
              key: const ValueKey('importing'),
              summary: _summary!,
              fileName: widget.fileName,
              importing: true,
              onConfirm: null,
              onCancel: null,
            ),
            _PreviewState.done => const _ImportingDoneView(),
            _PreviewState.invalid => _InvalidPreview(
              key: const ValueKey('invalid'),
              title: _errorTitle ?? 'Invalid Backup File',
              body: _errorBody ?? 'This file cannot be imported.',
              onTryDifferent: _onPickDifferent,
              onCancel: () => Navigator.pop(context),
            ),
          },
        ),
      ),
    );
  }
}

class _ValidPreview extends StatelessWidget {
  const _ValidPreview({
    super.key,
    required this.summary,
    required this.fileName,
    required this.importing,
    required this.onConfirm,
    required this.onCancel,
  });
  final _BackupSummary summary;
  final String fileName;
  final bool importing;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            PremiumIconSurface(
              icon: importing ? Icons.sync_rounded : Icons.task_alt_rounded,
              color: importing ? AppColors.brand : AppColors.brand,
              size: 48,
              iconSize: 26,
              radius: 16,
              pulseGlow: importing ? 0.5 : 0,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    importing ? 'Restoring backup…' : 'Backup Ready to Import',
                    style: const TextStyle(
                      color: AppColors.textStrong,
                      fontWeight: FontWeight.w900,
                      fontSize: 20,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        CustomCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: _MetaCol(
                        label: 'Created',
                        value: summary.exportedAt != null
                            ? DateFormat.yMMMEd().add_jm().format(
                                summary.exportedAt!,
                              )
                            : 'Unknown',
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 36,
                      color: AppColors.border.withValues(alpha: 0.6),
                    ),
                    Expanded(
                      child: _MetaCol(
                        label: 'Format',
                        value: 'v${summary.version}',
                      ),
                    ),
                    if (summary.patientName != null &&
                        summary.patientName!.trim().isNotEmpty) ...[
                      Container(
                        width: 1,
                        height: 36,
                        color: AppColors.border.withValues(alpha: 0.6),
                      ),
                      Expanded(
                        child: _MetaCol(
                          label: 'Patient',
                          value: summary.patientName!,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              _CountRow(
                icon: Icons.medication_rounded,
                color: AppColors.brand,
                title: 'Medicines',
                count: summary.medicines,
              ),
              const Divider(height: 1),
              _CountRow(
                icon: Icons.analytics_rounded,
                color: AppColors.blue,
                title: 'Reports',
                count: summary.reports,
              ),
              const Divider(height: 1),
              _CountRow(
                icon: Icons.bloodtype_rounded,
                color: AppColors.red,
                title: 'Transfusions',
                count: summary.transfusions,
              ),
              const Divider(height: 1),
              _CountRow(
                icon: Icons.history_rounded,
                color: AppColors.orange,
                title: 'Dose History',
                count: summary.doseHistory,
              ),
              const Divider(height: 1),
              _CountRow(
                icon: Icons.settings_rounded,
                color: AppColors.purple,
                title: 'Settings & Profiles',
                count: summary.profiles > 0 ? summary.profiles : 1,
              ),
              if (summary.symptoms > 0 ||
                  summary.visits > 0 ||
                  summary.stocks > 0 ||
                  summary.bloodDonors > 0 ||
                  summary.growthRecords > 0 ||
                  summary.medicalContacts > 0) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (summary.symptoms > 0)
                        _MiniChip(
                          label: '${summary.symptoms} Symptoms',
                          color: AppColors.orange,
                        ),
                      if (summary.visits > 0)
                        _MiniChip(
                          label: '${summary.visits} Visits',
                          color: AppColors.purple,
                        ),
                      if (summary.stocks > 0)
                        _MiniChip(
                          label: '${summary.stocks} Stocks',
                          color: AppColors.teal,
                        ),
                      if (summary.bloodDonors > 0)
                        _MiniChip(
                          label: '${summary.bloodDonors} Donors',
                          color: AppColors.red,
                        ),
                      if (summary.growthRecords > 0)
                        _MiniChip(
                          label: '${summary.growthRecords} Growth',
                          color: AppColors.blue,
                        ),
                      if (summary.medicalContacts > 0)
                        _MiniChip(
                          label: '${summary.medicalContacts} Contacts',
                          color: AppColors.brand,
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED).withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.orange.withValues(alpha: 0.22)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: AppColors.orange,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'This replaces local ThalCare+ medicines, reports, transfusion records, and settings. A recovery snapshot is kept if restore fails.',
                  style: TextStyle(
                    color: Color(0xFF7C2D12),
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        PrimaryButton(
          label: importing ? 'Restoring…' : 'Confirm Import',
          icon: importing ? Icons.sync_rounded : Icons.download_done_rounded,
          onPressed: importing ? null : onConfirm,
        ),
        if (!importing) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onCancel,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text(
              'Cancel',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.slate,
              side: BorderSide(color: AppColors.text.withValues(alpha: 0.12)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              minimumSize: const Size(double.infinity, 48),
            ),
          ),
        ],
      ],
    ),
  );
}

class _MetaCol extends StatelessWidget {
  const _MetaCol({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Text(
        label.toUpperCase(),
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppColors.textStrong,
          fontWeight: FontWeight.w900,
          fontSize: 13,
        ),
      ),
    ],
  );
}

class _InvalidPreview extends StatelessWidget {
  const _InvalidPreview({
    super.key,
    required this.title,
    required this.body,
    required this.onTryDifferent,
    required this.onCancel,
  });
  final String title;
  final String body;
  final VoidCallback onTryDifferent;
  final VoidCallback onCancel;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Center(
          child: PremiumIconSurface(
            icon: Icons.warning_amber_rounded,
            color: AppColors.orange,
            size: 68,
            iconSize: 38,
            radius: 999,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textStrong,
            fontWeight: FontWeight.w900,
            fontSize: 20,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.muted,
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 22),
        PrimaryButton(
          label: 'Try a Different File',
          icon: Icons.folder_open_rounded,
          onPressed: onTryDifferent,
          color: AppColors.orange,
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: onCancel,
          icon: const Icon(Icons.close_rounded, size: 18),
          label: const Text(
            'Cancel',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}

class _ImportingDoneView extends StatelessWidget {
  const _ImportingDoneView();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 36),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: const [
        SizedBox(
          width: 52,
          height: 52,
          child: CircularProgressIndicator(
            strokeWidth: 3.5,
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.brand),
          ),
        ),
        SizedBox(height: 18),
        Text(
          'Restoring backup…',
          style: TextStyle(
            color: AppColors.text,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Your records are being replaced from the backup',
          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}
