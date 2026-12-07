import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/liquid_glass.dart';

const String kAppVersion = '1.0.0+1';
const _feedbackRecipient = 'arnobrazz.dev@gmail.com';
const _feedbackSubject = 'ThalCare+ Feedback / Bug Report';

String _feedbackEmailBody() =>
    '''Hello ThalCare+ Developer,

I would like to share feedback or report an issue about ThalCare+.

**Feedback / Problem:**
[Please describe your feedback or issue here]

**Steps to reproduce (if applicable):**
[Write the steps here]

**Expected result:**
[Describe what you expected]

**Actual result:**
[Describe what happened]

**App Version:** $kAppVersion
**Device:** [Automatically insert device model and Android version if available]

Thank you.''';

Future<void> _openFeedbackEmail(BuildContext context) async {
  final body = _feedbackEmailBody();
  final uri = Uri(
    scheme: 'mailto',
    path: _feedbackRecipient,
    query:
        'subject=${Uri.encodeComponent(_feedbackSubject)}&body=${Uri.encodeComponent(body)}',
  );

  try {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      await _fallbackCopyToClipboard(context, body);
    }
  } on Exception {
    if (context.mounted) {
      await _fallbackCopyToClipboard(context, body);
    }
  }
}

Future<void> _fallbackCopyToClipboard(BuildContext context, String body) async {
  await Clipboard.setData(ClipboardData(text: body));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text(
        'No email app was found. The editable feedback template was copied to your clipboard.',
      ),
    ),
  );
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LiquidGlassBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            GradientHeader(
              kicker: 'Private healthcare companion',
              title: 'About ThalCare+',
              back: () => Navigator.pop(context),
            ),
            ScreenShell(
              children: [
                PremiumAppear(
                  delay: const Duration(milliseconds: 0),
                  child: const _HeroCard(),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 60),
                  child: const SectionTitle('About ThalCare+'),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 80),
                  child: const _InfoCard(
                    icon: Icons.favorite_rounded,
                    color: AppColors.red,
                    title: 'Built for calmer care',
                    body:
                        'ThalCare+ was created to help thalassemia families keep daily medicine, transfusion cycles, lab trends, and emergency details organized in one gentle offline app.\n\nThalCare+ is a supportive organizational companion only. It is NOT a diagnostic or prescription tool. Always consult your doctor for medical treatment decisions.',
                  ),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 140),
                  child: const SectionTitle('Offline-First Architecture'),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 160),
                  child: const _InfoCard(
                    icon: Icons.wifi_off_rounded,
                    color: AppColors.slate,
                    title: 'Works without internet',
                    body:
                        'Every feature, including reminders, lab tracking, transfusion schedules, and the emergency card, runs entirely on this device. Reminders are scheduled locally. Your data never leaves this device unless you explicitly export or share it using the standard Android share sheet.',
                  ),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 220),
                  child: const SectionTitle('Privacy & Data'),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 240),
                  child: const _InfoCard(
                    icon: Icons.shield_rounded,
                    color: AppColors.brand,
                    title: 'Privacy-first by design',
                    body:
                        'Your medical data is stored on this device using encrypted storage. There are no accounts, no tracking dashboards, no analytics, and no cloud sync required to use the core app. Backups and restores are user-controlled: you create export files and choose when and where to share them.',
                  ),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 300),
                  child: const SectionTitle('Core Features'),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 320),
                  child: const _FeatureGrid(),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 380),
                  child: const SectionTitle('Version & Release Notes'),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 400),
                  child: const _VersionCard(),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 460),
                  child: const SectionTitle('About the Developer'),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 480),
                  child: const _DeveloperCard(),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 540),
                  child: const SectionTitle('Report a Problem'),
                ),
                PremiumAppear(
                  delay: const Duration(milliseconds: 560),
                  child: _FeedbackCard(),
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard();

  @override
  Widget build(BuildContext context) => CustomCard(
    padding: AppSpacing.cardLarge,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PremiumBrandMark(size: 64),
            const SizedBox(width: AppSpacing.md),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ThalCare+',
                    style: TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w900,
                      fontSize: 25,
                      height: 1,
                    ),
                  ),
                  SizedBox(height: AppSpacing.xs),
                  Text(
                    'Version $kAppVersion',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        const Text(
          'A calm, offline medical companion for tracking thalassemia care with reminders, reports, and emergency-ready information.',
          style: TextStyle(
            color: AppColors.slate,
            fontWeight: FontWeight.w800,
            height: 1.35,
          ),
        ),
      ],
    ),
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => CustomCard(
    padding: AppSpacing.card,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PremiumIconSurface(
          icon: icon,
          color: color,
          size: 44,
          iconSize: 23,
          radius: 15,
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                body,
                style: const TextStyle(
                  color: AppColors.slate,
                  fontWeight: FontWeight.w700,
                  height: 1.32,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _VersionCard extends StatelessWidget {
  const _VersionCard();

  @override
  Widget build(BuildContext context) => CustomCard(
    padding: AppSpacing.card,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const PremiumIconSurface(
              icon: Icons.new_releases_rounded,
              color: AppColors.orange,
              size: 44,
              iconSize: 23,
              radius: 15,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Version $kAppVersion',
                    style: TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: AppSpacing.xxs),
                  Text(
                    'Current release: what ThalCare+ does today',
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
        const SizedBox(height: AppSpacing.md),
        const _BulletRow(
          text:
              'Medicine reminders with configurable schedules, custom weekly days, and multiple reminder times.',
        ),
        const SizedBox(height: AppSpacing.xs),
        const _BulletRow(
          text:
              'Lab report tracking for Hemoglobin and Ferritin with trend charts and PDF export.',
        ),
        const SizedBox(height: AppSpacing.xs),
        const _BulletRow(
          text:
              'Transfusion cycle tracking with predicted next transfusion date.',
        ),
        const SizedBox(height: AppSpacing.xs),
        const _BulletRow(
          text:
              'Offline emergency medical ID card with patient details and emergency contacts.',
        ),
        const SizedBox(height: AppSpacing.xs),
        const _BulletRow(
          text:
              'CareChat offline assistant for adding records using natural language.',
        ),
      ],
    ),
  );
}

class _BulletRow extends StatelessWidget {
  const _BulletRow({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        margin: const EdgeInsets.only(top: 7),
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          color: AppColors.brand,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.slate,
            fontWeight: FontWeight.w700,
            height: 1.32,
          ),
        ),
      ),
    ],
  );
}

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid();

  static const _features = [
    (
      Icons.notifications_active_rounded,
      AppColors.orange,
      'Medicine reminders',
    ),
    (Icons.water_drop_rounded, AppColors.red, 'Transfusion tracking'),
    (Icons.favorite_rounded, AppColors.red, 'Hb reports'),
    (Icons.science_rounded, AppColors.orange, 'Ferritin tracking'),
    (Icons.storage_rounded, AppColors.brand, 'Offline storage'),
    (Icons.badge_rounded, AppColors.purple, 'Emergency card'),
    (Icons.picture_as_pdf_rounded, AppColors.blue, 'PDF export'),
    (Icons.wifi_off_rounded, AppColors.slate, 'No account needed'),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final twoColumns = constraints.maxWidth >= 360;
      return GridView.count(
        crossAxisCount: twoColumns ? 2 : 1,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: AppSpacing.xs,
        mainAxisSpacing: AppSpacing.xs,
        childAspectRatio: twoColumns ? 2.65 : 4.1,
        children: [
          for (final feature in _features)
            _FeatureTile(
              icon: feature.$1,
              color: feature.$2,
              label: feature.$3,
            ),
        ],
      );
    },
  );
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => CustomCard(
    padding: const EdgeInsets.all(AppSpacing.sm),
    child: Row(
      children: [
        PremiumIconSurface(
          icon: icon,
          color: color,
          size: 34,
          iconSize: 18,
          radius: 12,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w900,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );
}

class _DeveloperCard extends StatelessWidget {
  const _DeveloperCard();

  @override
  Widget build(BuildContext context) => CustomCard(
    padding: AppSpacing.card,
    color: AppColors.brandSoft,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PremiumIconSurface(
          icon: Icons.code_rounded,
          color: AppColors.brand,
          size: 52,
          iconSize: 27,
          radius: 18,
        ),
        const SizedBox(width: AppSpacing.md),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Arnobrazz',
                style: TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
              SizedBox(height: AppSpacing.xxs),
              Text(
                'Built with care for families managing long-term treatment routines.',
                style: TextStyle(
                  color: AppColors.slate,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _FeedbackCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) => CustomCard(
    padding: AppSpacing.card,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PremiumIconSurface(
              icon: Icons.feedback_rounded,
              color: AppColors.blue,
              size: 44,
              iconSize: 23,
              radius: 15,
            ),
            const SizedBox(width: AppSpacing.md),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Send feedback',
                    style: TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: AppSpacing.xs),
                  Text(
                    'Use the button below to share feedback or report an issue via your preferred app.',
                    style: TextStyle(
                      color: AppColors.slate,
                      fontWeight: FontWeight.w700,
                      height: 1.32,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        PrimaryButton(
          label: 'Report a Problem or Send Feedback',
          icon: Icons.share_rounded,
          onPressed: () => _openFeedbackEmail(context),
        ),
      ],
    ),
  );
}
