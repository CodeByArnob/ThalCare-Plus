import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:thalcare_flutter/core/providers/medicine_provider.dart';
import 'package:thalcare_flutter/core/services/notification_service.dart';
import 'package:thalcare_flutter/core/services/storage_service.dart';
import 'package:thalcare_flutter/features/emergency/emergency_screen.dart';
import 'package:thalcare_flutter/features/settings/settings_screen.dart';
import 'package:thalcare_flutter/shared/models/app_models.dart';

void main() {
  StorageService.useInMemoryKeyForTesting();

  testWidgets('local backup is labeled unencrypted and export asks first', (
    tester,
  ) async {
    final provider = await _syntheticProvider();
    addTearDown(provider.dispose);
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Export Backup'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export Backup'));
    await tester.pumpAndSettle();

    expect(
      find.text('Unencrypted local snapshot of your records'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save Backup'));
    await tester.pumpAndSettle();

    expect(find.text('Export unencrypted backup?'), findsOneWidget);
    expect(
      find.textContaining('This backup contains sensitive medical information'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
    await tester.pumpAndSettle();
    expect(find.text('Export unencrypted backup?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('emergency card sharing requires explicit confirmation', (
    tester,
  ) async {
    final provider = await _syntheticProvider();
    addTearDown(provider.dispose);
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: EmergencyScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share Emergency Card'));
    await tester.pumpAndSettle();

    expect(find.text('Share medical information?'), findsOneWidget);
    expect(find.textContaining('readable text'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Share medical information?'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<MedicineProvider> _syntheticProvider() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final provider =
      MedicineProvider(
          storage: StorageService(prefs),
          notifications: NotificationService(prefs),
        )
        ..isLoading = false
        ..settings = const AppSettings(
          patientName: 'Synthetic Patient',
          condition: 'Synthetic condition',
          bloodType: 'O+',
        );
  return provider;
}
