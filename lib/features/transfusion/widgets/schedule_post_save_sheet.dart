import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Result returned from [showSchedulePostSaveSheet].
enum SchedulePostSaveResult { keep, reset, dismissed }

/// Show the keep-or-reset bottom sheet that appears after a transfusion
/// is saved while a user-defined schedule is in effect.
Future<SchedulePostSaveResult> showSchedulePostSaveSheet(
  BuildContext context, {
  required DateTime currentUserDate,
  required DateTime predictedDate,
  String sourceLabel = 'Your schedule',
}) async {
  final result = await showModalBottomSheet<SchedulePostSaveResult>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) => _SchedulePostSaveSheet(
      currentUserDate: currentUserDate,
      predictedDate: predictedDate,
      sourceLabel: sourceLabel,
    ),
  );
  return result ?? SchedulePostSaveResult.dismissed;
}

class _SchedulePostSaveSheet extends StatelessWidget {
  const _SchedulePostSaveSheet({
    required this.currentUserDate,
    required this.predictedDate,
    required this.sourceLabel,
  });

  final DateTime currentUserDate;
  final DateTime predictedDate;
  final String sourceLabel;

  String _format(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(d.year, d.month, d.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'today';
    if (diff == 1) return 'tomorrow';
    if (diff > 1 && diff <= 30) return 'in $diff days';
    if (diff < 0 && diff >= -30) return '${diff.abs()} days ago';
    return _shortDate(d);
  }

  String _shortDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.muted.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const _SheetIconBadge(),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Schedule Check',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'You just logged a new transfusion. Your saved schedule was '
              'based on a different reference point. What would you like to do?',
              style: TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            _OptionTile(
              icon: Icons.event_available_rounded,
              color: AppColors.brandDeep,
              title: 'Keep $sourceLabel',
              subtitle:
                  'Next expected: ${_shortDate(currentUserDate)} (${_format(currentUserDate)})',
              onTap: () =>
                  Navigator.of(context).pop(SchedulePostSaveResult.keep),
            ),
            const SizedBox(height: 10),
            _OptionTile(
              icon: Icons.auto_awesome_rounded,
              color: AppColors.teal,
              title: 'Reset to AI prediction',
              subtitle:
                  'AI predicts: ${_shortDate(predictedDate)} (${_format(predictedDate)})',
              onTap: () =>
                  Navigator.of(context).pop(SchedulePostSaveResult.reset),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(SchedulePostSaveResult.dismissed),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                foregroundColor: AppColors.muted,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Decide later',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetIconBadge extends StatelessWidget {
  const _SheetIconBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brand, AppColors.brandDeep],
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandDeep.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.help_outline_rounded,
        color: Colors.white,
        size: 20,
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.18)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: AppColors.text,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.muted,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
