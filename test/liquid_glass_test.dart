import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:thalcare_flutter/core/providers/medicine_provider.dart';
import 'package:thalcare_flutter/core/services/notification_service.dart';
import 'package:thalcare_flutter/core/services/storage_service.dart';
import 'package:thalcare_flutter/core/theme/app_theme.dart';
import 'package:thalcare_flutter/main.dart';
import 'package:thalcare_flutter/shared/models/app_models.dart';
import 'package:thalcare_flutter/shared/widgets/app_widgets.dart';
import 'package:thalcare_flutter/shared/widgets/liquid_glass.dart';
import 'package:thalcare_flutter/shared/widgets/premium_segmented_control.dart';

void main() {
  StorageService.useInMemoryKeyForTesting();

  group('LiquidGlass primitives', () {
    testWidgets('LiquidGlassSurface renders optical and frosted variants', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: LiquidGlassBackdrop(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LiquidGlassSurface(
                    padding: EdgeInsets.all(16),
                    child: Text('Optical Card'),
                  ),
                  SizedBox(height: 12),
                  LiquidGlassSurface(
                    blurSigma: 20,
                    tint: AppColors.brand,
                    padding: EdgeInsets.all(16),
                    child: Text('Frosted Overlay'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Optical Card'), findsOneWidget);
      expect(find.text('Frosted Overlay'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('LiquidGlassPillButton triggers callback on tap', (
      tester,
    ) async {
      var tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Center(
              child: LiquidGlassPillButton(
                semanticLabel: 'Glass Action',
                onTap: () => tapped++,
                child: const Text('Tap Me'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Tap Me'));
      await tester.pump();
      expect(tapped, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('FloatingGlassTabBar switches tabs and handles narrow widths', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var selected = 0;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: MaterialApp(
            theme: buildAppTheme(),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                extendBody: true,
                body: const LiquidGlassBackdrop(),
                bottomNavigationBar: FloatingGlassTabBar(
                  selectedIndex: selected,
                  onSelected: (index) => setState(() => selected = index),
                  items: const [
                    GlassTabItem(icon: Icons.home_rounded, label: 'Home'),
                    GlassTabItem(icon: Icons.history_rounded, label: 'History'),
                    GlassTabItem(icon: Icons.medication_rounded, label: 'Meds'),
                    GlassTabItem(
                      icon: Icons.bar_chart_rounded,
                      label: 'Reports',
                    ),
                    GlassTabItem(icon: Icons.more_horiz_rounded, label: 'More'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(BackdropFilter), findsOneWidget);
      await tester.tap(find.text('Meds'));
      await tester.pump(const Duration(milliseconds: 450));
      expect(selected, 2);

      await tester.tap(find.text('More'));
      await tester.pump(const Duration(milliseconds: 450));
      expect(selected, 4);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'PremiumSegmentedControl and showPremiumBottomSheet use frosted blur',
      (tester) async {
        var active = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    PremiumSegmentedControl(
                      items: const ['Overview', 'Trends'],
                      selectedIndex: active,
                      onChanged: (i) => active = i,
                    ),
                    PrimaryButton(
                      label: 'Open Sheet',
                      onPressed: () {
                        showPremiumBottomSheet<void>(
                          context: context,
                          showDragHandle: true,
                          builder: (_) => const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('Glass Sheet Body'),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(BackdropFilter), findsOneWidget);

        await tester.tap(find.text('Open Sheet'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Glass Sheet Body'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNWidgets(2));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('RootShell floating Liquid Glass integration', () {
    testWidgets(
      'renders FloatingGlassTabBar without FAB overlap and switches all tabs',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final provider =
            MedicineProvider(
                storage: StorageService(prefs),
                notifications: NotificationService(prefs),
              )
              ..isLoading = false
              ..settings = const AppSettings(
                patientName: 'Test Patient',
                bloodType: 'O+',
                condition: 'Beta Thalassemia Major',
              );
        addTearDown(provider.dispose);

        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ChangeNotifierProvider<MedicineProvider>.value(
            value: provider,
            child: MaterialApp(theme: buildAppTheme(), home: const RootShell()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));

        expect(find.byType(FloatingGlassTabBar), findsOneWidget);

        final tabBarRect = tester.getRect(find.byType(FloatingGlassTabBar));
        final fabFinder = find.byKey(const Key('home_quick_action_fab'));
        expect(fabFinder, findsOneWidget);
        final fabRect = tester.getRect(fabFinder);

        // Quick-action FAB must sit cleanly above the floating glass tab bar.
        expect(fabRect.bottom, lessThanOrEqualTo(tabBarRect.top));

        for (final label in const [
          'History',
          'Meds',
          'Reports',
          'More',
          'Home',
        ]) {
          await tester.tap(find.text(label));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
        }

        expect(tester.takeException(), isNull);
      },
    );
  });
}
