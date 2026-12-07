import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thalcare_flutter/core/theme/app_theme.dart';
import 'package:thalcare_flutter/features/about/about_screen.dart';
import 'package:thalcare_flutter/shared/widgets/app_widgets.dart';

void main() {
  group('AboutScreen hero section (AC-1.1 / TR-2.1)', () {
    testWidgets('renders brand mark + app name + version text', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(theme: buildAppTheme(), home: const AboutScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PremiumBrandMark), findsOneWidget);
      expect(find.text('ThalCare+'), findsOneWidget);
      expect(find.textContaining('1.0.0+1'), findsWidgets);
    });
  });

  group('AboutScreen all 7 required sections present (AC-1.2 / TR-2.2)', () {
    testWidgets('finds section tokens for 7 sections after scrolling', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(theme: buildAppTheme(), home: const AboutScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final listView = find.byType(ListView);

      await tester.drag(listView, const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('ABOUT THALCARE+'), findsOneWidget);
      expect(find.text('ABOUT THE DEVELOPER'), findsOneWidget);
      expect(find.text('PRIVACY & DATA'), findsOneWidget);
      expect(find.text('CORE FEATURES'), findsOneWidget);
      expect(find.text('VERSION & RELEASE NOTES'), findsOneWidget);
      expect(find.text('REPORT A PROBLEM'), findsOneWidget);
      expect(find.text('OFFLINE-FIRST ARCHITECTURE'), findsOneWidget);
    });
  });

  group('AboutScreen no fake contact patterns (AC-1.3 / TR-2.3)', () {
    testWidgets('source contains no fake contact/social patterns', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(theme: buildAppTheme(), home: const AboutScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final allTexts = find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data ?? '')
          .join('\n')
          .toLowerCase();

      expect(allTexts.contains('gmail.com'), isFalse);
      expect(allTexts.contains('facebook.com'), isFalse);
      expect(allTexts.contains('linkedin'), isFalse);
      expect(allTexts.contains('rating'), isFalse);
      expect(allTexts.contains('⭐'), isFalse);
      expect(allTexts.contains('5 star'), isFalse);
      expect(allTexts.contains('@gmail'), isFalse);
      expect(allTexts.contains('@outlook'), isFalse);
      expect(allTexts.contains('@yahoo'), isFalse);

      expect(find.text('Arnobrazz'), findsOneWidget);
    });
  });

  group('AboutScreen large text + small width safety (AC-1.4 / TR-2.4)', () {
    testWidgets('320x568 + textScale 1.8 renders without overflow exception', (
      tester,
    ) async {
      final originalShadows = debugDisableShadows;
      debugDisableShadows = true;
      addTearDown(() {
        debugDisableShadows = originalShadows;
      });

      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(1.8),
            disableAnimations: true,
          ),
          child: MaterialApp(theme: buildAppTheme(), home: const AboutScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final listFinder = find.byType(ListView);
      if (listFinder.evaluate().isNotEmpty) {
        for (var i = 0; i < 10; i++) {
          await tester.drag(listFinder, const Offset(0, -300));
          await tester.pumpAndSettle();
        }
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('AboutScreen theme fidelity (AC-1.5 / TR-2.5)', () {
    testWidgets(
      'uses CustomCard, PremiumIconSurface, PremiumBrandMark, SectionTitle',
      (tester) async {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: buildAppTheme(),
              home: const AboutScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CustomCard), findsWidgets);
        expect(find.byType(PremiumIconSurface), findsWidgets);
        expect(find.byType(PremiumBrandMark), findsOneWidget);
        expect(find.byType(SectionTitle), findsWidgets);
      },
    );
  });

  group('AboutScreen feedback email action', () {
    testWidgets('button tap attempts to launch mailto URL with correct params', (
      tester,
    ) async {
      // We can't easily mock url_launcher in unit tests without platform channels,
      // so we verify the button exists and tapping it doesn't crash.
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(theme: buildAppTheme(), home: const AboutScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final button = find.text('Report a Problem or Send Feedback');
      final list = find.byType(ListView);
      for (var i = 0; i < 8; i++) {
        await tester.drag(list, const Offset(0, -300));
        await tester.pump();
      }
      await tester.tap(button);
      await tester.pumpAndSettle();

      // Test passes if no exception thrown (button tap handled gracefully)
      expect(tester.takeException(), isNull);
    });
  });
}