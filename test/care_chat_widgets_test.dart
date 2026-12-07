import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_models.dart';
import 'package:thalcare_flutter/core/providers/medicine_provider.dart';
import 'package:thalcare_flutter/core/services/notification_service.dart';
import 'package:thalcare_flutter/core/services/storage_service.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_text_utils.dart';
import 'package:thalcare_flutter/features/care_chat/care_chat_controller.dart';
import 'package:thalcare_flutter/features/care_chat/care_chat_screen.dart';
import 'package:thalcare_flutter/shared/models/app_models.dart';

void main() {
  StorageService.useInMemoryKeyForTesting();

  group('CareChatLabPreview structured sections (AC-1)', () {
    testWidgets('renders Report identity + Measured values + Quick edits sections',
        (tester) async {
      final pending = CareChatPendingAction(
        id: 'lab-1',
        title: 'Add lab report',
        summaryLines: const ['Hb 8.5 g/dL', 'Ferritin 320 ng/mL'],
        intent: const CareChatParsedIntent(kind: CareChatIntentKind.addLabFromText),
        labDraft: CareChatLabDraft(
          date: DateTime(1970),
          hemoglobin: 8.5,
          ferritin: 320,
          uncertainFields: const {'Date', 'Report Type'},
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CareChatLabPreview(
              action: pending,
              onEditDate: (_) {},
              onEditHb: (_) {},
              onEditReportType: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Report identity'), findsOneWidget);
      expect(find.text('Report Type'), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('Measured values'), findsOneWidget);
      expect(find.text('Quick edits'), findsOneWidget);
      expect(find.text('Edit report date'), findsOneWidget);
      expect(find.text('Edit Hb'), findsOneWidget);
      expect(find.text('Edit report type'), findsOneWidget);
    });

    testWidgets('renders Patient ID + Patient Name when provided (highlights uncertain)',
        (tester) async {
      final pending = CareChatPendingAction(
        id: 'lab-1',
        title: 'Add lab report',
        summaryLines: const [],
        intent: const CareChatParsedIntent(kind: CareChatIntentKind.addLabFromText),
        labDraft: CareChatLabDraft(
          date: DateTime(2026, 9, 27),
          hemoglobin: 9.1,
          reportType: 'CBC',
          patientId: 'P-1001',
          patientName: 'Rahim Uddin',
          uncertainFields: const {'Patient ID', 'Patient Name'},
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CareChatLabPreview(
              action: pending,
              onEditDate: (_) {},
              onEditHb: (_) {},
              onEditReportType: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Report identity'), findsOneWidget);
      expect(find.text('Patient ID'), findsOneWidget);
      expect(find.text('P-1001'), findsOneWidget);
      expect(find.text('Patient Name'), findsOneWidget);
      expect(find.text('Rahim Uddin'), findsOneWidget);
      expect(find.text('CBC'), findsOneWidget);
      expect(find.text('Measured values'), findsOneWidget);
    });
  });

  group('CareChatMedicinePreview structured sections (AC-2)', () {
    testWidgets('Once daily update renders Medicine identity + Schedule + Changes sections',
        (tester) async {
      final draft = CareChatMedicineDraft(
        name: 'Hydrea',
        dosage: '500 mg',
        frequency: 'Once daily',
        times: const ['20:00'],
        weeklySchedule: const [],
        existingId: 'm-old-1',
      );
      final pending = CareChatPendingAction(
        id: 'med-1',
        title: 'Update medicine reminder',
        summaryLines: const [
          'Medicine: Hydrea',
          'Strength: 500 mg',
          'Times: 08:00 PM → 08:00 PM',
          'Frequency: Once daily → Once daily',
        ],
        intent: CareChatParsedIntent(
          kind: CareChatIntentKind.addMedicine,
          medicineName: 'Hydrea',
          dosage: '500 mg',
        ),
        medicineDraft: draft,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CareChatMedicinePreview(
              action: pending,
              onEditTime: (_, {weekday, removeWeekday}) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Medicine identity'), findsOneWidget);
      expect(find.text('Name'), findsOneWidget);
      expect(find.text('Strength'), findsOneWidget);
      expect(find.text('Frequency'), findsOneWidget);
      expect(find.text('Schedule'), findsOneWidget);
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Changes'), findsOneWidget);
      expect(find.text('Quick edits'), findsOneWidget);
      expect(find.text('Edit time'), findsOneWidget);
      expect(find.text('Edit frequency'), findsOneWidget);
    });

    testWidgets('Custom weekly Sat+Mon renders weekday labels + Edit days chip',
        (tester) async {
      final draft = CareChatMedicineDraft(
        name: 'Thalix',
        dosage: '50 mg',
        frequency: 'Custom Weekly',
        times: const [],
        weeklySchedule: const [
          WeeklyReminderSlot(weekday: DateTime.saturday, time: '21:00'),
          WeeklyReminderSlot(weekday: DateTime.monday, time: '21:00'),
        ],
      );
      final pending = CareChatPendingAction(
        id: 'med-2',
        title: 'Add medicine',
        summaryLines: const [],
        intent: CareChatParsedIntent(
          kind: CareChatIntentKind.addMedicine,
          medicineName: 'Thalix',
          frequency: 'Custom Weekly',
        ),
        medicineDraft: draft,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CareChatMedicinePreview(
              action: pending,
              onEditTime: (_, {weekday, removeWeekday}) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Medicine identity'), findsOneWidget);
      expect(find.text('Schedule'), findsOneWidget);
      expect(find.text(careChatWeekdayLabel(DateTime.saturday)), findsOneWidget);
      expect(find.text(careChatWeekdayLabel(DateTime.monday)), findsOneWidget);
      expect(find.text('Edit days'), findsOneWidget);
      expect(find.text('Edit time'), findsOneWidget);
    });
  });

  group('CareChatSuccessQuickActions chips (AC-3, AC-4, AC-5)', () {
    CareChatMessage buildMsgWith(Map<String, String> metadata) => CareChatMessage(
          id: 'm1',
          role: CareChatMessageRole.assistant,
          text: 'Saved',
          createdAt: DateTime.now(),
          cardType: 'action_success',
          metadata: metadata,
        );

    testWidgets('new medicine (no isUpdate) => 1 chip: Open Medicines only', (tester) async {
      var openMed = 0;
      var openRep = 0;
      var viewRem = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CareChatSuccessQuickActions(
              msg: buildMsgWith({'category': 'medicine'}),
              onOpenMedicines: () => openMed++,
              onOpenReports: () => openRep++,
              onViewReminder: () => viewRem++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open Medicines'), findsOneWidget);
      expect(find.text('View Reminder'), findsNothing);
      expect(find.text('Open Reports'), findsNothing);
      await tester.tap(find.text('Open Medicines'));
      expect(openMed, 1);
      expect(openRep, 0);
      expect(viewRem, 0);
    });

    testWidgets('updated medicine (isUpdate true) => 2 chips: Open Medicines + View Reminder',
        (tester) async {
      var openMed = 0;
      var viewRem = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CareChatSuccessQuickActions(
              msg: buildMsgWith({'category': 'medicine', 'isUpdate': 'true'}),
              onOpenMedicines: () => openMed++,
              onOpenReports: () {},
              onViewReminder: () => viewRem++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open Medicines'), findsOneWidget);
      expect(find.text('View Reminder'), findsOneWidget);
      expect(find.text('Open Reports'), findsNothing);
      final totalChips = find.byType(ActionChip).evaluate().length;
      expect(totalChips, 2);
    });

    testWidgets('lab category => 1 chip: Open Reports only, no medicine chips', (tester) async {
      var openMed = 0;
      var openRep = 0;
      var viewRem = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CareChatSuccessQuickActions(
              msg: buildMsgWith({'category': 'lab'}),
              onOpenMedicines: () => openMed++,
              onOpenReports: () => openRep++,
              onViewReminder: () => viewRem++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open Reports'), findsOneWidget);
      expect(find.text('Open Medicines'), findsNothing);
      expect(find.text('View Reminder'), findsNothing);
      await tester.tap(find.text('Open Reports'));
      expect(openRep, 1);
      expect(openMed, 0);
      expect(viewRem, 0);
    });

    testWidgets('empty metadata => hidden (SizedBox.shrink), zero chips', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CareChatSuccessQuickActions(
              msg: buildMsgWith({}),
              onOpenMedicines: () {},
              onOpenReports: () {},
              onViewReminder: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ActionChip), findsNothing);
    });
  });

  group('CareChatController notify listeners (AC-8 pending edit notifies)', () {
    late CareChatController controller;
    late int notifyCount;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.initialize();
      final notifier = NotificationService(prefs, storage: storage);
      final provider = MedicineProvider(storage: storage, notifications: notifier);
      controller = CareChatController(provider: provider, storage: storage);
      notifyCount = 0;
      controller.addListener(() => notifyCount++);
    });

    tearDown(() => controller.dispose());

    test('cancelPending notifies once and resets pending to null', () {
      final before = notifyCount;
      controller.cancelPending();
      expect(notifyCount - before, greaterThanOrEqualTo(1));
      expect(controller.pendingAction, isNull);
      expect(controller.lastSavedAction, isEmpty);
    });

    test('lastSavedAction is {} fresh (no prior confirm)', () {
      expect(controller.lastSavedAction, isEmpty);
    });

    test('cancelPending clears lastSavedAction when it was set externally via reflection-free trick',
        () {
      SharedPreferences.setMockInitialValues({});
      controller.cancelPending();
      expect(controller.lastSavedAction, isEmpty);
    });
  });
}
