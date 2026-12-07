import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/providers/medicine_provider.dart';
import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/models/app_models.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/liquid_glass.dart';

class BabyAgeScreen extends StatelessWidget {
  const BabyAgeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final baby = context.watch<MedicineProvider>().baby;
    if (baby == null) {
      return LiquidGlassBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: ListView(
            padding: EdgeInsets.zero,
            children: [
              GradientHeader(
                kicker: "Track your child's",
                title: 'Baby Age Counter',
                back: () => Navigator.pop(context),
              ),
              ScreenShell(
                children: [
                  EmptyState(
                    icon: Icons.child_care_rounded,
                    title: 'No baby profile yet',
                    subtitle:
                        "Enter your child's birth date to start tracking their exact age.",
                    action: PrimaryButton(
                      label: 'Set Up Baby Profile',
                      icon: Icons.child_care_rounded,
                      onPressed: () => _showBabySheet(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final age = calcAge(baby.birthDate);
    final nextBirthday = DateTime(
      DateTime.now().year +
          (DateTime(
                DateTime.now().year,
                baby.birthDate.month,
                baby.birthDate.day,
              ).isBefore(DateTime.now())
              ? 1
              : 0),
      baby.birthDate.month,
      baby.birthDate.day,
    );
    final daysToBirthday = nextBirthday.difference(DateTime.now()).inDays + 1;
    return LiquidGlassBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            GradientHeader(
              kicker: 'Growing every day',
              title: baby.name,
              back: () => Navigator.pop(context),
              action: LiquidGlassPillButton(
                onTap: () => _showBabySheet(context, baby: baby),
                semanticLabel: 'Edit baby profile',
                borderRadius: BorderRadius.circular(16),
                padding: EdgeInsets.zero,
                child: const SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: PremiumGlyph(
                      icon: Icons.edit_rounded,
                      color: Colors.white,
                      size: 20,
                      luminous: true,
                    ),
                  ),
                ),
              ),
              stats: [
                StatChip(
                  icon: Icons.cake_rounded,
                  value: '${age.years}',
                  label: 'Years',
                ),
                StatChip(
                  icon: Icons.calendar_month_rounded,
                  value: '${age.totalDays}',
                  label: 'Days',
                ),
                StatChip(
                  icon: Icons.card_giftcard_rounded,
                  value: '$daysToBirthday',
                  label: 'To B-Day',
                ),
              ],
            ),
            ScreenShell(
              children: [
                CustomCard(
                  child: Column(
                    children: [
                      const Text(
                        'EXACT AGE TODAY',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final compact =
                              constraints.maxWidth < 320 ||
                              MediaQuery.textScalerOf(context).scale(36) > 44;
                          final boxes = [
                            _AgeBox(
                              value: age.years,
                              label: 'Years',
                              color: AppColors.purple,
                            ),
                            _AgeBox(
                              value: age.months,
                              label: 'Months',
                              color: AppColors.brand,
                            ),
                            _AgeBox(
                              value: age.days,
                              label: 'Days',
                              color: AppColors.orange,
                            ),
                          ];
                          if (compact) {
                            return Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: boxes
                                  .map(
                                    (box) => SizedBox(
                                      width:
                                          (constraints.maxWidth -
                                              AppSpacing.xs) /
                                          2,
                                      child: box,
                                    ),
                                  )
                                  .toList(),
                            );
                          }
                          return Row(
                            children: [
                              for (var i = 0; i < boxes.length; i++) ...[
                                if (i > 0) const SizedBox(width: AppSpacing.xs),
                                Expanded(child: boxes[i]),
                              ],
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        '${age.totalDays} total days alive',
                        style: const TextStyle(
                          color: AppColors.purple,
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                CustomCard(
                  child: ListTile(
                    leading: const PremiumIconSurface(
                      icon: Icons.cake_rounded,
                      color: AppColors.orange,
                      size: 40,
                      iconSize: 21,
                      radius: 14,
                    ),
                    title: Text(
                      'Next Birthday in $daysToBirthday days',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    subtitle: Text(
                      DateFormat.yMMMMd().format(nextBirthday),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                CustomCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Birth Details',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Name: ${baby.name}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Date of Birth: ${DateFormat.yMMMMEEEEd().format(baby.birthDate)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  onPressed: () {
                    AppHaptics.light();
                    _showBabySheet(context, baby: baby);
                  },
                  icon: const Icon(Icons.edit),
                  label: const Text('Edit'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    AppHaptics.medium();
                    context.read<MedicineProvider>().clearBaby();
                  },
                  icon: const Icon(Icons.restart_alt, color: AppColors.red),
                  label: const Text(
                    'Reset',
                    style: TextStyle(color: AppColors.red),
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

class _AgeBox extends StatelessWidget {
  const _AgeBox({
    required this.value,
    required this.label,
    required this.color,
  });
  final int value;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: color.withValues(alpha: 0.12)),
    ),
    child: Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        Text(
          label.toUpperCase(),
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

Future<void> _showBabySheet(BuildContext context, {BabyAgeProfile? baby}) {
  final name = TextEditingController(text: baby?.name ?? '');
  var birth = baby?.birthDate ?? DateTime.now();
  var saving = false;
  final sheet = showPremiumBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setModal) => SafeArea(
        child: FractionallySizedBox(
          widthFactor: 1,
          heightFactor: MediaQuery.sizeOf(context).height < 720 ? 0.70 : 0.58,
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              0,
              18,
              MediaQuery.viewInsetsOf(context).bottom + 18,
            ),
            child: CustomCard(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 360),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const PremiumIconSurface(
                            icon: Icons.child_care_rounded,
                            color: AppColors.purple,
                            size: 46,
                            iconSize: 24,
                            radius: 16,
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Baby Profile',
                                  style: TextStyle(
                                    fontSize: 22,
                                    height: 1.05,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.text,
                                  ),
                                ),
                                Text(
                                  'Name and birth date',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      TextField(
                        controller: name,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: "Baby's Name",
                          helperText: 'Used only on this device',
                          prefixIcon: Icon(Icons.badge_rounded),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFDCE6EF)),
                        ),
                        child: ListTile(
                          minVerticalPadding: 14,
                          leading: const Icon(
                            Icons.calendar_month_rounded,
                            color: AppColors.purple,
                          ),
                          title: Text(
                            DateFormat.yMMMd().format(birth),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: AppColors.text,
                            ),
                          ),
                          subtitle: const Text(
                            'Date of birth',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () async {
                            AppHaptics.selection();
                            final picked = await showDatePicker(
                              context: context,
                              firstDate: DateTime(DateTime.now().year - 18),
                              lastDate: DateTime.now(),
                              initialDate: birth,
                            );
                            if (picked != null) setModal(() => birth = picked);
                          },
                        ),
                      ),
                      const SizedBox(height: 22),
                      PrimaryButton(
                        label: saving ? 'Saving...' : 'Save Profile',
                        icon: Icons.save_rounded,
                        onPressed: saving
                            ? null
                            : () async {
                                final provider = context
                                    .read<MedicineProvider>();
                                setModal(() => saving = true);
                                try {
                                  await provider.saveBaby(
                                    BabyAgeProfile(
                                      name: name.text.trim().isEmpty
                                          ? 'Baby'
                                          : name.text.trim(),
                                      birthDate: birth,
                                      savedAt: DateTime.now(),
                                    ),
                                  );
                                  if (context.mounted) Navigator.pop(context);
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Could not save baby profile',
                                        ),
                                      ),
                                    );
                                  }
                                } finally {
                                  if (context.mounted) {
                                    setModal(() => saving = false);
                                  }
                                }
                              },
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
  );
  return sheet.whenComplete(name.dispose);
}
