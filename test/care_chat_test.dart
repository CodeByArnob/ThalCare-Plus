import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_attachment_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_engine.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_history_store.dart';
import 'package:thalcare_flutter/core/services/storage_service.dart';
import 'package:thalcare_flutter/core/services/notification_service.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_gateway.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_lab_text_parser.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_models.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_parser.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_text_utils.dart';
import 'package:thalcare_flutter/features/care_chat/care_chat_controller.dart';
import 'package:thalcare_flutter/core/providers/medicine_provider.dart';
import 'package:thalcare_flutter/shared/models/app_models.dart';

void main() {
  StorageService.useInMemoryKeyForTesting();

  group('CareChat history persistence', () {
    test('saves and reloads encrypted chat transcript locally', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.initialize();
      final store = CareChatHistoryStore(storage);
      final msg = CareChatMessage(
        id: 'm1',
        role: CareChatMessageRole.user,
        text: 'latest hb',
        createdAt: DateTime(2026, 5, 17),
      );
      await store.save([msg]);
      final loaded = await store.load();
      expect(loaded.length, 1);
      expect(loaded.first.text, 'latest hb');
    });
  });

  group('CareChat parser', () {
    final parser = CareChatParser();

    test('detects last transfusion query in Bangla', () {
      final intent = parser.parse('আমার শেষ রক্ত কবে দেওয়া হয়েছে?');
      expect(intent.kind, CareChatIntentKind.queryLastTransfusion);
    });

    test('parses custom weekly medicine reminder command', () {
      final intent = parser.parse(
        'Thalix 50 mg saturday monday wednesday 9 pm reminder',
      );
      expect(intent.kind, CareChatIntentKind.addMedicine);
      expect(intent.medicineName, 'Thalix');
      expect(intent.frequency, 'Custom Weekly');
      expect(intent.weekdays, contains(DateTime.saturday));
      expect(intent.times, isNotEmpty);
    });

    test('asks for missing fields when medicine add is incomplete', () {
      final intent = parser.parse('medicine ta add koro');
      expect(intent.kind, CareChatIntentKind.clarify);
      expect(intent.missingFields, isNotEmpty);
    });

    test('parses lab text command', () {
      final intent = parser.parse('lab Hb 9.2 Ferritin 400 2026-09-27');
      expect(intent.kind, CareChatIntentKind.addLabFromText);
      expect(intent.labDraft?.hemoglobin, 9.2);
    });
  });

  group('CareChat time and weekday utils', () {
    test('parses Bangla night time', () {
      final time = careChatParseBanglaTimePhrase('রাত ৯টায়');
      expect(time, '21:00');
    });

    test('parses Bengali numerals', () {
      expect(careChatAsciiDigits('৯'), '9');
    });
  });

  group('CareChat lab OCR/text parser', () {
    test('never saves without Hb', () {
      expect(CareChatLabTextParser.parse('Ferritin 500 only'), isNull);
    });

    test('extracts Hb and Ferritin with uncertain date', () {
      final draft = CareChatLabTextParser.parse('Hb 8.5 Ferritin 320');
      expect(draft, isNotNull);
      expect(draft!.hemoglobin, 8.5);
      expect(draft.uncertainFields, contains('Date'));
    });
  });

  group('CareChat engine confirmation gating', () {
    late _FakeGateway gateway;
    late CareChatEngine engine;

    setUp(() {
      gateway = _FakeGateway();
      engine = CareChatEngine(gateway: gateway);
    });

    test('read query does not create pending action', () {
      gateway.bloodType = 'B+';
      final result = engine.ingestUserText('blood group');
      expect(result.mode, CareChatInteractionMode.read);
      expect(result.pending, isNull);
      expect(result.assistantMessages.first.text, contains('B+'));
    });

    test('medicine add requires confirm before persist', () async {
      final turn = engine.ingestUserText('Hydrea 500 mg daily 8 pm reminder');
      expect(turn.mode, CareChatInteractionMode.actionPending);
      expect(gateway.savedMedicines, isEmpty);

      final confirmed = await engine.confirmPending();
      expect(confirmed.mode, CareChatInteractionMode.read);
      expect(gateway.savedMedicines.length, 1);
      expect(gateway.savedMedicines.first.name, 'Hydrea');
    });

    test('disable medicine uses toggle after confirmation', () async {
      gateway.medicines = [
        Medicine(
          id: 'm1',
          name: 'Thalix',
          dosage: '50 mg',
          frequency: 'Once daily',
          times: const ['21:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      ];
      final turn = engine.ingestUserText('Thalix disable');
      expect(turn.pending, isNotNull);
      await engine.confirmPending();
      expect(gateway.toggleCalls, 1);
    });

    test('lab OCR preview then date correction then save', () async {
      final turn = engine.ingestLabOcrText('Hb 7.8 Ferritin 900');
      expect(turn.pending?.labDraft, isNotNull);
      engine.updatePendingLabDraft(
        turn.pending!.labDraft!.copyWith(date: DateTime(2026, 9, 27)),
      );
      await engine.confirmPending();
      expect(gateway.savedLabs.length, 1);
      expect(gateway.savedLabs.first.date.day, 27);
    });
  });

  group('computeCareChatSuccessMetadata (AC-6 controller confirmPending)', () {
    test(
      'addMedicine NEW (no existingId) -> category medicine, no isUpdate',
      () {
        final draft = CareChatMedicineDraft(
          name: 'Hydrea',
          dosage: '500 mg',
          frequency: 'Once daily',
          times: const ['20:00'],
          weeklySchedule: const [],
        );
        final action = _pendingWith(
          kind: CareChatIntentKind.addMedicine,
          medicineDraft: draft,
        );
        final info = computeCareChatSuccessMetadata(action);
        expect(info['category'], 'medicine');
        expect(info['isUpdate'], isNull);
        expect(info['existingId'], isNull);
      },
    );

    test(
      'addMedicine UPDATE (existingId) -> category medicine + isUpdate=true',
      () {
        final draft = CareChatMedicineDraft(
          name: 'Thalix',
          dosage: '50 mg',
          frequency: 'Once daily',
          times: const ['21:00'],
          weeklySchedule: const [],
          existingId: 'm-existing-1',
        );
        final action = _pendingWith(
          kind: CareChatIntentKind.addMedicine,
          medicineDraft: draft,
        );
        final info = computeCareChatSuccessMetadata(action);
        expect(info['category'], 'medicine');
        expect(info['isUpdate'], 'true');
        expect(info['existingId'], 'm-existing-1');
      },
    );

    test(
      'disableMedicine with targetMedicineId -> medicine category + isUpdate',
      () {
        final action = _pendingWith(
          kind: CareChatIntentKind.disableMedicine,
          targetMedicineId: 'm-123',
        );
        final info = computeCareChatSuccessMetadata(action);
        expect(info['category'], 'medicine');
        expect(info['isUpdate'], 'true');
        expect(info['existingId'], 'm-123');
      },
    );

    test('enableMedicine with targetMedicineId -> medicine + isUpdate', () {
      final action = _pendingWith(
        kind: CareChatIntentKind.enableMedicine,
        targetMedicineId: 'm-123',
      );
      final info = computeCareChatSuccessMetadata(action);
      expect(info['category'], 'medicine');
      expect(info['isUpdate'], 'true');
    });

    test('updateMedicineTime with targetMedicineId -> medicine + isUpdate', () {
      final action = _pendingWith(
        kind: CareChatIntentKind.updateMedicineTime,
        targetMedicineId: 'm-123',
      );
      final info = computeCareChatSuccessMetadata(action);
      expect(info['category'], 'medicine');
      expect(info['isUpdate'], 'true');
    });

    test(
      'removeMedicineWeekday with targetMedicineId -> medicine + isUpdate',
      () {
        final action = _pendingWith(
          kind: CareChatIntentKind.removeMedicineWeekday,
          targetMedicineId: 'm-123',
        );
        final info = computeCareChatSuccessMetadata(action);
        expect(info['category'], 'medicine');
        expect(info['isUpdate'], 'true');
      },
    );

    test(
      'markDoseTaken (no id field edge path) still medicine + isUpdate (not addMedicine)',
      () {
        final action = _pendingWith(kind: CareChatIntentKind.markDoseTaken);
        final info = computeCareChatSuccessMetadata(action);
        expect(info['category'], 'medicine');
        expect(info['isUpdate'], 'true');
      },
    );

    test('addLabFromText NEW -> category lab only', () {
      final action = _pendingWith(kind: CareChatIntentKind.addLabFromText);
      final info = computeCareChatSuccessMetadata(action);
      expect(info['category'], 'lab');
      expect(info['isUpdate'], isNull);
    });

    test(
      'addLabFromOcr newerVersion duplicateOfLabId present -> lab + isUpdate',
      () {
        final action = _pendingWith(
          kind: CareChatIntentKind.addLabFromOcr,
          metadata: {
            'versionMode': 'newerVersion',
            'duplicateOfLabId': 'lab-old-42',
          },
        );
        final info = computeCareChatSuccessMetadata(action);
        expect(info['category'], 'lab');
        expect(info['isUpdate'], 'true');
      },
    );

    test('null action returns empty map', () {
      final info = computeCareChatSuccessMetadata(null);
      expect(info, isEmpty);
    });

    test('unknown intent kind returns empty map', () {
      final action = _pendingWith(kind: CareChatIntentKind.unknown);
      final info = computeCareChatSuccessMetadata(action);
      expect(info, isEmpty);
    });

    test('query intent (read kind) returns empty map', () {
      final action = _pendingWith(kind: CareChatIntentKind.queryLatestHb);
      final info = computeCareChatSuccessMetadata(action);
      expect(info, isEmpty);
    });
  });

  group(
    'CareChatEngine pending edit mutations (AC-8: controller pending edits)',
    () {
      late _FakeGateway gateway;
      late CareChatEngine engine;

      setUp(() {
        gateway = _FakeGateway();
        engine = CareChatEngine(gateway: gateway);
      });

      test('updatePendingLabDraft resets Date uncertain and updates date', () {
        final draftWithUncertainDate = CareChatLabDraft(
          date: DateTime(1970),
          hemoglobin: 8.5,
          ferritin: 320,
          uncertainFields: const {'Date', 'Report Type'},
        );
        engine.pendingAction = CareChatPendingAction(
          id: 'lab-tmp',
          title: 'Add lab',
          summaryLines: const ['Hb 8.5', 'Ferritin 320'],
          intent: const CareChatParsedIntent(
            kind: CareChatIntentKind.addLabFromOcr,
          ),
          labDraft: draftWithUncertainDate,
        );
        final original = engine.pendingAction!;
        expect(original.labDraft!.uncertainFields, contains('Date'));
        final updated = engine.updatePendingLabDraft(
          original.labDraft!.copyWith(
            date: DateTime(2026, 9, 27),
            uncertainFields:
                Set<String>.from(original.labDraft!.uncertainFields)
                  ..remove('Date')
                  ..remove('date'),
          ),
        );
        expect(updated!.labDraft!.date.year, 2026);
        expect(updated.labDraft!.date.month, 9);
        expect(updated.labDraft!.date.day, 27);
        expect(updated.labDraft!.uncertainFields.contains('Date'), isFalse);
        expect(updated.labDraft!.uncertainFields.contains('date'), isFalse);
      });

      test(
        'updatePendingLabDraft updates Hb and removes Hb from uncertain',
        () {
          final turn = engine.ingestLabOcrText('Hb 8.5 Ferritin 320');
          final original = turn.pending!;
          final draft = original.labDraft!;
          final newUncertain = Set<String>.from(draft.uncertainFields)
            ..remove('Hb');
          final updated = engine.updatePendingLabDraft(
            draft.copyWith(hemoglobin: 9.5, uncertainFields: newUncertain),
          );
          expect(updated!.labDraft!.hemoglobin, 9.5);
          expect(updated.labDraft!.uncertainFields.contains('Hb'), isFalse);
        },
      );

      test('updatePendingMedicineDraft replaces Once-daily reminder times', () {
        final turn = engine.ingestUserText('Hydrea 500 mg daily 8 pm reminder');
        final original = turn.pending!;
        expect(original.medicineDraft!.times, isNotEmpty);
        final updatedDraft = CareChatMedicineDraft(
          name: original.medicineDraft!.name,
          dosage: original.medicineDraft!.dosage,
          frequency: original.medicineDraft!.frequency,
          times: const ['21:00'],
          weeklySchedule: const [],
          notes: original.medicineDraft!.notes,
          instructions: original.medicineDraft!.instructions,
          existingId: original.medicineDraft!.existingId,
          enabled: original.medicineDraft!.enabled,
        );
        final updated = engine.updatePendingMedicineDraft(updatedDraft);
        expect(updated!.medicineDraft!.times.single, '21:00');
      });

      test(
        'updatePendingMedicineDraft updates custom weekly Saturday slot',
        () {
          final turn = engine.ingestUserText(
            'Thalix 50 mg saturday monday wednesday 9 pm reminder',
          );
          final original = turn.pending!;
          expect(original.medicineDraft!.isCustomWeekly, isTrue);
          final weekly = List<WeeklyReminderSlot>.from(
            original.medicineDraft!.weeklySchedule,
          );
          final satIdx = weekly.indexWhere(
            (s) => s.weekday == DateTime.saturday,
          );
          expect(satIdx, greaterThanOrEqualTo(0));
          weekly[satIdx] = weekly[satIdx].copyWith(time: '22:30');
          final updatedDraft = CareChatMedicineDraft(
            name: original.medicineDraft!.name,
            dosage: original.medicineDraft!.dosage,
            frequency: original.medicineDraft!.frequency,
            times: const [],
            weeklySchedule: weekly,
          );
          final updated = engine.updatePendingMedicineDraft(updatedDraft);
          final updatedSaturday = updated!.medicineDraft!.weeklySchedule
              .firstWhere((s) => s.weekday == DateTime.saturday);
          expect(updatedSaturday.time, '22:30');
        },
      );

      test(
        'cancelPending on engine clears pendingAction (AC-7 engine reset base)',
        () {
          final turn = engine.ingestUserText(
            'Hydrea 500 mg daily 8 pm reminder',
          );
          expect(turn.pending, isNotNull);
          expect(engine.pendingAction, isNotNull);
          engine.cancelPending();
          expect(engine.pendingAction, isNull);
        },
      );
    },
  );

  group(
    'Controller action metadata reset (AC-7 cancel and send clear chips)',
    () {
      test(
        'cancelPending clears lastSavedAction via engine reset semantics',
        () {
          final gatewayInner = _FakeGateway();
          final engineInner = CareChatEngine(gateway: gatewayInner);
          engineInner.ingestUserText('Hydrea 500 mg daily 8 pm reminder');
          expect(engineInner.pendingAction, isNotNull);
          engineInner.cancelPending();
          expect(engineInner.pendingAction, isNull);
        },
      );

      test(
        'computeCareChatSuccessMetadata for read query returns empty -> no stale chips',
        () {
          final action = _pendingWith(
            kind: CareChatIntentKind.queryLatestFerritin,
          );
          final info = computeCareChatSuccessMetadata(action);
          expect(info, isEmpty);
        },
      );
    },
  );

  group('CareChat parser next-level intents (AC-2)', () {
    final parser = CareChatParser();
    final hydrea = Medicine(
      id: 'm-hydrea',
      name: 'Hydrea',
      dosage: '500 mg',
      frequency: 'Once daily',
      times: const ['20:00'],
      color: 0xFF059669,
      notes: '',
      enabled: true,
      createdAt: DateTime(2026, 1, 1),
    );
    final thalidomide = Medicine(
      id: 'm1',
      name: 'Thalidomide',
      dosage: '50 mg',
      frequency: 'Custom Weekly',
      times: const [],
      color: 0xFF059669,
      notes: '',
      enabled: true,
      createdAt: DateTime(2026, 1, 1),
    );

    test('skipped dose English', () {
      final intent = parser.parse('Hydrea skip today', medicines: [hydrea]);
      expect(intent.kind, CareChatIntentKind.markDoseSkipped);
      expect(intent.medicineName, 'Hydrea');
    });

    test('skipped dose Bangla', () {
      final intent = parser.parse('Hydrea বাদ দিয়েছি', medicines: [hydrea]);
      expect(intent.kind, CareChatIntentKind.markDoseSkipped);
    });

    test('skipped dose Banglish', () {
      final intent = parser.parse('Hydrea skip koro', medicines: [hydrea]);
      expect(intent.kind, CareChatIntentKind.markDoseSkipped);
    });

    test('remove medicine English', () {
      final intent = parser.parse(
        'Delete Thalidomide 50 mg',
        medicines: [thalidomide],
      );
      expect(intent.kind, CareChatIntentKind.removeMedicine);
      expect(intent.medicineId, 'm1');
    });

    test('remove medicine Bangla with single-medicine context', () {
      final intent = parser.parse('ওষুধটা মুছে দাও', medicines: [thalidomide]);
      expect(intent.kind, CareChatIntentKind.removeMedicine);
      expect(intent.medicineId, 'm1');
    });

    test('report dates last 3 Hb', () {
      final intent = parser.parse('Last 3 Hb reports when?');
      expect(intent.kind, CareChatIntentKind.queryLastReportByType);
      expect(intent.hbCount, 3);
      expect(intent.reportType, 'hb');
    });

    test('report dates Bangla last 3', () {
      final intent = parser.parse('সর্বশেষ ৩টা রিপোর্টের তারিখ');
      expect(intent.kind, CareChatIntentKind.queryReportDates);
      expect(intent.hbCount, 3);
    });

    test('Bangla custom weekly three days and 9pm', () {
      final intent = parser.parse(
        'Thalidomide 50 mg শনিবার, সোমবার ও বুধবার রাত ৯টায়',
      );
      expect(intent.kind, CareChatIntentKind.addMedicine);
      expect(intent.frequency, 'Custom Weekly');
      expect(
        intent.weekdays,
        containsAll([DateTime.saturday, DateTime.monday, DateTime.wednesday]),
      );
      expect(intent.times, contains('21:00'));
    });

    test('Bangla twice daily morning and night', () {
      final intent = parser.parse(
        'Hydrea 500 mg প্রতিদিন সকাল ৮টা ও রাত ৮টায়',
      );
      expect(intent.kind, CareChatIntentKind.addMedicine);
      expect(intent.frequency, 'Twice daily');
      expect(intent.times, containsAll(['08:00', '20:00']));
    });

    test('ambiguous folic acid clarify', () {
      final meds = [
        Medicine(
          id: 'm3',
          name: 'Folic Acid',
          dosage: '5 mg',
          frequency: 'Once daily',
          times: const ['08:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026, 1, 1),
        ),
        Medicine(
          id: 'm4',
          name: 'Folic Acid',
          dosage: '10 mg',
          frequency: 'Once daily',
          times: const ['08:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      ];
      final intent = parser.parse('Folic acid add', medicines: meds);
      expect(intent.kind, CareChatIntentKind.clarify);
      expect(intent.missingFields.join(' '), contains('Folic Acid'));
    });

    test('high-risk medical advice Bangla', () {
      final intent = parser.parse('কি ঔষধ খাবো?');
      expect(intent.kind, CareChatIntentKind.outOfScopeMedicalAdvice);
    });

    test('high-risk dose change Bangla', () {
      final intent = parser.parse('মেডিসিনের ডোজ বাড়াও');
      expect(intent.kind, CareChatIntentKind.outOfScopeMedicalAdvice);
    });

    test('today medicines Bangla phrase', () {
      final intent = parser.parse('আজকের ওষুধগুলো দেখাও');
      expect(intent.kind, CareChatIntentKind.queryTodayMedicines);
    });
  });

  group('CareChat engine write gating and persistence (AC-2/3/5)', () {
    late _FakeGateway gateway;
    late CareChatEngine engine;

    setUp(() {
      gateway = _FakeGateway();
      engine = CareChatEngine(gateway: gateway);
    });

    Medicine testMedicine() => Medicine(
      id: 'm-hydrea',
      name: 'Hydrea',
      dosage: '500 mg',
      frequency: 'Once daily',
      times: const ['20:00'],
      color: 0xFF059669,
      notes: '',
      enabled: true,
      createdAt: DateTime(2026, 1, 1),
    );

    test('duplicate medicine command updates existingId', () {
      gateway.medicines = [
        Medicine(
          id: 'm2',
          name: 'Desferal',
          dosage: '500 mg',
          frequency: 'Once daily',
          times: const ['20:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      ];
      final turn = engine.ingestUserText('Desferal 500 mg রাত ৯টায়');
      expect(turn.mode, CareChatInteractionMode.actionPending);
      expect(turn.pending?.medicineDraft?.existingId, 'm2');
      expect(turn.pending?.title.toLowerCase(), contains('update existing'));
    });

    test('markDoseSkipped confirm calls gateway', () async {
      gateway.medicines = [testMedicine()];
      final turn = engine.ingestUserText('Hydrea skip today');
      expect(turn.pending, isNotNull);
      await engine.confirmPending();
      expect(gateway.skippedDoses.single, 'm-hydrea|20:00');
    });

    test('removeMedicine confirm deletes once', () async {
      gateway.medicines = [testMedicine()];
      final turn = engine.ingestUserText('Delete Hydrea 500 mg');
      expect(turn.pending?.intent.kind, CareChatIntentKind.removeMedicine);
      await engine.confirmPending();
      expect(gateway.deletedIds, ['m-hydrea']);
    });

    test('queryReportDates lists seeded lab dates', () {
      gateway.labs = [
        LabReport(
          id: 'L1',
          date: DateTime(2026, 9, 1),
          hemoglobin: 9.2,
          notes: '',
          createdAt: DateTime(2026, 9, 1),
        ),
        LabReport(
          id: 'L2',
          date: DateTime(2026, 8, 20),
          hemoglobin: 8.8,
          notes: '',
          createdAt: DateTime(2026, 8, 20),
        ),
        LabReport(
          id: 'L3',
          date: DateTime(2026, 7, 10),
          hemoglobin: 8.1,
          notes: '',
          createdAt: DateTime(2026, 7, 10),
        ),
      ];
      final turn = engine.ingestUserText('report dates');
      expect(turn.mode, CareChatInteractionMode.read);
      expect(turn.assistantMessages.first.text, contains('9.2'));
      expect(turn.assistantMessages.first.text, contains('2026'));
    });

    test('latest Hb answer includes date', () {
      gateway.labs = [
        LabReport(
          id: 'L1',
          date: DateTime(2026, 9, 1),
          hemoglobin: 9.2,
          notes: '',
          createdAt: DateTime(2026, 9, 1),
        ),
      ];
      final turn = engine.ingestUserText('Latest Hb');
      expect(turn.assistantMessages.first.text, contains('9.2'));
      expect(turn.assistantMessages.first.sourceDate, isNotNull);
    });

    test(
      'duplicate lab flag then confirm adds new without overwrite',
      () async {
        gateway.labs = [
          LabReport(
            id: 'L1',
            date: DateTime(2026, 9, 1),
            hemoglobin: 9.2,
            ferritin: 520,
            notes: '',
            createdAt: DateTime(2026, 9, 1),
          ),
        ];
        final turn = engine.ingestLabOcrText(
          'Report Date: 01/09/2026 Hb 9.2 Ferritin 520',
        );
        expect(turn.pending?.metadata['duplicateOfLabId'], 'L1');
        await engine.confirmPending();
        expect(gateway.labs.length, 2);
        expect(gateway.labs.any((l) => l.id == 'L1'), isTrue);
      },
    );

    test('write-family intents stay pending until confirm', () {
      gateway.medicines = [testMedicine()];
      final phrases = [
        'Hydrea 500 mg daily 8 pm reminder',
        'Hydrea skip today',
        'Hydrea disable',
        'Delete Hydrea 500 mg',
        'lab Hb 9.1 2026-09-01',
      ];
      for (final phrase in phrases) {
        engine.cancelPending();
        final turn = engine.ingestUserText(phrase);
        expect(
          turn.mode,
          CareChatInteractionMode.actionPending,
          reason: phrase,
        );
        expect(turn.pending, isNotNull, reason: phrase);
        expect(gateway.savedMedicines, isEmpty, reason: phrase);
      }
    });

    test('snooze confirm uses existing provider pathway', () async {
      gateway.medicines = [testMedicine()];
      final turn = engine.ingestUserText('Hydrea snooze 10 min');
      expect(turn.pending?.intent.kind, CareChatIntentKind.snoozeDose);
      await engine.confirmPending();
      expect(gateway.snoozedDoses.single, contains('m-hydrea'));
    });

    test('missing records message is explicit', () {
      final turn = engine.ingestUserText('Latest Ferritin');
      expect(
        turn.assistantMessages.first.text,
        contains('রেকর্ড পাওয়া যায়নি'),
      );
    });

    test('out of scope includes doctor disclaimer', () {
      final turn = engine.ingestUserText('কি ঔষধ খাবো?');
      expect(
        turn.assistantMessages.first.text.toLowerCase(),
        contains('doctor'),
      );
    });
  });

  group('CareChat lab date uncertainty (AC-3)', () {
    test('no date flags Date uncertain and defaults to today', () {
      final now = DateTime(2026, 10, 10);
      final draft = CareChatLabTextParser.parse(
        'Hb 9.1 Ferritin 520',
        defaultDate: now,
      );
      expect(draft, isNotNull);
      expect(draft!.uncertainFields, contains('Date'));
      expect(draft.date.year, 2026);
      expect(draft.date.month, 10);
      expect(draft.date.day, 10);
    });

    test('multiple candidate dates stay uncertain', () {
      final draft = CareChatLabTextParser.parse(
        'Report Date: 01/09/2026 Collection Date: 28 Aug 2026 Print Date: 05/09/2026 Hb 8.7',
      );
      expect(draft, isNotNull);
      expect(draft!.uncertainFields, contains('Date'));
      expect(draft.candidateDates.length, greaterThanOrEqualTo(2));
    });

    test('ISO date parses without inventing values', () {
      final draft = CareChatLabTextParser.parse(
        'Hb 8.7 Report Date: 2026-08-25',
      );
      expect(draft!.date, DateTime(2026, 8, 25));
      expect(draft.uncertainFields.contains('Date'), isFalse);
    });

    test('slash dd/mm/yyyy', () {
      final draft = CareChatLabTextParser.parse(
        'Hb 8.7 Report Date: 25/08/2026',
      );
      expect(draft!.date, DateTime(2026, 8, 25));
    });

    test('Bangla month name date', () {
      final draft = CareChatLabTextParser.parse(
        'Hb 8.7 রিপোর্ট তারিখ: 25 আগস্ট 2026',
      );
      expect(draft!.date.year, 2026);
      expect(draft.date.month, 8);
      expect(draft.date.day, 25);
    });

    test('OCR sample with labeled date is certain', () {
      final draft = CareChatLabTextParser.parse(
        'Patient Name: X\nReport Date: 25/08/2026\nHb 8.7 g/dL\nFerritin 380 ng/mL',
      );
      expect(draft!.hemoglobin, 8.7);
      expect(draft.ferritin, 380);
      expect(draft.date, DateTime(2026, 8, 25));
      expect(draft.uncertainFields.contains('Date'), isFalse);
    });
  });

  group('CareChat controller attachment + metadata (AC-3/5)', () {
    test('pasted lab text yields lab draft with date', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.initialize();
      final gateway = _FakeGateway();
      final engine = CareChatEngine(gateway: gateway);
      final provider = MedicineProvider(
        storage: storage,
        notifications: NotificationService(prefs, storage: storage),
      );
      final controller = CareChatController(
        provider: provider,
        storage: storage,
        engine: engine,
      );
      await controller.submitOcrOrPastedLabText(
        'Patient Name: X\nReport Date: 25/08/2026\nHb 8.7 g/dL\nFerritin 380 ng/mL',
      );
      expect(controller.pendingAction?.labDraft?.hemoglobin, 8.7);
      expect(controller.pendingAction?.labDraft?.ferritin, 380);
      expect(controller.pendingAction?.labDraft?.date, DateTime(2026, 8, 25));
      controller.dispose();
    });

    test('empty PDF extraction does not save a lab', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.initialize();
      final gateway = _FakeGateway();
      final engine = CareChatEngine(gateway: gateway);
      final handler = CareChatAttachmentHandler(extractPdf: (_) async => null);
      final provider = MedicineProvider(
        storage: storage,
        notifications: NotificationService(prefs, storage: storage),
      );
      final controller = CareChatController(
        provider: provider,
        storage: storage,
        engine: engine,
        attachments: handler,
      );
      await controller.importPdfAttachment([1, 2, 3]);
      expect(controller.pendingAction, isNull);
      expect(gateway.savedLabs, isEmpty);
      expect(controller.messages.last.text, contains('scanned'));
      controller.dispose();
    });

    test('computeCareChatSuccessMetadata skip/snooze/remove are medicine', () {
      expect(
        computeCareChatSuccessMetadata(
          _pendingWith(
            kind: CareChatIntentKind.markDoseSkipped,
            targetMedicineId: 'm1',
          ),
        )['category'],
        'medicine',
      );
      expect(
        computeCareChatSuccessMetadata(
          _pendingWith(
            kind: CareChatIntentKind.snoozeDose,
            targetMedicineId: 'm1',
          ),
        )['category'],
        'medicine',
      );
      expect(
        computeCareChatSuccessMetadata(
          _pendingWith(
            kind: CareChatIntentKind.removeMedicine,
            targetMedicineId: 'm1',
          ),
        )['category'],
        'medicine',
      );
    });

    test('cancelPending resets pending and lastSavedAction', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.initialize();
      final engine = CareChatEngine(gateway: _FakeGateway());
      final provider = MedicineProvider(
        storage: storage,
        notifications: NotificationService(prefs, storage: storage),
      );
      final controller = CareChatController(
        provider: provider,
        storage: storage,
        engine: engine,
      );
      engine.ingestUserText('Hydrea 500 mg daily 8 pm reminder');
      controller.pendingAction = engine.pendingAction;
      controller.lastSavedAction = const {'category': 'medicine'};
      controller.cancelPending();
      expect(controller.pendingAction, isNull);
      expect(controller.lastSavedAction, isEmpty);
      controller.dispose();
    });
  });

  group("CareChat Tomorrow's Medicines quick action", () {
    final monday = DateTime(2026, 1, 5, 23, 55);

    CareChatTurnResult tomorrowTurn(_FakeGateway gateway, {DateTime? now}) =>
        CareChatEngine(
          gateway: gateway,
        ).ingestUserText('tomorrow medicines', now: now ?? monday);

    test('shows enabled daily medicine with stored dosage, time and type', () {
      final gateway = _FakeGateway()
        ..medicines = [
          Medicine(
            id: 'daily-1',
            name: 'Hydrea',
            dosage: '500 mg',
            frequency: 'Once daily',
            times: const ['08:30'],
            color: 0xFF059669,
            notes: '',
            enabled: true,
            createdAt: monday,
          ),
        ];

      final result = tomorrowTurn(gateway);

      expect(result.mode, CareChatInteractionMode.read);
      expect(result.pending, isNull);
      expect(result.assistantMessages.single.text, contains('Hydrea (500 mg)'));
      expect(result.assistantMessages.single.text, contains('8:30 AM'));
      expect(
        result.assistantMessages.single.text,
        contains('Daily (Once daily)'),
      );
      expect(gateway.savedMedicines, isEmpty);
      expect(gateway.toggleCalls, 0);
    });

    test('includes only Custom Weekly slots matching tomorrow weekday', () {
      final gateway = _FakeGateway()
        ..medicines = [
          Medicine(
            id: 'weekly-1',
            name: 'Thalix',
            dosage: '50 mg',
            frequency: 'Custom Weekly',
            times: const [],
            weeklySchedule: const [
              WeeklyReminderSlot(weekday: DateTime.tuesday, time: '21:00'),
              WeeklyReminderSlot(weekday: DateTime.wednesday, time: '09:00'),
            ],
            color: 0xFF059669,
            notes: '',
            enabled: true,
            createdAt: monday,
          ),
        ];

      final text = tomorrowTurn(gateway).assistantMessages.single.text;

      expect(text, contains('Thalix (50 mg)'));
      expect(text, contains('9:00 PM'));
      expect(text, contains('Custom Weekly'));
      expect(text, isNot(contains('9:00 AM')));
    });

    test(
      'returns the friendly empty message when tomorrow has no active slots',
      () {
        final gateway = _FakeGateway()
          ..medicines = [
            Medicine(
              id: 'disabled-daily',
              name: 'Disabled medicine',
              dosage: '5 mg',
              frequency: 'Once daily',
              times: const ['08:00'],
              color: 0xFF059669,
              notes: '',
              enabled: false,
              createdAt: monday,
            ),
            Medicine(
              id: 'weekly-other-day',
              name: 'Wednesday only',
              dosage: '10 mg',
              frequency: 'Custom Weekly',
              times: const [],
              weeklySchedule: const [
                WeeklyReminderSlot(weekday: DateTime.wednesday, time: '09:00'),
              ],
              color: 0xFF059669,
              notes: '',
              enabled: true,
              createdAt: monday,
            ),
          ];

        final text = tomorrowTurn(gateway).assistantMessages.single.text;

        expect(text, contains('আগামীকালের জন্য কোনো ওষুধ নির্ধারিত নেই।'));
        expect(text, contains('No medicines are scheduled for tomorrow.'));
      },
    );

    test('uses the next local calendar date across a year boundary', () {
      final boundary = DateTime(2026, 12, 31, 23, 59);
      final nextDay = DateTime(2027, 1, 1);
      final gateway = _FakeGateway()
        ..medicines = [
          Medicine(
            id: 'boundary-weekly',
            name: 'Folic Acid',
            dosage: '5 mg',
            frequency: 'Custom Weekly',
            times: const [],
            weeklySchedule: [
              WeeklyReminderSlot(weekday: nextDay.weekday, time: '07:15'),
            ],
            color: 0xFF059669,
            notes: '',
            enabled: true,
            createdAt: boundary,
          ),
        ];

      final result = tomorrowTurn(gateway, now: boundary);

      expect(
        result.assistantMessages.single.text,
        contains('Folic Acid (5 mg)'),
      );
      expect(result.assistantMessages.single.text, contains('7:15 AM'));
      expect(result.assistantMessages.single.sourceDate, contains('2027'));
    });
  });

  group('PDF local extractor', () {
    test('empty bytes are unreadable', () {
      expect(extractPdfTextFromBytes(Uint8List(0)), isEmpty);
    });

    test('uncompressed PDF literal is extracted', () {
      final raw =
          '%PDF-1.1\n'
          '1 0 obj\n<< /Length 40 >>\nstream\n'
          'BT (Hb 8.7 g/dL) Tj ET\n'
          'endstream\nendobj\n';
      final text = extractPdfTextFromBytes(Uint8List.fromList(raw.codeUnits));
      expect(text, contains('Hb 8.7'));
    });
  });
}

CareChatPendingAction _pendingWith({
  required CareChatIntentKind kind,
  CareChatMedicineDraft? medicineDraft,
  CareChatLabDraft? labDraft,
  String? targetMedicineId,
  Map<String, String> metadata = const {},
}) {
  return CareChatPendingAction(
    id: 'pa-1',
    title: 'Preview',
    summaryLines: const ['Preview line 1'],
    intent: CareChatParsedIntent(kind: kind),
    medicineDraft: medicineDraft,
    labDraft: labDraft,
    targetMedicineId: targetMedicineId,
    metadata: metadata,
  );
}

class _FakeGateway implements CareChatGateway {
  List<Medicine> medicines = [];
  List<LabReport> labs = [];
  List<Transfusion> transfusions = [];
  String bloodType = '';
  int toggleCalls = 0;
  final savedMedicines = <Medicine>[];
  final savedLabs = <LabReport>[];
  final skippedDoses = <String>[];
  final snoozedDoses = <String>[];
  final deletedIds = <String>[];
  bool failNextSave = false;

  @override
  CareChatDataSnapshot snapshot(DateTime now) => CareChatDataSnapshot(
    medicines: medicines,
    labs: labs,
    transfusions: transfusions,
    settings: AppSettings(bloodType: bloodType),
    doseStatus: DailyDoseStatus.emptyToday(),
    dashboard: DashboardSummary(
      totalDoses: 2,
      takenDoses: 1,
      skippedDoses: 0,
      pendingDoses: 1,
      completionPercent: 50,
      transfusionStatus: 'OK',
      activityCount7d: 0,
    ),
    now: now,
  );

  @override
  Future<bool> saveMedicine(Medicine medicine) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('Medicine validation failed');
    }
    savedMedicines.add(medicine);
    medicines = [medicine, ...medicines];
    return true;
  }

  @override
  Future<bool> toggleMedicine(String id) async {
    toggleCalls++;
    medicines = medicines
        .map((m) => m.id == id ? m.copyWith(enabled: !m.enabled) : m)
        .toList();
    return true;
  }

  @override
  Future<bool> deleteMedicine(String id) async {
    deletedIds.add(id);
    medicines = medicines.where((m) => m.id != id).toList();
    return true;
  }

  @override
  Future<void> saveLab(LabReport lab) async {
    savedLabs.add(lab);
    labs = [lab, ...labs];
  }

  @override
  Future<void> saveTransfusion(Transfusion transfusion) async {}

  @override
  Future<void> markDoseTaken(String medicineId, String time) async {}

  @override
  Future<void> markDoseSkipped(String medicineId, String time) async {
    skippedDoses.add('$medicineId|$time');
  }

  @override
  Future<void> snoozeDose(
    String medicineId,
    String time, {
    Duration duration = const Duration(minutes: 15),
  }) async {
    snoozedDoses.add('$medicineId|$time|${duration.inMinutes}');
  }

  @override
  Medicine? medicineById(String id) =>
      medicines.where((m) => m.id == id).firstOrNull;

  @override
  LabReport newLab({
    required DateTime date,
    required double hemoglobin,
    double? ferritin,
    double? wbc,
    int? platelets,
    required String notes,
  }) => LabReport(
    id: 'lab-${savedLabs.length}',
    date: date,
    hemoglobin: hemoglobin,
    ferritin: ferritin,
    wbc: wbc,
    platelets: platelets,
    notes: notes,
    createdAt: DateTime.now(),
  );
}
