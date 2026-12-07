import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:thalcare_flutter/core/providers/medicine_provider.dart';
import 'package:thalcare_flutter/core/services/care_intelligence_engine.dart';
import 'package:thalcare_flutter/core/services/adherence_analyzer.dart';
import 'package:thalcare_flutter/core/services/medical_contact_suggestion_service.dart';
import 'package:thalcare_flutter/core/services/notification_service.dart';
import 'package:thalcare_flutter/core/services/pdf_report_service.dart';
import 'package:thalcare_flutter/core/services/storage_service.dart';
import 'package:thalcare_flutter/core/theme/app_theme.dart';
import 'package:thalcare_flutter/core/utils/time_format.dart';
import 'package:thalcare_flutter/core/utils/medicine_schedule.dart';
import 'package:thalcare_flutter/core/utils/patient_id_format.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:thalcare_flutter/features/more/more_screen.dart';
import 'package:thalcare_flutter/features/baby_age/baby_age_screen.dart';
import 'package:thalcare_flutter/features/meds/meds_screen.dart';
import 'package:thalcare_flutter/features/settings/settings_screen.dart';
import 'package:thalcare_flutter/shared/models/app_models.dart';
import 'package:thalcare_flutter/shared/widgets/patient_avatar.dart';
import 'package:thalcare_flutter/shared/widgets/premium_segmented_control.dart';
import 'package:thalcare_flutter/shared/widgets/smart_medical_selector.dart';

void main() {
  StorageService.useInMemoryKeyForTesting();

  test(
    'default medicine library keeps recognizable labels and clinical presets',
    () {
      expect(defaultMedicineLibrary.map((medicine) => medicine.name), [
        'Chelova',
        'Desferal',
        'Defera',
        'Thalidomide',
        'Hydrea',
        'Folic Acid',
      ]);
      expect(defaultMedicineLibrary[0].displayName, 'Chelova 250 mg');
      expect(defaultMedicineLibrary[1].displayName, 'Desferal 500 mg');
      expect(defaultMedicineLibrary[2].displayName, 'Defera 500 mg');
      expect(defaultMedicineLibrary[3].displayName, 'Thalidomide 50 mg');
      expect(defaultMedicineLibrary[4].displayName, 'Hydrea 500 mg');
      expect(defaultMedicineLibrary[5].displayName, 'Folic Acid 5 mg');
      expect(defaultMedicineLibrary[0].secondaryLabel, 'Generic: Deferasirox');
      expect(defaultMedicineLibrary[1].secondaryLabel, 'Generic: Deferoxamine');
      expect(defaultMedicineLibrary[2].secondaryLabel, 'Generic: Deferiprone');
      expect(defaultMedicineLibrary[3].secondaryLabel, 'Generic: Thalidomide');
      expect(defaultMedicineLibrary[4].secondaryLabel, 'Generic: Hydroxyurea');
      expect(defaultMedicineLibrary[5].secondaryLabel, 'Generic: Folic Acid');
      expect(
        defaultMedicineLibrary.every((medicine) => medicine.dosage.isNotEmpty),
        isTrue,
      );
      expect(
        defaultMedicineLibrary.every((medicine) => medicine.times.isNotEmpty),
        isTrue,
      );
    },
  );

  test('patient ID display is compact without changing the stored ID', () {
    const fullId = 'TC-P-1234ABCD-5678EFGH-9ABCDEF0-12345678';
    expect(compactPatientId(fullId), 'TC-P-1234…345678');
    expect(PdfReportService.compactReportPatientId(fullId), 'TC-P-1234…345678');
    expect(PdfReportService.reportPatientId(fullId), fullId);
  });

  test('new patient IDs use the compact secure format and remain unique', () {
    final ids = List.generate(500, (_) => generatePatientId());
    expect(ids.toSet(), hasLength(ids.length));
    expect(
      ids.every(
        (id) => RegExp(r'^TC-P-[0-9A-HJKMNPQRSTVWXYZ]{10}$').hasMatch(id),
      ),
      isTrue,
    );
  });

  test(
    'legacy long patient IDs migrate deterministically to the compact format',
    () {
      const legacyId = 'TC-P-00CE98FF-0971DF1E-363245C6-21D06655';
      final migrated = migrateLegacyPatientId(legacyId);
      expect(isLegacyLongPatientId(legacyId), isTrue);
      expect(migrated, matches(RegExp(r'^TC-P-[0-9A-HJKMNPQRSTVWXYZ]{10}$')));
      expect(migrateLegacyPatientId(legacyId), migrated);
      expect(PdfReportService.compactReportPatientId(migrated), migrated);
    },
  );

  test('medicine json round trip preserves values', () {
    final med = Medicine(
      id: 'm1',
      name: 'Deferasirox',
      dosage: '500 mg',
      frequency: 'Once daily',
      times: const ['09:00', '21:00'],
      color: 0xFFF97316,
      notes: 'Take with water',
      enabled: true,
      createdAt: DateTime.utc(2026, 5, 5),
    );
    final parsed = Medicine.fromJson(med.toJson());
    expect(parsed.name, med.name);
    expect(parsed.times, med.times);
    expect(parsed.color, med.color);
  });

  test('app settings persists custom patient photo path', () {
    const settings = AppSettings(
      patientName: 'Ari',
      gender: 'Female',
      patientPhotoPath: '/local/profile/photo.png',
    );

    final parsed = AppSettings.fromJson(settings.toJson());

    expect(parsed.patientPhotoPath, '/local/profile/photo.png');
    expect(
      parsed
          .copyWith(patientPhotoPath: '/local/profile/new.png')
          .patientPhotoPath,
      '/local/profile/new.png',
    );
  });

  test('storage service saves and loads sorted medicines', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.saveMedicines([
      Medicine(
        id: 'old',
        name: 'Old',
        dosage: '',
        frequency: '',
        times: const [],
        color: 0xFF000000,
        notes: '',
        enabled: true,
        createdAt: DateTime(2020),
      ),
      Medicine(
        id: 'new',
        name: 'New',
        dosage: '',
        frequency: '',
        times: const [],
        color: 0xFF000000,
        notes: '',
        enabled: true,
        createdAt: DateTime(2026),
      ),
    ]);
    expect(storage.getMedicines().first.id, 'new');
    expect(prefs.getString('thalcare_medicines'), startsWith('tcenc:v1:'));
  });

  test(
    'legacy plaintext health data migrates to encrypted storage losslessly',
    () async {
      const legacy =
          '[{"id":"m1","name":"Deferasirox","dosage":"500 mg","frequency":"Once daily","times":["09:00"],"color":4278190080,"notes":"private","enabled":true,"createdAt":"2026-01-01T00:00:00.000"}]';
      SharedPreferences.setMockInitialValues({'thalcare_medicines': legacy});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);

      final snapshot = await storage.loadSnapshot();

      expect(snapshot.medicines.single.name, 'Deferasirox');
      expect(snapshot.medicines.single.notes, 'private');
      final encrypted = prefs.getString('thalcare_medicines');
      expect(encrypted, startsWith('tcenc:v1:'));
      expect(encrypted, isNot(contains('Deferasirox')));
      expect(encrypted, isNot(contains('private')));

      final restarted = StorageService(prefs);
      final afterRestart = await restarted.loadSnapshot();
      expect(afterRestart.medicines.single.name, 'Deferasirox');
      expect(afterRestart.medicines.single.notes, 'private');
    },
  );

  test('premium health data round trips through storage and backup', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.saveSymptoms([
      SymptomEntry(
        id: 's1',
        date: DateTime(2026, 5, 8),
        symptoms: const ['Fever', 'Fatigue'],
        severity: 2,
        notes: 'Rested',
        createdAt: DateTime(2026, 5, 8),
      ),
    ]);
    await storage.saveHospitalVisits([
      HospitalVisit(
        id: 'v1',
        date: DateTime(2026, 5, 7),
        hospital: 'City Hospital',
        doctor: 'Dr Sen',
        reason: 'Follow-up',
        notes: '',
        createdAt: DateTime(2026, 5, 7),
      ),
    ]);
    await storage.saveMedicineStocks([
      const MedicineStock(medicineId: 'm1', quantity: 4, refillThreshold: 5),
    ]);

    final backup = storage.exportBackup();

    expect(storage.getSymptoms().single.symptoms, contains('Fever'));
    expect(storage.getHospitalVisits().single.hospital, 'City Hospital');
    expect(storage.getMedicineStocks().single.isLow, true);
    expect(backup['symptoms'], isA<List>());
    expect(backup['hospitalVisits'], isA<List>());
    expect(backup['medicineStocks'], isA<List>());
    expect(backup['patientProfiles'], isA<List>());
  });

  test('days since and cycle math are stable', () {
    final days = daysSince(DateTime(2026, 5, 1), now: DateTime(2026, 5, 5));
    expect(days, 4);
    expect((days / 28 * 100).round(), 14);
  });

  test(
    'transfusion next expected defaults to threshold and supports override',
    () {
      final transfusion = Transfusion(
        id: 't1',
        date: DateTime(2026, 4, 16),
        hemoglobin: 8.6,
        bloodType: 'B+',
        volume: 10,
        hospital: '',
        notes: '',
        createdAt: DateTime(2026, 4, 16),
      );
      expect(expectedTransfusionDate(transfusion, 28), DateTime(2026, 5, 14));
      expect(daysUntil(DateTime(2026, 5, 14), now: DateTime(2026, 5, 5)), 9);
      final overridden = transfusion.copyWith(nextDate: DateTime(2026, 5, 20));
      expect(expectedTransfusionDate(overridden, 28), DateTime(2026, 5, 20));
      expect(
        Transfusion.fromJson(overridden.toJson()).nextDate,
        DateTime(2026, 5, 20),
      );
    },
  );

  test('cycle prediction learns recent transfusion interval and urgency', () {
    final engine = CareIntelligenceEngine();
    final snapshot = engine.analyze(
      patientId: 'TC+25011789',
      transfusions: [
        Transfusion(
          id: 't4',
          date: DateTime(2026, 5, 1),
          hemoglobin: 8.8,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 5, 1),
        ),
        Transfusion(
          id: 't3',
          date: DateTime(2026, 4, 11),
          hemoglobin: 8.7,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 4, 11),
        ),
        Transfusion(
          id: 't2',
          date: DateTime(2026, 3, 21),
          hemoglobin: 8.9,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 3, 21),
        ),
      ],
      labs: const [],
      symptoms: const [],
      medicines: const [],
      doseHistory: const [],
      settings: const AppSettings(transfusionThreshold: 28),
      now: DateTime(2026, 5, 18),
    );

    expect(snapshot.cyclePrediction?.learnedIntervalDays, 21);
    expect(snapshot.cyclePrediction?.expectedDate, DateTime(2026, 5, 22));
    expect(snapshot.cyclePrediction?.urgency, CareUrgency.approaching);
  });

  test('cycle prediction ignores manual per-record next date', () {
    final engine = CareIntelligenceEngine();
    final snapshot = engine.analyze(
      patientId: 'default',
      transfusions: [
        Transfusion(
          id: 't4',
          date: DateTime(2026, 5, 1),
          nextDate: DateTime(2026, 6, 2),
          hemoglobin: 8.8,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 5, 1),
        ),
        Transfusion(
          id: 't3',
          date: DateTime(2026, 4, 10),
          hemoglobin: 8.7,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 4, 10),
        ),
      ],
      labs: const [],
      symptoms: const [],
      medicines: const [],
      doseHistory: const [],
      settings: const AppSettings(transfusionThreshold: 28),
      now: DateTime(2026, 5, 18),
    );

    expect(snapshot.cyclePrediction?.learnedIntervalDays, 21);
    expect(snapshot.cyclePrediction?.expectedDate, DateTime(2026, 5, 22));
  });

  test('repeated low Hb shortens likely transfusion prediction', () {
    final engine = CareIntelligenceEngine();
    final snapshot = engine.analyze(
      patientId: 'default',
      transfusions: [
        Transfusion(
          id: 't4',
          date: DateTime(2026, 5, 1),
          hemoglobin: 7.4,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 5, 1),
        ),
        Transfusion(
          id: 't3',
          date: DateTime(2026, 4, 3),
          hemoglobin: 7.6,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 4, 3),
        ),
        Transfusion(
          id: 't2',
          date: DateTime(2026, 3, 6),
          hemoglobin: 7.5,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 3, 6),
        ),
      ],
      labs: const [],
      symptoms: const [],
      medicines: const [],
      doseHistory: const [],
      settings: const AppSettings(transfusionThreshold: 28),
      now: DateTime(2026, 5, 2),
    );

    expect(snapshot.patterns.repeatedLowHbBeforeTransfusion, true);
    expect(snapshot.cyclePrediction?.learnedIntervalDays, 26);
    expect(
      snapshot.insights,
      contains(
        'Pattern detected: low Hb before transfusion was logged repeatedly.',
      ),
    );
  });

  test('dose history persists daily adherence snapshots', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.saveDoseStatusToday(
      const DailyDoseStatus(
        date: '2026-05-17',
        takenSlots: {'m1|09:00'},
        skippedSlots: {'m1|21:00'},
      ),
    );

    final history = storage.getDoseHistory();

    expect(history.single.date, '2026-05-17');
    expect(history.single.takenSlots, contains('m1|09:00'));
    expect(history.single.skippedSlots, contains('m1|21:00'));
  });

  test(
    'provider resolves nextExpectedDate from AI prediction when no user schedule is set',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      await provider.load();
      final today = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        DateTime.now().day,
      );
      final lastTransfusion = today.subtract(const Duration(days: 14));
      final middleTransfusion = lastTransfusion.subtract(
        const Duration(days: 21),
      );
      final firstTransfusion = middleTransfusion.subtract(
        const Duration(days: 21),
      );
      for (final date in [
        firstTransfusion,
        middleTransfusion,
        lastTransfusion,
      ]) {
        await provider.saveTransfusion(
          provider.newTransfusion(
            date: date,
            hemoglobin: 8.8,
            bloodType: 'B+',
            volume: 250,
            hospital: '',
            notes: '',
          ),
        );
      }

      // Per-transfusion nextDate is historical metadata only and must not
      // be auto-injected from the AI prediction any more.
      expect(provider.transfusions.first.nextDate, isNull);

      // The standing nextExpectedDate falls back to the AI prediction when
      // the user has not configured a schedule.
      expect(
        provider.nextExpectedDate,
        lastTransfusion.add(const Duration(days: 21)),
      );
      expect(
        provider.cyclePrediction?.confidence,
        IntelligenceConfidence.medium,
      );
    },
  );

  test(
    'app settings round-trips userNextExpectedDate and userCycleIntervalDays',
    () {
      final original = const AppSettings(
        transfusionThreshold: 21,
        userNextExpectedDate: null,
        userCycleIntervalDays: null,
      );
      expect(
        AppSettings.fromJson(original.toJson()).userNextExpectedDate,
        isNull,
      );
      expect(
        AppSettings.fromJson(original.toJson()).userCycleIntervalDays,
        isNull,
      );

      final withDate = original.copyWith(
        userNextExpectedDate: DateTime(2026, 6, 15),
        userCycleIntervalDays: 32,
      );
      final restored = AppSettings.fromJson(withDate.toJson());
      expect(restored.userNextExpectedDate, DateTime(2026, 6, 15));
      expect(restored.userCycleIntervalDays, 32);

      final cleared = withDate.copyWith(
        clearUserNextExpectedDate: true,
        clearUserCycleIntervalDays: true,
      );
      expect(cleared.userNextExpectedDate, isNull);
      expect(cleared.userCycleIntervalDays, isNull);
    },
  );

  test(
    'provider nextExpectedDate returns user override when set, ignoring AI prediction',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      await provider.load();
      for (final date in [
        DateTime(2026, 3, 20),
        DateTime(2026, 4, 10),
        DateTime(2026, 5, 1),
      ]) {
        await provider.saveTransfusion(
          provider.newTransfusion(
            date: date,
            hemoglobin: 8.8,
            bloodType: 'B+',
            volume: 250,
            hospital: '',
            notes: '',
          ),
        );
      }

      // AI prediction says 2026-05-22.
      expect(provider.cyclePrediction?.expectedDate, DateTime(2026, 5, 22));

      // Setting a user override 32 days from the last transfusion must win.
      await provider.setUserNextExpectedDate(DateTime(2026, 6, 2));
      expect(provider.nextExpectedDate, DateTime(2026, 6, 2));
      expect(provider.nextExpectedSource, NextExpectedSource.userSchedule);
      expect(provider.cyclePrediction?.expectedDate, DateTime(2026, 5, 22));
      // The override is reflected in the schedule disposition.
      expect(
        provider.scheduleAfterTransfusionDisposition,
        ScheduleAfterTransfusionDisposition.prompt,
      );
    },
  );

  test(
    'provider nextExpectedDate returns AI prediction when no user schedule is set, even for one record',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      await provider.load();
      final now = DateTime.now();
      final transfusionDay = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 5));
      await provider.saveTransfusion(
        provider.newTransfusion(
          date: transfusionDay,
          hemoglobin: 8.8,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
        ),
      );
      // Even with one record, the AI engine produces a low-confidence
      // prediction. That prediction drives nextExpectedDate when no user
      // override is configured.
      expect(provider.cyclePrediction, isNotNull);
      expect(provider.nextExpectedDate, provider.cyclePrediction?.expectedDate);
    },
  );

  test(
    'provider nextExpectedPercent uses user cycle length and auto-derives from date',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      await provider.load();
      final today = DateTime.now();
      final transfusionDay = DateTime(
        today.year,
        today.month,
        today.day,
      ).subtract(const Duration(days: 5));
      await provider.saveTransfusion(
        provider.newTransfusion(
          date: transfusionDay,
          hemoglobin: 8.8,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
        ),
      );

      // Lock the user-defined next-expected date to 19 days from today so
      // that the nextExpectedDate chain is deterministic and independent of
      // the AI engine.
      final userDate = DateTime(
        today.year,
        today.month,
        today.day,
      ).add(const Duration(days: 19));
      await provider.setUserNextExpectedDate(userDate);
      expect(provider.nextExpectedDate, userDate);
      expect(provider.nextExpectedDaysLeft, 19);

      // With no explicit cycle, the interval auto-derives from the date:
      // userDate - lastTransfusion = 24 days, so percent = 5/24 * 100.
      final autoPct = (5 / 24 * 100).clamp(0, 100).toDouble();
      expect(provider.nextExpectedPercent, autoPct);

      // Setting a 32-day cycle explicitly: percent = 5/32 * 100.
      await provider.setUserCycleIntervalDays(32);
      final explicitPct = (5 / 32 * 100).clamp(0, 100).toDouble();
      expect(provider.nextExpectedPercent, explicitPct);

      // Setting a 12-day cycle: percent = 5/12 * 100.
      await provider.setUserCycleIntervalDays(12);
      final shortPct = (5 / 12 * 100).clamp(0, 100).toDouble();
      expect(provider.nextExpectedPercent, shortPct);

      // Clearing the cycle falls back to the auto-derived 24-day interval.
      await provider.setUserCycleIntervalDays(null);
      expect(provider.nextExpectedPercent, autoPct);
    },
  );

  test(
    'clearUserSchedule removes both fields and re-exposes AI prediction',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      await provider.load();
      for (final date in [
        DateTime(2026, 3, 20),
        DateTime(2026, 4, 10),
        DateTime(2026, 5, 1),
      ]) {
        await provider.saveTransfusion(
          provider.newTransfusion(
            date: date,
            hemoglobin: 8.8,
            bloodType: 'B+',
            volume: 250,
            hospital: '',
            notes: '',
          ),
        );
      }

      // Set both fields.
      await provider.setUserNextExpectedDate(DateTime(2026, 6, 2));
      await provider.setUserCycleIntervalDays(32);
      expect(provider.settings.userNextExpectedDate, DateTime(2026, 6, 2));
      expect(provider.settings.userCycleIntervalDays, 32);

      // Clearing must remove both atomically.
      await provider.clearUserSchedule();
      expect(provider.settings.userNextExpectedDate, isNull);
      expect(provider.settings.userCycleIntervalDays, isNull);
      // AI prediction is once again the source of truth.
      expect(provider.nextExpectedDate, DateTime(2026, 5, 22));
      expect(
        provider.scheduleAfterTransfusionDisposition,
        ScheduleAfterTransfusionDisposition.none,
      );
    },
  );

  test('cycle anomaly and confidence decay are deterministic', () {
    final snapshot = const CareIntelligenceEngine().analyze(
      patientId: 'default',
      transfusions: [
        Transfusion(
          id: 't5',
          date: DateTime(2026, 5, 1),
          hemoglobin: 8.4,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 5, 1),
        ),
        Transfusion(
          id: 't4',
          date: DateTime(2026, 4, 21),
          hemoglobin: 8.6,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 4, 21),
        ),
        Transfusion(
          id: 't3',
          date: DateTime(2026, 3, 24),
          hemoglobin: 8.7,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 3, 24),
        ),
        Transfusion(
          id: 't2',
          date: DateTime(2026, 2, 24),
          hemoglobin: 8.8,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 2, 24),
        ),
        Transfusion(
          id: 't1',
          date: DateTime(2026, 1, 27),
          hemoglobin: 8.9,
          bloodType: 'B+',
          volume: 250,
          hospital: '',
          notes: '',
          createdAt: DateTime(2026, 1, 27),
        ),
      ],
      labs: const [],
      symptoms: const [],
      medicines: const [],
      doseHistory: const [],
      settings: const AppSettings(transfusionThreshold: 28),
      now: DateTime(2026, 9, 1),
    );

    expect(snapshot.cyclePrediction?.anomalyDetected, true);
    expect(snapshot.cyclePrediction?.confidenceDecayed, true);
    expect(snapshot.cyclePrediction?.confidence, IntelligenceConfidence.low);
    expect(
      snapshot.insights,
      contains('Pattern detected: cycle changed significantly recently.'),
    );
  });

  test('ferritin and symptom correlation insights use fixed templates', () {
    final snapshot = const CareIntelligenceEngine().analyze(
      patientId: 'default',
      transfusions: const [],
      labs: [
        LabReport(
          id: 'l3',
          date: DateTime(2026, 5, 10),
          hemoglobin: 7.5,
          ferritin: 1300,
          notes: '',
          createdAt: DateTime(2026, 5, 10),
        ),
        LabReport(
          id: 'l2',
          date: DateTime(2026, 4, 10),
          hemoglobin: 7.8,
          ferritin: 1200,
          notes: '',
          createdAt: DateTime(2026, 4, 10),
        ),
        LabReport(
          id: 'l1',
          date: DateTime(2026, 3, 10),
          hemoglobin: 8.1,
          ferritin: 1100,
          notes: '',
          createdAt: DateTime(2026, 3, 10),
        ),
      ],
      symptoms: [
        SymptomEntry(
          id: 's1',
          date: DateTime(2026, 5, 11),
          symptoms: const ['Fatigue'],
          severity: 2,
          notes: '',
          createdAt: DateTime(2026, 5, 11),
        ),
        SymptomEntry(
          id: 's2',
          date: DateTime(2026, 4, 11),
          symptoms: const ['Weakness'],
          severity: 2,
          notes: '',
          createdAt: DateTime(2026, 4, 11),
        ),
      ],
      medicines: const [],
      doseHistory: const [],
      settings: const AppSettings(),
      now: DateTime(2026, 5, 17),
    );

    expect(snapshot.patterns.ferritinTrend, FerritinTrend.elevatedRecently);
    expect(snapshot.patterns.lowHbRisk, LowHbRiskLevel.moderate);
    expect(snapshot.patterns.symptomsCorrelatedWithLowHb, true);
    expect(
      snapshot.insights,
      contains('Ferritin trend remained elevated recently.'),
    );
  });

  test('intelligence cache is isolated by patient id', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final snapshot = const CareIntelligenceEngine().analyze(
      patientId: 'patient-a',
      transfusions: const [],
      labs: const [],
      symptoms: const [],
      medicines: const [],
      doseHistory: const [],
      settings: const AppSettings(),
      now: DateTime(2026, 5, 17),
    );

    await storage.saveIntelligenceCache('patient-a', snapshot);

    expect(storage.getIntelligenceCache('patient-a')?.patientId, 'patient-a');
    expect(storage.getIntelligenceCache('patient-b'), isNull);
  });

  test('storage can recover from per-key backup after corruption', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.saveMedicines([
      Medicine(
        id: 'old',
        name: 'Old',
        dosage: '',
        frequency: '',
        times: const ['09:00'],
        color: 0xFF000000,
        notes: '',
        enabled: true,
        createdAt: DateTime(2026, 5, 1),
      ),
    ]);
    await storage.saveMedicines([
      Medicine(
        id: 'new',
        name: 'New',
        dosage: '',
        frequency: '',
        times: const ['09:00'],
        color: 0xFF000000,
        notes: '',
        enabled: true,
        createdAt: DateTime(2026, 5, 2),
      ),
    ]);
    await prefs.setString('thalcare_medicines', '{broken');

    expect(storage.getMedicines().single.id, 'old');
  });

  test('compact recovery snapshot is created locally', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.saveLabs([
      LabReport(
        id: 'l1',
        date: DateTime(2026, 5, 1),
        hemoglobin: 8.4,
        notes: '',
        createdAt: DateTime(2026, 5, 1),
      ),
    ]);

    await storage.createRecoverySnapshot();
    final snapshot = storage.getRecoverySnapshot();

    expect(snapshot, isNotNull);
    expect(snapshot?['version'], 2);
    expect(snapshot?['labs'], isA<List>());
  });

  test('medical contact suggestions prioritize frequent local selections', () {
    final service = MedicalContactSuggestionService();
    final history = [
      MedicalContactHistory(
        type: MedicalContactType.doctor,
        value: 'Dr. Frequent',
        count: 5,
        lastSelectedAt: DateTime(2026, 5, 1),
      ),
      MedicalContactHistory(
        type: MedicalContactType.doctor,
        value: 'Dr. Recent',
        count: 1,
        lastSelectedAt: DateTime(2026, 5, 17),
      ),
    ];

    final suggestions = service.suggestions(
      type: MedicalContactType.doctor,
      history: history,
      query: '',
    );

    expect(suggestions.take(2).map((entry) => entry.name), [
      'Dr. Frequent',
      'Dr. Recent',
    ]);
    expect(
      service.recent(type: MedicalContactType.doctor, history: history).first,
      'Dr. Recent',
    );
  });

  test('medical contact history persists and exports in backup', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.recordMedicalContactSelection(
      MedicalContactType.hospital,
      'City Hospital',
    );
    await storage.recordMedicalContactSelection(
      MedicalContactType.hospital,
      'City Hospital',
    );

    final history = storage.getMedicalContactHistory();
    final backup = storage.exportBackup();

    expect(history.single.value, 'City Hospital');
    expect(history.single.count, 2);
    expect(backup['medicalContactHistory'], isA<List>());
  });

  test('premium PDF report renders from real stored data only', () async {
    final intelligence = const CareIntelligenceEngine().analyze(
      patientId: 'TC+25011789',
      transfusions: [
        Transfusion(
          id: 't1',
          date: DateTime(2026, 5, 1),
          hemoglobin: 8.6,
          bloodType: 'B+',
          volume: 250,
          hospital: 'City Hospital',
          notes: 'Patient stable',
          createdAt: DateTime(2026, 5, 1),
        ),
        Transfusion(
          id: 't0',
          date: DateTime(2026, 4, 3),
          hemoglobin: 8.4,
          bloodType: 'B+',
          volume: 250,
          hospital: 'City Hospital',
          notes: '',
          createdAt: DateTime(2026, 4, 3),
        ),
      ],
      labs: [
        LabReport(
          id: 'l1',
          date: DateTime(2026, 5, 10),
          hemoglobin: 8.8,
          ferritin: 1200,
          notes: 'Clinic lab',
          createdAt: DateTime(2026, 5, 10),
        ),
      ],
      symptoms: const [],
      medicines: [
        Medicine(
          id: 'm1',
          name: 'Folic Acid',
          dosage: '5 mg',
          frequency: 'Once daily',
          times: ['09:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026),
        ),
      ],
      doseHistory: const [],
      settings: const AppSettings(transfusionThreshold: 28),
      now: DateTime(2026, 5, 17),
    );

    final bytes = await PdfReportService.buildBytes(
      settings: const AppSettings(
        patientName: 'Ari Rahman',
        dateOfBirth: '2010-05-01',
        gender: 'Male',
        bloodType: 'B+',
        doctorName: 'Dr Sen',
        hospitalName: 'City Hospital',
        contactPhone: '01700000000',
      ),
      medicines: [
        Medicine(
          id: 'm1',
          name: 'Folic Acid',
          dosage: '5 mg',
          frequency: 'Once daily',
          times: ['09:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026),
        ),
      ],
      transfusions: [
        Transfusion(
          id: 't1',
          date: DateTime(2026, 5, 1),
          hemoglobin: 8.6,
          bloodType: 'B+',
          volume: 250,
          hospital: 'City Hospital',
          notes: 'Patient stable',
          createdAt: DateTime(2026, 5, 1),
        ),
        Transfusion(
          id: 't0',
          date: DateTime(2026, 4, 3),
          hemoglobin: 8.4,
          bloodType: 'B+',
          volume: 250,
          hospital: 'City Hospital',
          notes: '',
          createdAt: DateTime(2026, 4, 3),
        ),
      ],
      labs: [
        LabReport(
          id: 'l1',
          date: DateTime(2026, 5, 10),
          hemoglobin: 8.8,
          ferritin: 1200,
          notes: 'Clinic lab',
          createdAt: DateTime(2026, 5, 10),
        ),
      ],
      symptoms: const [],
      hospitalVisits: [
        HospitalVisit(
          id: 'v1',
          date: DateTime(2026, 5, 9),
          hospital: 'City Hospital',
          doctor: 'Dr Sen',
          reason: 'Follow-up',
          notes: 'Continue current plan',
          createdAt: DateTime(2026, 5, 9),
        ),
      ],
      stocks: const [],
      donors: const [],
      growthRecords: const [],
      intelligence: intelligence,
      patientId: 'TC+25011789',
      generatedAt: DateTime(2026, 5, 17, 21, 41),
    );

    expect(bytes.take(4), [37, 80, 68, 70]);
    expect(bytes.length, greaterThan(1000));
  });

  test('premium PDF report renders professional empty states', () async {
    final bytes = await PdfReportService.buildBytes(
      settings: const AppSettings(patientName: 'Ari'),
      medicines: const [],
      transfusions: const [],
      labs: const [],
      symptoms: const [],
      hospitalVisits: const [],
      stocks: const [],
      donors: const [],
      growthRecords: const [],
      intelligence: CareIntelligenceSnapshot.empty(),
      patientId: 'default',
      generatedAt: DateTime(2026, 5, 17, 21, 41),
    );

    expect(bytes.take(4), [37, 80, 68, 70]);
    expect(bytes.length, greaterThan(1000));
  });

  test('normal and Doctor-Share PDFs render more than ten medicines', () async {
    final medicines = List.generate(
      12,
      (index) => Medicine(
        id: 'm$index',
        name: 'Medicine $index',
        dosage: '${index + 1} mg',
        frequency: 'Once daily',
        times: const ['09:00'],
        color: 0xFF059669,
        notes: '',
        enabled: true,
        createdAt: DateTime(2026),
      ),
    );
    for (final settings in const [
      AppSettings(),
      AppSettings(doctorShareMode: true),
    ]) {
      final bytes = await PdfReportService.buildBytes(
        settings: settings,
        medicines: medicines,
        transfusions: const [],
        labs: const [],
        symptoms: const [],
        hospitalVisits: const [],
        stocks: const [],
        donors: const [],
        growthRecords: const [],
        intelligence: CareIntelligenceSnapshot.empty(),
        patientId: '',
        generatedAt: DateTime(2026, 5, 17),
      );
      expect(bytes.take(4), [37, 80, 68, 70]);
    }
  });

  test(
    'PDF report source re-reads persisted medicine schedules after add, edit, disable, and delete',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final provider = MedicineProvider(
        storage: storage,
        notifications: _FakeNotificationService(prefs),
      );
      addTearDown(provider.dispose);

      final added = provider.newMedicine(
        name: 'Chelator',
        dosage: '500 mg',
        frequency: 'Custom Weekly',
        times: const [],
        weeklySchedule: const [
          WeeklyReminderSlot(weekday: DateTime.saturday, time: '21:00'),
          WeeklyReminderSlot(weekday: DateTime.monday, time: '21:00'),
          WeeklyReminderSlot(weekday: DateTime.wednesday, time: '21:00'),
        ],
        color: 0xFF059669,
        notes: '',
      );
      expect(await provider.saveMedicine(added), true);

      var fresh = await provider.loadFreshReportSnapshot();
      expect(fresh.medicines, hasLength(1));
      expect(
        englishMedicineSchedule(fresh.medicines.single),
        'Mon 9:00 PM, Wed 9:00 PM, Sat 9:00 PM',
      );
      final weeklyPdf = await PdfReportService.buildBytes(
        settings: fresh.settings,
        medicines: fresh.medicines,
        transfusions: fresh.transfusions,
        labs: fresh.labs,
        symptoms: fresh.symptoms,
        hospitalVisits: fresh.hospitalVisits,
        stocks: fresh.medicineStocks,
        donors: fresh.bloodDonors,
        growthRecords: fresh.growthRecords,
        intelligence: CareIntelligenceSnapshot.empty(),
        patientId: '',
        generatedAt: DateTime(2026, 5, 17),
      );
      expect(weeklyPdf.take(4), [37, 80, 68, 70]);

      expect(
        await provider.saveMedicine(
          added.copyWith(
            dosage: '750 mg',
            frequency: 'Twice daily',
            times: const ['08:00', '20:30'],
            weeklySchedule: const [],
          ),
        ),
        true,
      );
      fresh = await provider.loadFreshReportSnapshot();
      expect(fresh.medicines.single.dosage, '750 mg');
      expect(
        englishMedicineSchedule(fresh.medicines.single),
        '8:00 AM, 8:30 PM',
      );

      await provider.toggleMedicine(added.id);
      fresh = await provider.loadFreshReportSnapshot();
      expect(fresh.medicines.single.enabled, false);

      await provider.deleteMedicine(added.id);
      fresh = await provider.loadFreshReportSnapshot();
      expect(fresh.medicines, isEmpty);
    },
  );

  test('legacy medicine data remains PDF schedule compatible', () async {
    SharedPreferences.setMockInitialValues({
      'thalcare_medicines':
          '[{"id":"legacy","name":"Folic Acid","dosage":"5 mg","frequency":"Once daily","times":["09:00"],"color":4278190080,"notes":"","enabled":true,"createdAt":"2026-01-01T00:00:00.000"}]',
    });
    final storage = StorageService(await SharedPreferences.getInstance());
    final snapshot = await storage.loadSnapshot();

    expect(snapshot.medicines.single.weeklySchedule, isEmpty);
    expect(englishMedicineSchedule(snapshot.medicines.single), '9:00 AM');
  });

  test('doctor-share mode uses a distinct clinical PDF layout', () async {
    final intelligence = const CareIntelligenceEngine().analyze(
      patientId: 'TC+25011789',
      transfusions: [
        Transfusion(
          id: 't1',
          date: DateTime(2026, 5, 1),
          hemoglobin: 7.8,
          bloodType: 'B+',
          volume: 250,
          hospital: 'City Hospital',
          notes: 'Premedication given',
          createdAt: DateTime(2026, 5, 1),
        ),
        Transfusion(
          id: 't0',
          date: DateTime(2026, 4, 3),
          hemoglobin: 8.2,
          bloodType: 'B+',
          volume: 240,
          hospital: 'City Hospital',
          notes: '',
          createdAt: DateTime(2026, 4, 3),
        ),
      ],
      labs: [
        LabReport(
          id: 'l1',
          date: DateTime(2026, 5, 10),
          hemoglobin: 7.9,
          ferritin: 1250,
          wbc: 6.1,
          platelets: 280,
          notes: 'Clinic lab',
          createdAt: DateTime(2026, 5, 10),
        ),
      ],
      symptoms: const [],
      medicines: [
        Medicine(
          id: 'm1',
          name: 'Deferasirox',
          dosage: '500 mg',
          frequency: 'Once daily',
          times: ['21:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026),
        ),
      ],
      doseHistory: const [],
      settings: const AppSettings(transfusionThreshold: 28),
      now: DateTime(2026, 5, 17),
    );
    const baseSettings = AppSettings(
      patientName: 'Ari Rahman',
      dateOfBirth: '2010-05-01',
      gender: 'Male',
      bloodType: 'B+',
      condition: 'Beta Thalassemia Major',
      doctorName: 'Dr Sen',
      hospitalName: 'City Hospital',
      contactPhone: '01700000000',
    );
    final medicines = [
      Medicine(
        id: 'm1',
        name: 'Deferasirox',
        dosage: '500 mg',
        frequency: 'Once daily',
        times: const ['21:00'],
        color: 0xFF059669,
        notes: '',
        enabled: true,
        createdAt: DateTime(2026),
      ),
    ];
    final transfusions = [
      Transfusion(
        id: 't1',
        date: DateTime(2026, 5, 1),
        hemoglobin: 7.8,
        bloodType: 'B+',
        volume: 250,
        hospital: 'City Hospital',
        notes: 'Premedication given',
        createdAt: DateTime(2026, 5, 1),
      ),
      Transfusion(
        id: 't0',
        date: DateTime(2026, 4, 3),
        hemoglobin: 8.2,
        bloodType: 'B+',
        volume: 240,
        hospital: 'City Hospital',
        notes: '',
        createdAt: DateTime(2026, 4, 3),
      ),
    ];
    final labs = [
      LabReport(
        id: 'l1',
        date: DateTime(2026, 5, 10),
        hemoglobin: 7.9,
        ferritin: 1250,
        wbc: 6.1,
        platelets: 280,
        notes: 'Clinic lab',
        createdAt: DateTime(2026, 5, 10),
      ),
    ];

    final patientPdf = await PdfReportService.buildBytes(
      settings: baseSettings,
      medicines: medicines,
      transfusions: transfusions,
      labs: labs,
      symptoms: const [],
      hospitalVisits: const [],
      stocks: const [],
      donors: const [],
      growthRecords: const [],
      intelligence: intelligence,
      patientId: 'TC+25011789',
      generatedAt: DateTime(2026, 5, 17, 21, 41),
    );
    final doctorPdf = await PdfReportService.buildBytes(
      settings: baseSettings.copyWith(doctorShareMode: true),
      medicines: medicines,
      transfusions: transfusions,
      labs: labs,
      symptoms: const [],
      hospitalVisits: const [],
      stocks: const [],
      donors: const [],
      growthRecords: const [],
      intelligence: intelligence,
      patientId: 'TC+25011789',
      generatedAt: DateTime(2026, 5, 17, 21, 41),
    );

    expect(patientPdf.take(4), [37, 80, 68, 70]);
    expect(doctorPdf.take(4), [37, 80, 68, 70]);
    expect(doctorPdf, isNot(patientPdf));
    expect(doctorPdf.length, isNot(patientPdf.length));
  });

  test('PDF avatar loader uses gender default assets', () async {
    final male = await PdfReportService.loadPatientAvatarBytes(
      const AppSettings(gender: 'Male'),
    );
    final female = await PdfReportService.loadPatientAvatarBytes(
      const AppSettings(gender: 'Female'),
    );

    expect(male, isNotNull);
    expect(female, isNotNull);
    expect(male!.length, greaterThan(1000));
    expect(female!.length, greaterThan(1000));
    expect(male, isNot(female));
  });

  test('PDF avatar loader prefers custom uploaded image path', () async {
    final female = await PdfReportService.loadPatientAvatarBytes(
      const AppSettings(gender: 'Female'),
    );
    final tempFile = File(
      '${Directory.systemTemp.path}/thalcare-avatar-${DateTime.now().microsecondsSinceEpoch}.png',
    );
    await tempFile.writeAsBytes(female!);
    addTearDown(() async {
      if (await tempFile.exists()) await tempFile.delete();
    });

    final loaded = await PdfReportService.loadPatientAvatarBytes(
      AppSettings(gender: 'Male', patientPhotoPath: tempFile.path),
    );

    expect(loaded, female);
  });

  test('PDF patient identity preserves real patient id exactly', () {
    final generatedAt = DateTime(2026, 5, 17, 21, 41);
    const patientId = 'TC+25011789';

    expect(PdfReportService.reportPatientId(patientId), patientId);
    expect(
      PdfReportService.buildReportId(patientId, generatedAt),
      'THALCARE-TC+25011789-202605172141',
    );
    expect(
      PdfReportService.buildQrPayload(patientId, generatedAt),
      contains('patientId=TC+25011789'),
    );
    expect(
      PdfReportService.buildQrPayload(patientId, generatedAt),
      contains('reportId=THALCARE-TC+25011789-202605172141'),
    );
    expect(
      PdfReportService.buildFilename(patientId, generatedAt),
      'thalcare-health-report-TC+25011789-202605172141.pdf',
    );
  });

  test('PDF patient identity treats missing/default ids as not assigned', () {
    final generatedAt = DateTime(2026, 5, 17, 21, 41);

    for (final id in ['', '   ', 'default', 'DEFAULT']) {
      expect(PdfReportService.reportPatientId(id), 'Not assigned');
      expect(PdfReportService.buildReportId(id, generatedAt), 'Not assigned');
      expect(
        PdfReportService.buildQrPayload(id, generatedAt),
        contains('patientId=Not assigned'),
      );
      expect(
        PdfReportService.buildFilename(id, generatedAt),
        'thalcare-health-report-202605172141.pdf',
      );
    }
  });

  test('provider report patient id follows active stored profile', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.savePatientProfiles([
      PatientProfile(
        id: 'TC-REAL-001',
        patientId: 'TC-P-AAAABBBB-CCCCDDDD-EEEEFFFF-11112222',
        name: 'Ari',
        createdAt: DateTime(2026, 5, 17),
      ),
      PatientProfile.defaultProfile(),
    ]);
    final provider = MedicineProvider(
      storage: storage,
      notifications: _FakeNotificationService(prefs),
    );
    await provider.load();

    expect(provider.activePatientId, 'TC-REAL-001');
    expect(
      provider.reportPatientId,
      migrateLegacyPatientId('TC-P-AAAABBBB-CCCCDDDD-EEEEFFFF-11112222'),
    );
  });

  test('legacy default profile receives a persistent patient id', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs),
    );
    await provider.load();

    expect(provider.activePatientId, 'default');
    expect(provider.reportPatientId, startsWith('TC-P-'));
    final firstId = provider.reportPatientId;
    await provider.load();
    expect(provider.reportPatientId, firstId);
  });

  test(
    'new patient IDs are unique, permanent, and do not change on edit',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      await provider.load();
      final first = provider.newPatientProfile(name: 'Ari');
      final second = provider.newPatientProfile(name: 'Rafi');
      expect(first.patientId, startsWith('TC-P-'));
      expect(first.patientId, hasLength(15));
      expect(first.patientId, isNot(second.patientId));
      await provider.savePatientProfile(first);
      await provider.savePatientProfile(first.copyWith(name: 'Ari Edited'));
      expect(
        provider.patientProfiles.firstWhere((p) => p.id == first.id).patientId,
        first.patientId,
      );
    },
  );

  test(
    'legacy backup profiles gain patient IDs that survive restore',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService(await SharedPreferences.getInstance());
      await storage.importBackup({
        'patientProfiles': [
          {
            'id': 'legacy-profile',
            'name': 'Legacy Patient',
            'createdAt': '2026-01-01T00:00:00.000',
          },
        ],
      });
      final restored = (await storage.loadSnapshot()).patientProfiles.single;
      expect(restored.patientId, startsWith('TC-P-'));
      final backedUp = storage.exportBackup();
      expect(
        (backedUp['patientProfiles'] as List).single['patientId'],
        restored.patientId,
      );
    },
  );

  test('long IDs in backup migrate once and persist across restart', () async {
    const legacyId = 'TC-P-00CE98FF-0971DF1E-363245C6-21D06655';
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.importBackup({
      'patientProfiles': [
        {
          'id': 'legacy-profile',
          'patientId': legacyId,
          'name': 'Legacy Patient',
          'createdAt': '2026-01-01T00:00:00.000',
        },
      ],
    });
    final first = (await storage.loadSnapshot()).patientProfiles.single;
    expect(first.patientId, migrateLegacyPatientId(legacyId));

    final restarted = StorageService(prefs);
    final second = (await restarted.loadSnapshot()).patientProfiles.single;
    expect(second.patientId, first.patientId);
    expect(
      (restarted.exportBackup()['patientProfiles'] as List).single['patientId'],
      first.patientId,
    );
  });

  test('age calculation rejects future date', () {
    final age = calcAge(DateTime(2026, 5, 6), now: DateTime(2026, 5, 5));
    expect(age.valid, false);
  });

  test('stable notification id is deterministic and positive', () {
    final a = stableReminderId('abc', '09:00');
    final b = stableReminderId('abc', '09:00');
    expect(a, b);
    expect(a, greaterThan(0));
  });

  test(
    'reminder times format with Bengali day periods for Bangladesh users',
    () {
      expect(formatReminderTime('09:00'), 'সকাল 9:00 AM');
      expect(formatReminderTime('14:00'), 'দুপুর 2:00 PM');
      expect(formatReminderTime('17:00'), 'বিকেল 5:00 PM');
      expect(formatReminderTime('21:00'), 'রাত 9:00 PM');
      expect(formatReminderMoment('09:00'), 'সকাল ৯টায়');
      expect(formatReminderMoment('14:30'), 'দুপুর ২:৩০টায়');
      expect(
        formatReminderSchedule(['09:00', '14:00', '21:00']),
        'সকাল 9:00 AM, দুপুর 2:00 PM, রাত 9:00 PM',
      );
    },
  );

  test('canonical time accepts AM/PM and normalizes to HH:mm', () {
    expect(canonicalTime('09:00 AM'), '09:00');
    expect(canonicalTime('02:00 PM'), '14:00');
    expect(canonicalTime('9:00 PM'), '21:00');
    expect(canonicalTime('সকাল 9:00 AM'), '09:00');
    expect(canonicalTime('দুপুর 2:00 PM'), '14:00');
    expect(canonicalTime('রাত 9:00 PM'), '21:00');
  });

  test('reminder plans keep exact daily AM/PM times unique', () {
    tzdata.initializeTimeZones();
    final medicine = Medicine(
      id: 'med1',
      name: 'Deferasirox',
      dosage: '500 mg',
      frequency: 'Daily',
      times: const ['09:00 AM', '02:00 PM', '9:00 PM', '21:00'],
      color: 0xFFF97316,
      notes: '',
      enabled: true,
      createdAt: DateTime(2026),
    );
    final plans = buildReminderPlans(
      [medicine],
      const [],
      const AppSettings(notificationsEnabled: true),
      now: tz.TZDateTime(
        tz.getLocation(NotificationService.timeZoneName),
        2026,
        5,
        5,
        8,
      ),
    );
    expect(plans.map((p) => p.scheduledDate.hour), [9, 14, 21]);
    expect(plans.map((p) => p.scheduledDate.minute), [0, 0, 0]);
    expect(plans.map((p) => p.id).toSet().length, plans.length);
    expect(plans.first.title, 'সকাল ৯টায় Deferasirox রিমাইন্ডার');
    expect(plans.first.body, 'সকাল ৯টায় Deferasirox (500 mg) খাওয়ার সময় হয়েছে');
    expect(plans.every((p) => p.title.contains('Deferasirox')), true);
  });

  test('custom weekly plans recur only on each selected weekday and time', () {
    tzdata.initializeTimeZones();
    final medicine = Medicine(
      id: 'weekly-med',
      name: 'Folic Acid',
      dosage: '5 mg',
      frequency: 'Custom Weekly',
      times: const [],
      weeklySchedule: const [
        WeeklyReminderSlot(weekday: DateTime.monday, time: '21:00'),
        WeeklyReminderSlot(weekday: DateTime.wednesday, time: '21:00'),
        WeeklyReminderSlot(weekday: DateTime.saturday, time: '21:00'),
      ],
      color: 0xFF059669,
      notes: '',
      enabled: true,
      createdAt: DateTime(2026),
    );
    // Tuesday, 2026-05-05: Monday must be next week; Wednesday and Saturday
    // must remain in the current week.
    final plans = buildReminderPlans(
      [medicine],
      const [],
      const AppSettings(notificationsEnabled: true),
      now: tz.TZDateTime(tz.local, 2026, 5, 5, 8),
    );
    expect(plans, hasLength(3));
    expect(plans.map((p) => p.scheduledDate.weekday).toSet(), {
      DateTime.monday,
      DateTime.wednesday,
      DateTime.saturday,
    });
    expect(plans.every((p) => p.scheduledDate.hour == 21), true);
    expect(
      plans.every(
        (p) => p.matchDateTimeComponents == DateTimeComponents.dayOfWeekAndTime,
      ),
      true,
    );
    expect(plans.map((p) => p.id).toSet(), hasLength(3));
    expect(plans.first.title, contains('রিমাইন্ডার'));
    expect(plans.first.title, isNot(contains('à')));
    expect(plans.first.body, contains('খাওয়ার সময় হয়েছে'));
  });

  test(
    'daily medicine notification copy retains Unicode Bangla and English',
    () {
      tzdata.initializeTimeZones();
      final plans = buildReminderPlans(
        [
          Medicine(
            id: 'thalidomide',
            name: 'Thalidomide 50',
            dosage: '50 mg',
            frequency: 'Once daily',
            times: const ['21:00'],
            color: 0xFF059669,
            notes: '',
            enabled: true,
            createdAt: DateTime(2026),
          ),
        ],
        const [],
        const AppSettings(notificationsEnabled: true),
        now: tz.TZDateTime(tz.local, 2026, 5, 5, 8),
      );
      expect(plans.single.title, 'রাত ৯টায় Thalidomide 50 রিমাইন্ডার');
      expect(
        plans.single.body,
        'রাত ৯টায় Thalidomide 50 (50 mg) খাওয়ার সময় হয়েছে',
      );
      expect(plans.single.title, isNot(contains(RegExp(r'[àÃÂ�]'))));
      expect(plans.single.body, isNot(contains(RegExp(r'[àÃÂ�]'))));
    },
  );

  test(
    'Custom Weekly times propagate to date-aware UI and adherence logic',
    () {
      final medicine = Medicine(
        id: 'weekly',
        name: 'Chelator',
        dosage: '500 mg',
        frequency: 'Custom Weekly',
        times: const [],
        weeklySchedule: const [
          WeeklyReminderSlot(weekday: DateTime.monday, time: '21:00'),
        ],
        color: 0xFF059669,
        notes: '',
        enabled: true,
        createdAt: DateTime(2026),
      );
      final monday = DateTime(2026, 5, 4);
      expect(medicineTimesForDate(medicine, monday), ['21:00']);
      expect(
        medicineTimesForDate(medicine, monday.add(const Duration(days: 1))),
        isEmpty,
      );

      final insight = const AdherenceAnalyzer().analyze(
        medicines: [medicine],
        history: [
          DoseHistoryEntry(
            date: isoDate(monday),
            takenSlots: const {'weekly|21:00'},
            skippedSlots: const {},
            updatedAt: monday.add(const Duration(hours: 21)),
          ),
        ],
        now: monday.add(const Duration(days: 1)),
      );
      expect(insight.totalDoses, 1);
      expect(insight.takenDoses, 1);
    },
  );

  test(
    'dose history persists and rollover archives the prior local day',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final provider = MedicineProvider(
        storage: storage,
        notifications: _FakeNotificationService(prefs),
      );
      addTearDown(provider.dispose);
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      provider.doseStatus = DailyDoseStatus(
        date: isoDate(yesterday),
        takenSlots: const {'old|09:00'},
        skippedSlots: const {},
      );
      await provider.markDoseTaken('new', '21:00');

      final reloaded = await storage.loadSnapshot();
      expect(
        reloaded.doseHistory.map((entry) => entry.date),
        containsAll([isoDate(yesterday), isoDate(DateTime.now())]),
      );
      expect(reloaded.doseStatus.date, isoDate(DateTime.now()));
      expect(reloaded.doseStatus.takenSlots, contains('new|21:00'));
    },
  );

  group('dose date resolution (resolveDoseDate)', () {
    test('action at/after slot resolves to today', () {
      final now = DateTime(2026, 10, 14, 8, 5);
      expect(resolveDoseDate('08:00', null, now), isoDate(now));
    });

    test(
      'action before slot resolves to yesterday (cross-midnight snooze)',
      () {
        final now = DateTime(2026, 10, 14, 0, 5);
        expect(
          resolveDoseDate('23:50', '2026-10-13', now),
          isoDate(now.subtract(const Duration(days: 1))),
        );
      },
    );

    test(
      'stale recurring payload date is ignored in favour of time heuristic',
      () {
        // A daily reminder first scheduled days ago; payload date is stale.
        final now = DateTime(2026, 10, 14, 23, 55);
        expect(resolveDoseDate('23:50', '2026-10-01', now), isoDate(now));
      },
    );

    test('unparseable time falls back to payload date or today', () {
      final now = DateTime(2026, 10, 14, 8, 0);
      expect(resolveDoseDate('bad', '2026-10-13', now), '2026-10-13');
      expect(resolveDoseDate('bad', null, now), isoDate(now));
    });

    test(
      'snooze payload date (yesterday) is preferred over heuristic when action passes next-day slot',
      () {
        // A 08:00 dose on Monday is snoozed; the snooze fires Monday 08:15 with
        // payload date = Monday. The user acts Tuesday 09:00 — after Tuesday's
        // 08:00 slot, so the naive heuristic would wrongly say "today". The
        // carried payload date (Monday) must win.
        final now = DateTime(2026, 10, 14, 9, 0); // Tuesday
        expect(
          resolveDoseDate('08:00', '2026-10-13', now), // Monday
          '2026-10-13',
        );
      },
    );

    test(
      'snooze payload date (today) is preferred even when action is before slot',
      () {
        // Snooze of a 23:50 dose fires same day at 23:55, payload date = today.
        // Action at 00:05 next day would resolve to yesterday via heuristic, but
        // payload says today — trust it (snooze did not cross midnight).
        final now = DateTime(2026, 10, 14, 23, 55);
        expect(resolveDoseDate('23:50', '2026-10-14', now), '2026-10-14');
      },
    );

    test('stale recurring payload date older than yesterday is ignored', () {
      // Daily reminder first scheduled 5 days ago; payload date is stale.
      final now = DateTime(2026, 10, 14, 23, 55);
      expect(resolveDoseDate('23:50', '2026-10-09', now), isoDate(now));
    });
  });

  group('storage dose status by date', () {
    test('getDoseStatusForDate returns live status for today', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.saveDoseStatusToday(
        DailyDoseStatus(
          date: isoDate(DateTime.now()),
          takenSlots: const {'m1|08:00'},
          skippedSlots: const {'m2|21:00'},
        ),
      );
      final status = storage.getDoseStatusForDate(isoDate(DateTime.now()));
      expect(status.takenSlots, contains('m1|08:00'));
      expect(status.skippedSlots, contains('m2|21:00'));
    });

    test('getDoseStatusForDate reconstructs past day from history', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final yesterday = isoDate(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      await storage.saveDoseHistory([
        DoseHistoryEntry(
          date: yesterday,
          takenSlots: const {'m1|23:50'},
          skippedSlots: const {},
          updatedAt: DateTime.now(),
        ),
      ]);
      final status = storage.getDoseStatusForDate(yesterday);
      expect(status.date, yesterday);
      expect(status.takenSlots, contains('m1|23:50'));
    });

    test('getDoseStatusForDate returns empty for unknown day', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final unknown = isoDate(DateTime.now().subtract(const Duration(days: 5)));
      final status = storage.getDoseStatusForDate(unknown);
      expect(status.date, unknown);
      expect(status.takenSlots, isEmpty);
    });

    test(
      'saveDoseStatusForDate for past day does not clobber today status',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = StorageService(prefs);
        final today = isoDate(DateTime.now());
        final yesterday = isoDate(
          DateTime.now().subtract(const Duration(days: 1)),
        );
        // Seed today's status with an unrelated dose.
        await storage.saveDoseStatusToday(
          DailyDoseStatus(
            date: today,
            takenSlots: const {'other|08:00'},
            skippedSlots: const {},
          ),
        );
        // Save a past-day status; today's live status must survive.
        await storage.saveDoseStatusForDate(
          DailyDoseStatus(
            date: yesterday,
            takenSlots: const {'m1|23:50'},
            skippedSlots: const {},
          ),
        );
        final todayStatus = storage.getDoseStatusToday();
        expect(todayStatus.date, today);
        expect(todayStatus.takenSlots, contains('other|08:00'));
        final yesterdayEntry = storage
            .getDoseHistory()
            .where((e) => e.date == yesterday)
            .firstOrNull;
        expect(yesterdayEntry, isNotNull);
        expect(yesterdayEntry!.takenSlots, contains('m1|23:50'));
      },
    );

    test('saveDoseStatusForDate merges into existing history entry', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final yesterday = isoDate(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      await storage.saveDoseHistory([
        DoseHistoryEntry(
          date: yesterday,
          takenSlots: const {'m1|08:00'},
          skippedSlots: const {'m2|21:00'},
          updatedAt: DateTime.now(),
        ),
      ]);
      // Re-save the same day's status with a different slot set; the history
      // entry for that day should be replaced, not duplicated.
      await storage.saveDoseStatusForDate(
        DailyDoseStatus(
          date: yesterday,
          takenSlots: const {'m1|08:00', 'm1|23:50'},
          skippedSlots: const {'m2|21:00'},
        ),
      );
      final entries = storage.getDoseHistory().where(
        (e) => e.date == yesterday,
      );
      expect(entries.length, 1);
      expect(entries.first.takenSlots, {'m1|08:00', 'm1|23:50'});
    });
  });

  group('notification action merge across midnight', () {
    Medicine enabledMedicine(String id) => Medicine(
      id: id,
      name: 'Med $id',
      dosage: '',
      frequency: 'Once daily',
      times: const ['23:50'],
      color: 0xFF059669,
      notes: '',
      enabled: true,
      createdAt: DateTime(2026),
    );

    test(
      'after-midnight Taken logs to yesterday and preserves sibling slots',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = StorageService(prefs);
        await storage.saveMedicines([enabledMedicine('m1')]);

        // Anchor to the real calendar day but control the time-of-day so the
        // test is deterministic regardless of when it runs.
        final base = DateTime.now();
        final actionTime = DateTime(base.year, base.month, base.day, 0, 5);
        final yesterday = isoDate(actionTime.subtract(const Duration(days: 1)));
        await storage.saveDoseHistory([
          DoseHistoryEntry(
            date: yesterday,
            takenSlots: const {'m1|08:00'},
            skippedSlots: const {},
            updatedAt: actionTime,
          ),
        ]);

        // Payload carries the original dose day (as a snooze notification would).
        final details = NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: notificationActionTaken,
          payload: _medicinePayloadForTest('m1', '23:50', yesterday),
        );
        final service = _FakeNotificationService(prefs);
        await NotificationService.applyNotificationAction(
          details,
          storage,
          service,
          now: actionTime,
        );

        final entry = storage
            .getDoseHistory()
            .where((e) => e.date == yesterday)
            .firstOrNull;
        expect(entry, isNotNull);
        // The 23:50 dose was added and the 08:00 sibling was preserved.
        expect(entry!.takenSlots, containsAll(['m1|23:50', 'm1|08:00']));
        // Today's live status must not have been clobbered by the past-day save.
        expect(storage.getDoseStatusToday().date, isoDate(actionTime));
        expect(storage.getDoseStatusToday().takenSlots, isEmpty);
      },
    );

    test('multiple doses on the same day are all preserved', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.saveMedicines([
        Medicine(
          id: 'm1',
          name: 'Med',
          dosage: '',
          frequency: 'Twice daily',
          times: const ['08:00', '21:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026),
        ),
      ]);

      final base = DateTime.now();
      final actionTime = DateTime(base.year, base.month, base.day, 22, 0);
      final today = isoDate(actionTime);
      // Take 08:00 first.
      await NotificationService.applyNotificationAction(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: notificationActionTaken,
          payload: _medicinePayloadForTest('m1', '08:00', today),
        ),
        storage,
        _FakeNotificationService(prefs),
        now: actionTime,
      );
      // Take 21:00 next.
      await NotificationService.applyNotificationAction(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: notificationActionTaken,
          payload: _medicinePayloadForTest('m1', '21:00', today),
        ),
        storage,
        _FakeNotificationService(prefs),
        now: actionTime,
      );

      final status = storage.getDoseStatusToday();
      expect(status.takenSlots, containsAll(['m1|08:00', 'm1|21:00']));
    });

    test(
      'existing dose-status for the dose day is preserved (no wipe)',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = StorageService(prefs);
        await storage.saveMedicines([enabledMedicine('m1')]);
        final base = DateTime.now();
        final actionTime = DateTime(base.year, base.month, base.day, 23, 55);
        final today = isoDate(actionTime);
        // Pre-existing status for today with another medicine taken.
        await storage.saveDoseStatusToday(
          DailyDoseStatus(
            date: today,
            takenSlots: const {'other|09:00'},
            skippedSlots: const {'m1|23:50'},
          ),
        );

        await NotificationService.applyNotificationAction(
          NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            actionId: notificationActionTaken,
            payload: _medicinePayloadForTest('m1', '23:50', today),
          ),
          storage,
          _FakeNotificationService(prefs),
          now: actionTime,
        );

        final status = storage.getDoseStatusToday();
        // The other medicine's Taken slot is preserved, and 23:50 moved from
        // skipped to taken.
        expect(status.takenSlots, containsAll(['other|09:00', 'm1|23:50']));
        expect(status.skippedSlots, isNot(contains('m1|23:50')));
      },
    );

    test('legacy 3-part payload (no date) still works', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.saveMedicines([
        Medicine(
          id: 'm1',
          name: 'Med',
          dosage: '',
          frequency: 'Once daily',
          times: const ['08:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026),
        ),
      ]);

      final base = DateTime.now();
      final actionTime = DateTime(base.year, base.month, base.day, 8, 5);
      await NotificationService.applyNotificationAction(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: notificationActionTaken,
          payload: 'medicine|m1|08:00',
        ),
        storage,
        _FakeNotificationService(prefs),
        now: actionTime,
      );

      expect(storage.getDoseStatusToday().takenSlots, contains('m1|08:00'));
    });

    test(
      'snooze action preserves the original dose date in the snooze payload',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = StorageService(prefs);
        await storage.saveMedicines([enabledMedicine('m1')]);
        final base = DateTime.now();
        final actionTime = DateTime(base.year, base.month, base.day, 0, 5);
        final yesterday = isoDate(actionTime.subtract(const Duration(days: 1)));
        final service = _FakeNotificationService(prefs);

        await NotificationService.applyNotificationAction(
          NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            actionId: notificationActionSnoozed,
            payload: _medicinePayloadForTest('m1', '23:50', yesterday),
          ),
          storage,
          service,
          now: actionTime,
        );

        // The snooze was asked to fire ~15 min later, but the dose date passed
        // to scheduleSnoozedMedicine must remain the original dose day.
        expect(service.lastSnoozeDoseDate, yesterday);
        expect(service.lastSnoozeTime, '23:50');
      },
    );

    test('recurring empty-date payload resolves dose day from time', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.saveMedicines([
        Medicine(
          id: 'm1',
          name: 'Med',
          dosage: '',
          frequency: 'Once daily',
          times: const ['08:00'],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime(2026),
        ),
      ]);

      final base = DateTime.now();
      final actionTime = DateTime(base.year, base.month, base.day, 8, 5);
      await NotificationService.applyNotificationAction(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: notificationActionTaken,
          payload: 'medicine|m1|08:00|',
        ),
        storage,
        _FakeNotificationService(prefs),
        now: actionTime,
      );

      expect(storage.getDoseStatusToday().takenSlots, contains('m1|08:00'));
    });
  });

  test('Custom Weekly next occurrence uses the next selected weekday', () {
    final medicine = Medicine(
      id: 'weekly-next',
      name: 'Chelator',
      dosage: '',
      frequency: 'Custom Weekly',
      times: const [],
      weeklySchedule: const [
        WeeklyReminderSlot(weekday: DateTime.monday, time: '09:00'),
        WeeklyReminderSlot(weekday: DateTime.wednesday, time: '21:00'),
      ],
      color: 0xFF059669,
      notes: '',
      enabled: true,
      createdAt: DateTime(2026),
    );
    expect(
      nextMedicineOccurrence(medicine, DateTime(2026, 5, 4, 10)),
      DateTime(2026, 5, 6, 21),
    );
  });

  test('local persistence writes a restore-conflict change marker', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.saveMedicines(const []);
    expect(
      DateTime.tryParse(
        prefs.getString(StorageService.localDataChangedAtKey) ?? '',
      ),
      isNotNull,
    );
  });

  test(
    'medicine reminder plans keep medicine names separate in notifications',
    () {
      NotificationService.initializeTimezone();
      final location = tz.getLocation(NotificationService.timeZoneName);
      final plans = buildReminderPlans(
        [
          Medicine(
            id: 'folic',
            name: 'Folic Acid',
            dosage: '5 mg',
            frequency: 'Once daily',
            times: const ['09:00', '09:00 AM'],
            color: 0xFF059669,
            notes: '',
            enabled: true,
            createdAt: DateTime(2026),
          ),
          Medicine(
            id: 'deferasirox',
            name: 'Deferasirox',
            dosage: '500 mg',
            frequency: 'Once daily',
            times: const ['21:00'],
            color: 0xFFF97316,
            notes: '',
            enabled: true,
            createdAt: DateTime(2026),
          ),
        ],
        const [],
        const AppSettings(notificationsEnabled: true),
        now: tz.TZDateTime(location, 2026, 5, 5, 8),
      );

      expect(plans.map((p) => p.id).toSet().length, 2);
      expect(plans.map((p) => p.title), [
        'সকাল ৯টায় Folic Acid রিমাইন্ডার',
        'রাত ৯টায় Deferasirox রিমাইন্ডার',
      ]);
      expect(plans.map((p) => p.body), [
        'সকাল ৯টায় Folic Acid (5 mg) খাওয়ার সময় হয়েছে',
        'রাত ৯টায় Deferasirox (500 mg) খাওয়ার সময় হয়েছে',
      ]);
    },
  );

  test(
    'medicine reminder plans only include medicines supplied by user data',
    () {
      tzdata.initializeTimeZones();
      final location = tz.getLocation(NotificationService.timeZoneName);
      final plans = buildReminderPlans(
        [
          Medicine(
            id: 'folic',
            name: 'Folic Acid',
            dosage: '5 mg',
            frequency: 'Once daily',
            times: const ['09:00', '09:00 AM'],
            color: 0xFF059669,
            notes: '',
            enabled: true,
            createdAt: DateTime(2026),
          ),
        ],
        const [],
        const AppSettings(notificationsEnabled: true),
        now: tz.TZDateTime(location, 2026, 5, 5, 8),
      );

      expect(plans, hasLength(1));
      expect(plans.single.id, stableReminderId('folic', '09:00'));
      expect(plans.single.title, contains('Folic Acid'));
      expect(plans.single.body, contains('Folic Acid'));
      expect(plans.single.body, contains('5 mg'));
      expect(plans.single.title, 'সকাল ৯টায় Folic Acid রিমাইন্ডার');
      expect(plans.single.body, 'সকাল ৯টায় Folic Acid (5 mg) খাওয়ার সময় হয়েছে');
      expect(plans.single.title, isNot(contains('Deferasirox')));
      expect(plans.single.body, isNot(contains('Deferasirox')));
      expect(plans.single.title, isNot(contains('Deferiprone')));
      expect(plans.single.body, isNot(contains('Deferiprone')));
      expect(plans.single.title, isNot(contains('Time for your medicine')));
    },
  );

  test(
    'medicine reminder at current or past slot schedules next occurrence',
    () {
      NotificationService.initializeTimezone();
      final location = tz.getLocation(NotificationService.timeZoneName);
      final medicine = Medicine(
        id: 'night-med',
        name: 'Deferasirox',
        dosage: '500 mg',
        frequency: 'Once daily',
        times: const ['21:00'],
        color: 0xFFF97316,
        notes: '',
        enabled: true,
        createdAt: DateTime(2026),
      );

      final plans = buildReminderPlans(
        [medicine],
        const [],
        const AppSettings(notificationsEnabled: true),
        now: tz.TZDateTime(location, 2026, 5, 5, 21),
      );

      expect(plans, hasLength(1));
      expect(plans.single.scheduledDate.day, 6);
      expect(plans.single.scheduledDate.hour, 21);
      expect(plans.single.scheduledDate.minute, 0);
    },
  );

  test('no medicine notifications are scheduled when no medicines exist', () {
    tzdata.initializeTimeZones();
    final location = tz.getLocation(NotificationService.timeZoneName);
    final plans = buildReminderPlans(
      const [],
      const [],
      const AppSettings(notificationsEnabled: true),
      now: tz.TZDateTime(location, 2026, 5, 5, 8),
    );

    expect(plans, isEmpty);
  });

  test(
    'dashboard summary tracks taken skipped pending and next medicine',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      await provider.load();
      final med = provider.newMedicine(
        name: 'Deferasirox',
        dosage: '500 mg',
        frequency: 'Twice daily',
        times: const ['08:00', '20:00'],
        color: 0xFF059669,
        notes: '',
      );
      await provider.saveMedicine(med);
      await provider.toggleTaken(med.id, '08:00');
      await provider.markDoseSkipped(med.id, '20:00');

      final summary = provider.dashboardSummary;

      expect(summary.totalDoses, 2);
      expect(summary.takenDoses, 1);
      expect(summary.skippedDoses, 1);
      expect(summary.pendingDoses, 0);
      expect(summary.nextMedicineName, med.name);
    },
  );

  test('medicine stock decrements when dose is marked taken', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs),
    );
    await provider.load();
    final med = provider.newMedicine(
      name: 'Folic Acid',
      dosage: '5 mg',
      frequency: 'Once daily',
      times: const ['09:00'],
      color: 0xFF059669,
      notes: '',
    );
    await provider.saveMedicine(med);
    await provider.saveMedicineStock(
      MedicineStock(medicineId: med.id, quantity: 6, refillThreshold: 5),
    );
    await provider.toggleTaken(med.id, '09:00');

    expect(provider.stockFor(med.id).quantity, 5);
    expect(provider.stockFor(med.id).isLow, true);
  });

  test('transfusion reminder plans use alert and due dates at 9 AM Dhaka', () {
    tzdata.initializeTimeZones();
    final transfusion = Transfusion(
      id: 't1',
      date: DateTime(2026, 5, 1),
      hemoglobin: 8.6,
      bloodType: 'B+',
      volume: 250,
      hospital: '',
      notes: '',
      createdAt: DateTime(2026, 5, 1),
    );
    final location = tz.getLocation(NotificationService.timeZoneName);
    final plans = buildReminderPlans(
      const [],
      [transfusion],
      const AppSettings(
        notificationsEnabled: true,
        transfusionThreshold: 28,
        alertDaysBefore: 3,
      ),
      now: tz.TZDateTime(location, 2026, 5, 2),
    );
    expect(plans.length, 2);
    expect(plans.map((p) => p.scheduledDate.day), [26, 29]);
    expect(plans.every((p) => p.scheduledDate.hour == 9), true);
    expect(plans.map((p) => p.id).toSet().length, plans.length);
    expect(plans.map((p) => p.title), [
      'রক্ত দেওয়ার সম্ভাব্য সময় এগিয়ে আসছে',
      'আজ ট্রান্সফিউশনের সম্ভাব্য দিন',
    ]);
    expect(
      plans.first.body,
      'আগামী ৩ দিনের মধ্যে ট্রান্সফিউশন প্রয়োজন হতে পারে',
    );
  });

  test(
    'transfusion reminder plans follow user-defined schedule for the latest record',
    () {
      tzdata.initializeTimeZones();
      final transfusion = Transfusion(
        id: 't1',
        date: DateTime(2026, 5, 1),
        hemoglobin: 8.6,
        bloodType: 'B+',
        volume: 250,
        hospital: '',
        notes: '',
        createdAt: DateTime(2026, 5, 1),
      );
      final location = tz.getLocation(NotificationService.timeZoneName);
      // The user has pinned the next-expected date to 2026-06-10 (40 days
      // from the last transfusion, overriding the 28-day threshold). The
      // alert must fire 3 days before (2026-06-07) and the due notification
      // on the pinned date.
      final plans = buildReminderPlans(
        const [],
        [transfusion],
        AppSettings(
          notificationsEnabled: true,
          transfusionThreshold: 28,
          alertDaysBefore: 3,
          userNextExpectedDate: DateTime(2026, 6, 10),
        ),
        now: tz.TZDateTime(location, 2026, 5, 2),
      );
      expect(plans.length, 2);
      expect(plans.map((p) => p.scheduledDate.day).toList(), [7, 10]);
      expect(plans.map((p) => p.scheduledDate.month).toList(), [6, 6]);
    },
  );

  test('transfusion save reports reminder scheduling failure', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs, permission: false),
    );
    addTearDown(provider.dispose);
    await provider.load();
    provider.settings = provider.settings.copyWith(notificationsEnabled: true);

    final scheduled = await provider.saveTransfusion(
      provider.newTransfusion(
        date: DateTime(2026, 8, 1),
        hemoglobin: 8,
        bloodType: 'B+',
        volume: 250,
        hospital: 'Test Hospital',
        notes: '',
      ),
    );

    expect(scheduled, false);
    expect(provider.transfusions, hasLength(1));
  });

  test('transfusion reminders ignore obsolete historical schedules', () {
    tzdata.initializeTimeZones();
    final location = tz.getLocation(NotificationService.timeZoneName);
    tz.setLocalLocation(location);
    final latest = Transfusion(
      id: 'latest',
      date: DateTime(2026, 3, 1),
      nextDate: DateTime(2026, 3, 29),
      hemoglobin: 8,
      bloodType: 'B+',
      volume: 250,
      hospital: '',
      notes: '',
      createdAt: DateTime(2026, 3, 1),
    );
    final historical = Transfusion(
      id: 'historical',
      date: DateTime(2026, 1, 1),
      nextDate: DateTime(2026, 4, 30),
      hemoglobin: 8,
      bloodType: 'B+',
      volume: 250,
      hospital: '',
      notes: '',
      createdAt: DateTime(2026, 1, 1),
    );

    final plans = buildReminderPlans(
      const [],
      [latest, historical],
      const AppSettings(notificationsEnabled: true),
      now: tz.TZDateTime(location, 2026, 3, 1, 8),
    );

    expect(plans, hasLength(2));
    expect(
      plans.map((plan) => plan.id),
      containsAll(<int>[
        stableReminderId('latest', 'transfusion-alert'),
        stableReminderId('latest', 'transfusion-due'),
      ]),
    );
    expect(
      plans.map((plan) => plan.id),
      isNot(contains(stableReminderId('historical', 'transfusion-due'))),
    );
  });

  test(
    'disabled medicines are excluded from notification scheduling input',
    () {
      final active = Medicine(
        id: 'active',
        name: 'Active',
        dosage: '',
        frequency: '',
        times: const ['09:00'],
        color: 0xFF000000,
        notes: '',
        enabled: true,
        createdAt: DateTime(2026),
      );
      final disabled = active.copyWith(id: 'disabled', enabled: false);
      expect(schedulableMedicines([active, disabled]).map((e) => e.id), [
        'active',
      ]);
    },
  );

  test('invalid reminder times are excluded from scheduling input', () {
    expect(validReminderTimes(['09:00', '25:00', 'bad', '14:30']), [
      '09:00',
      '14:30',
    ]);
  });

  test('corrupted SharedPreferences json falls back safely', () async {
    SharedPreferences.setMockInitialValues({
      'thalcare_medicines': '{not json',
      'thalcare_settings': '[]',
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    expect(storage.getMedicines(), isEmpty);
    expect(storage.getSettings().transfusionThreshold, 28);
  });

  test('invalid backup json is rejected without data loss', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final provider = MedicineProvider(
      storage: storage,
      notifications: _FakeNotificationService(prefs),
    );
    await provider.load();
    await provider.saveMedicine(
      provider.newMedicine(
        name: 'Deferasirox',
        dosage: '500 mg',
        frequency: 'Once daily',
        times: const ['09:00'],
        color: 0xFFF97316,
        notes: '',
      ),
    );
    final ok = await provider.importBackupString('{broken');
    expect(ok, false);
    expect(provider.medicines.single.name, 'Deferasirox');
  });

  test('malformed backup fields do not clear existing lists', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    await storage.saveMedicines([
      Medicine(
        id: 'm1',
        name: 'Existing',
        dosage: '',
        frequency: '',
        times: const ['09:00'],
        color: 0xFF000000,
        notes: '',
        enabled: true,
        createdAt: DateTime(2026),
      ),
    ]);
    await storage.importBackup({'medicines': 'not a list'});
    expect(storage.getMedicines().single.name, 'Existing');
  });

  group('transfusion and lab import validation', () {
    test(
      'required historical dates reject missing and invalid calendar dates',
      () {
        final transfusionJson = <String, dynamic>{
          'id': 'synthetic-transfusion',
          'date': '2026-02-30',
          'hemoglobin': 8.2,
          'volume': 250,
        };
        final labJson = <String, dynamic>{
          'id': 'synthetic-lab',
          'date': '2026-05-12',
          'hemoglobin': 8.2,
        };

        expect(
          () => Transfusion.fromJson(transfusionJson),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              contains('Transfusion date'),
            ),
          ),
        );
        expect(
          () => LabReport.fromJson({...labJson, 'date': null}),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              contains('Lab report date'),
            ),
          ),
        );
      },
    );

    test('optional fields and legacy missing createdAt remain compatible', () {
      final transfusion = Transfusion.fromJson({
        'id': 'synthetic-transfusion',
        'date': '2026-05-12',
        'nextDate': null,
        'hemoglobin': '8.2',
        'volume': '250',
      });
      final lab = LabReport.fromJson({
        'id': 'synthetic-lab',
        'date': '2026-05-10',
        'hemoglobin': 8.4,
        'ferritin': null,
        'wbc': null,
        'platelets': null,
      });

      expect(transfusion.nextDate, isNull);
      expect(transfusion.hemoglobin, 8.2);
      expect(transfusion.volume, 250);
      expect(lab.ferritin, isNull);
      expect(lab.wbc, isNull);
      expect(lab.platelets, isNull);
    });

    test('invalid supplied dates, IDs, and numeric values are rejected', () {
      final validTransfusion = <String, dynamic>{
        'id': 'synthetic-transfusion',
        'date': '2026-05-12',
        'hemoglobin': 8.2,
        'volume': 250,
      };
      final validLab = <String, dynamic>{
        'id': 'synthetic-lab',
        'date': '2026-05-12',
        'hemoglobin': 8.2,
      };

      expect(
        () => Transfusion.fromJson({...validTransfusion, 'nextDate': 'bad'}),
        throwsFormatException,
      );
      expect(
        () => Transfusion.fromJson({...validTransfusion, 'id': '  '}),
        throwsFormatException,
      );
      expect(
        () => Transfusion.fromJson({...validTransfusion, 'volume': -1}),
        throwsFormatException,
      );
      expect(
        () => LabReport.fromJson({...validLab, 'ferritin': double.nan}),
        throwsFormatException,
      );
    });

    test(
      'provider exposes a user-friendly medical-record validation error',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final provider = MedicineProvider(
          storage: StorageService(prefs),
          notifications: _FakeNotificationService(prefs),
        );
        await provider.load();

        final imported = await provider.importBackupString(
          '{"transfusions":[{"id":"synthetic-t1","date":"bad-date",'
          '"hemoglobin":8.0,"volume":250}]}',
        );

        expect(imported, isFalse);
        expect(provider.backupImportError, contains('Transfusion date'));
        expect(provider.isMutating, isFalse);
        expect(provider.transfusions, isEmpty);
      },
    );

    test(
      'invalid records reject the whole import before existing data changes',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = StorageService(prefs);
        await storage.saveSettings(const AppSettings(patientName: 'Existing'));
        await storage.saveTransfusions([
          Transfusion(
            id: 'existing-transfusion',
            date: DateTime(2026, 4, 1),
            hemoglobin: 8.1,
            bloodType: 'O+',
            volume: 250,
            hospital: '',
            notes: '',
            createdAt: DateTime(2026, 4, 1),
          ),
        ]);
        await storage.saveLabs([
          LabReport(
            id: 'existing-lab',
            date: DateTime(2026, 4, 2),
            hemoglobin: 8.3,
            notes: '',
            createdAt: DateTime(2026, 4, 2),
          ),
        ]);
        final beforeSettings = storage.getSettings().toJson();
        final beforeTransfusions = storage
            .getTransfusions()
            .map((record) => record.toJson())
            .toList();
        final beforeLabs = storage
            .getLabs()
            .map((record) => record.toJson())
            .toList();

        await expectLater(
          storage.importBackup({
            'settings': const AppSettings(patientName: 'Replacement').toJson(),
            'transfusions': [
              {
                'id': 'bad-transfusion',
                'date': 'not-a-date',
                'hemoglobin': 8.0,
                'volume': 250,
              },
            ],
            'labs': [
              {'id': 'new-lab', 'date': '2026-05-01', 'hemoglobin': 8.0},
            ],
          }),
          throwsFormatException,
        );

        expect(storage.getSettings().toJson(), beforeSettings);
        expect(
          storage.getTransfusions().map((record) => record.toJson()).toList(),
          beforeTransfusions,
        );
        expect(
          storage.getLabs().map((record) => record.toJson()).toList(),
          beforeLabs,
        );
      },
    );
  });

  test('notification enable returns false when permission is denied', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs, permission: false),
    );
    await provider.load();
    expect(await provider.enableNotifications(), false);
    expect(provider.settings.notificationsEnabled, false);
  });

  test('notification permission failure resets mutation state', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs, throwPermission: true),
      notificationTimeout: const Duration(milliseconds: 10),
    );
    await provider.load();
    expect(await provider.enableNotifications(), false);
    expect(provider.isMutating, false);
    expect(provider.settings.notificationsEnabled, false);
  });

  test('successful notification enable persists enabled setting', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final provider = MedicineProvider(
      storage: storage,
      notifications: _FakeNotificationService(prefs),
    );
    await provider.load();

    expect(await provider.enableNotifications(), true);
    expect(provider.settings.notificationsEnabled, true);
    expect(storage.getSettings().notificationsEnabled, true);
    expect(provider.isMutating, false);
  });

  test(
    'saving medicine refreshes and verifies schedules from persisted data',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final notifications = _FakeNotificationService(prefs);
      final provider = MedicineProvider(
        storage: storage,
        notifications: notifications,
      );
      await provider.load();
      expect(await provider.enableNotifications(), true);

      final saved = await provider.saveMedicine(
        provider.newMedicine(
          name: 'Folic Acid',
          dosage: '5 mg',
          frequency: 'Once daily',
          times: const ['21:00'],
          color: 0xFF059669,
          notes: '',
        ),
      );

      expect(saved, true);
      expect(notifications.restoreCalls, 2);
      expect(notifications.verifyCalls, 1);
      expect(notifications.lastRestoredMedicines.map((m) => m.name), [
        'Folic Acid',
      ]);
      expect(notifications.lastRestoredMedicines.single.times, ['21:00']);
      expect(storage.getMedicines().single.name, 'Folic Acid');
    },
  );

  test('test notification can send without exact alarm permission', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(
        prefs,
        permission: true,
        exactPermission: false,
      ),
    );
    await provider.load();

    final result = await provider.sendTestNotification();

    expect(result.sent, true);
    expect(result.failure, TestNotificationFailure.none);
    expect(provider.permissionStatus?.notification.isGranted, true);
    expect(provider.permissionStatus?.exactAlarm, false);
  });

  test(
    'test notification reports disabled when notifications are denied',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs, permission: false),
      );
      await provider.load();

      final result = await provider.sendTestNotification();

      expect(result.sent, false);
      expect(result.notificationsDisabled, true);
      expect(
        result.message,
        'Allow notifications for ThalCare+ in system settings',
      );
    },
  );

  test('reminder enable still requires exact alarm permission', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(
        prefs,
        permission: true,
        exactPermission: false,
      ),
    );
    await provider.load();

    expect(await provider.enableNotifications(), false);
    expect(provider.settings.notificationsEnabled, false);
    expect(
      provider.notificationDiagnostics?.bestFailureMessage,
      contains('Exact alarms'),
    );
  });

  test('repair reminder system returns precise diagnostic result', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(
        prefs,
        permission: true,
        exactPermission: false,
      ),
    );
    await provider.load();

    final result = await provider.repairReminderSystem();

    expect(result.repaired, false);
    expect(result.message, contains('Exact alarms'));
    expect(provider.isMutating, false);
  });

  test(
    'clear all resets mutation state when notification cancel fails',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs, throwCancel: true),
        notificationTimeout: const Duration(milliseconds: 10),
      );
      await provider.load();
      await provider.saveMedicine(
        provider.newMedicine(
          name: 'Deferasirox',
          dosage: '500 mg',
          frequency: 'Once daily',
          times: const ['09:00'],
          color: 0xFFF97316,
          notes: '',
        ),
      );
      await provider.clearAll();
      expect(provider.isMutating, false);
      expect(provider.isLoading, false);
      expect(provider.medicines, isEmpty);
    },
  );

  test(
    'clear all erases profiles, health records, backups, and recovery data',
    () async {
      SharedPreferences.setMockInitialValues({
        'thalcare_medicines': '[{"id":"m1"}]',
        'thalcare_medicines.bak': '[{"id":"old"}]',
        'thalcare_medicines.corrupt.1': 'sensitive',
        'thalcare_patient_profiles': '[{"id":"p1","name":"Ari"}]',
        'thalcare_recovery_snapshot': 'sensitive',
        'thalcare_cloud_backup_status': 'sensitive',
        'unrelated_plugin_key': 'keep',
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);

      await storage.clearAllData();

      expect(
        prefs.getKeys().where((key) => key.startsWith('thalcare_')),
        isEmpty,
      );
      expect(prefs.getString('unrelated_plugin_key'), 'keep');
      final reloaded = await storage.loadSnapshot();
      expect(reloaded.patientProfiles, hasLength(1));
      expect(reloaded.patientProfiles.single.isDefault, true);
      expect(reloaded.medicines, isEmpty);
    },
  );

  test('load completes when notification restore does not complete', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs, hangSchedule: true),
      notificationTimeout: const Duration(milliseconds: 10),
    );
    await provider.load();
    expect(provider.isLoading, false);
  });

  test('invalid backup import resets mutation state', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs),
    );
    await provider.load();
    expect(await provider.importBackupString('{broken'), false);
    expect(provider.isMutating, false);
    expect(provider.isLoading, false);
  });

  testWidgets('patient avatar selects gender default assets automatically', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(
          children: [
            PatientAvatar(gender: 'Male', dateOfBirth: '2020-01-01'),
            PatientAvatar(gender: 'Female', dateOfBirth: '2020-01-01'),
          ],
        ),
      ),
    );

    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    final assetNames = images
        .map((image) => (image.image as AssetImage).assetName)
        .toList();

    expect(assetNames, contains('assets/avatars/male_default_avatar.png'));
    expect(assetNames, contains('assets/avatars/female_default_avatar.png'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'settings save profile button is disabled when required fields are empty',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      addTearDown(provider.dispose);
      _primeProviderForWidgetTest(provider);
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const SettingsScreen(),
          ),
        ),
      );
      await _pumpTestUi(tester);
      final button = tester.widget<InkWell>(
        find
            .ancestor(
              of: find.text('Save Profile'),
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(button.onTap, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('settings test notification shows typed success snackbar', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs),
    );
    addTearDown(provider.dispose);
    _primeProviderForWidgetTest(provider);
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const SettingsScreen(),
        ),
      ),
    );
    await _pumpTestUi(tester);

    await tester.tap(find.text('Send Test Notification'));
    await _pumpTestUi(tester);

    expect(find.text('Test notification sent'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('smart medical selector supports custom doctor entry', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var selected = '';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SmartMedicalSelector(
            label: 'Doctor Name',
            controller: controller,
            type: MedicalContactType.doctor,
            loadSuggestions: (_, query) =>
                const ['Dr. Ahmed Rahman', 'Dr. Nusrat Jahan']
                    .where(
                      (value) =>
                          value.toLowerCase().contains(query.toLowerCase()),
                    )
                    .map(
                      (name) => MedicalContactDirectoryEntry(
                        type: MedicalContactType.doctor,
                        name: name,
                        subtitle: 'Hematology • Dhaka',
                        city: 'Dhaka',
                        keywords: const [],
                      ),
                    )
                    .toList(),
            loadRecent: (_) => const ['Dr. Recent'],
            loadFrequent: (_) => const ['Dr. Frequent'],
            onSelected: (value) => selected = value,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextField).first);
    await _pumpTestUi(tester);
    await tester.enterText(find.byType(TextField).last, 'Dr. Custom');
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.text('Use "Dr. Custom"'));
    await _pumpTestUi(tester);

    expect(controller.text, 'Dr. Custom');
    expect(selected, 'Dr. Custom');
    expect(tester.takeException(), isNull);
  });

  testWidgets('premium segmented control stays compact on small screens', (
    tester,
  ) async {
    var selected = 0;
    await tester.binding.setSurfaceSize(const Size(320, 220));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 288,
              child: StatefulBuilder(
                builder: (context, setState) => PremiumSegmentedControl(
                  items: const ['Overview', 'Hb Trend', 'Transfusions', 'Lab'],
                  selectedIndex: selected,
                  onChanged: (value) => setState(() => selected = value),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Transfusions'));
    await _pumpTestUi(tester);

    expect(selected, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('baby age metrics reflow on narrow large-text layouts', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs),
    );
    addTearDown(provider.dispose);
    _primeProviderForWidgetTest(provider);
    provider.baby = BabyAgeProfile(
      name: 'A very long baby profile name for layout coverage',
      birthDate: DateTime(2024, 1, 1),
      savedAt: DateTime(2024, 1, 1),
    );
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: const BabyAgeScreen(),
          ),
        ),
      ),
    );
    await _pumpTestUi(tester);

    expect(tester.takeException(), isNull);
  });

  testWidgets('quick add cards handle long labels at larger text scale', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs),
    );
    addTearDown(provider.dispose);
    _primeProviderForWidgetTest(provider);
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: MedsScreen(),
          ),
        ),
      ),
    );
    await _pumpTestUi(tester);

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'each Quick Add library medicine opens an editable prefilled form',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      addTearDown(provider.dispose);
      _primeProviderForWidgetTest(provider);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(theme: buildAppTheme(), home: const MedsScreen()),
        ),
      );
      await _pumpTestUi(tester);

      for (final preset in defaultMedicineLibrary) {
        final card = find.byKey(ValueKey('quick-add-${preset.name}'));
        await tester.ensureVisible(card);
        await tester.tap(card);
        await _pumpTestUi(tester);
        expect(
          tester
              .widget<TextField>(
                find.byKey(const ValueKey('medicine-name-field')),
              )
              .controller!
              .text,
          preset.name,
        );
        expect(
          tester
              .widget<TextField>(
                find.byKey(const ValueKey('medicine-dosage-field')),
              )
              .controller!
              .text,
          preset.dosage,
        );
        Navigator.of(
          tester.element(find.byKey(const ValueKey('medicine-name-field'))),
        ).pop();
        await _pumpTestUi(tester);
      }
    },
  );

  test(
    'Quick Add preset can be edited, saved, and tracked like any medicine',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = MedicineProvider(
        storage: StorageService(prefs),
        notifications: _FakeNotificationService(prefs),
      );
      addTearDown(provider.dispose);
      await provider.load();
      final preset = defaultMedicineLibrary.firstWhere(
        (medicine) => medicine.genericName == 'Deferiprone',
      );
      final selectedAndEdited = provider.newMedicine(
        name: 'Deferiprone personalised',
        dosage: '250 mg',
        frequency: preset.frequency,
        times: preset.times,
        color: preset.color,
        notes: preset.notes,
      );
      expect(await provider.saveMedicine(selectedAndEdited), isTrue);

      final saved = provider.medicines.single;
      expect(saved.name, 'Deferiprone personalised');
      expect(saved.dosage, '250 mg');
      expect(saved.frequency, 'Three times daily');
      expect(saved.times, ['09:00', '14:00', '21:00']);
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
      final plans = buildReminderPlans(
        [saved],
        const [],
        const AppSettings(notificationsEnabled: true),
      );
      expect(plans, hasLength(3));
      expect(plans.every((plan) => plan.title.contains(saved.name)), isTrue);

      await provider.markDoseTaken(saved.id, saved.times.first);
      expect(provider.doseStatus.takenSlots, contains('${saved.id}|09:00'));
    },
  );

  testWidgets('settings medical contact fields open searchable selector', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs),
    );
    addTearDown(provider.dispose);
    _primeProviderForWidgetTest(provider);
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const SettingsScreen(),
        ),
      ),
    );
    await _pumpTestUi(tester);

    final doctorField = find
        .ancestor(
          of: find.text('Doctor Name'),
          matching: find.byType(TextField),
        )
        .first;
    await tester.tap(doctorField);
    await _pumpTestUi(tester);

    expect(find.text('Search or type doctor name'), findsOneWidget);
    expect(find.text('SUGGESTED HEMATOLOGISTS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings test notification shows disabled snackbar', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs, permission: false),
    );
    addTearDown(provider.dispose);
    _primeProviderForWidgetTest(provider);
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const SettingsScreen(),
        ),
      ),
    );
    await _pumpTestUi(tester);

    await tester.tap(find.text('Send Test Notification'));
    await _pumpTestUi(tester);

    expect(
      find.text('Allow notifications for ThalCare+ in system settings'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('date of birth picker fills ISO date and saves cleanly', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs),
    );
    addTearDown(provider.dispose);
    _primeProviderForWidgetTest(provider);
    provider.settings = const AppSettings(
      patientName: 'Ari',
      bloodType: 'B+',
      condition: 'Beta Thalassemia Major',
      doctorName: 'Dr Sen',
      hospitalName: 'City Hospital',
      contactPhone: '01700000000',
    );
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const SettingsScreen(),
        ),
      ),
    );
    await _pumpTestUi(tester);

    final dateField = find
        .ancestor(
          of: find.text('Date of Birth'),
          matching: find.byType(TextField),
        )
        .first;
    await tester.tap(dateField);
    await _pumpTestUi(tester);
    await tester.tap(find.text('1').last);
    await _pumpTestUi(tester);
    await tester.tap(find.text('OK'));
    await _pumpTestUi(tester);

    expect(
      provider.settings.dateOfBirth,
      isNot(matches(RegExp(r'^\d{4}-\d{2}-\d{2}$'))),
    );
    final saveButton = find
        .ancestor(of: find.text('Save Profile'), matching: find.byType(InkWell))
        .first;
    await tester.tap(saveButton);
    await _pumpTestUi(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(provider.settings.dateOfBirth, matches(RegExp(r'^\d{4}-\d{2}-01$')));
    expect(find.text('Enter a valid date of birth'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('more settings route keeps provider access', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final provider = MedicineProvider(
      storage: StorageService(prefs),
      notifications: _FakeNotificationService(prefs),
    );
    addTearDown(provider.dispose);
    _primeProviderForWidgetTest(provider);
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<StorageService>.value(value: StorageService(prefs)),
          Provider<NotificationService>.value(
            value: _FakeNotificationService(prefs),
          ),
          ChangeNotifierProvider.value(value: provider),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const MoreScreen()),
      ),
    );
    await _pumpTestUi(tester);
    await tester.tap(find.text('Tap to set up profile'));
    await _pumpTestUi(tester);
    expect(find.text('PATIENT PROFILE'), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);
  });

  group(
    'P1-1: Doctor-Share clinical PDF includes all medicines with clear Active/Inactive status',
    () {
      test(
        'doctor-share PDF includes inactive and active medicines with distinct status',
        () async {
          final activeMed = Medicine(
            id: 'med-active',
            name: 'Deferasirox',
            dosage: '500 mg',
            frequency: 'Once daily',
            times: const ['20:00'],
            color: 0xFF059669,
            notes: 'Take after meal',
            enabled: true,
            createdAt: DateTime(2026, 1, 1),
          );
          final disabledMed = Medicine(
            id: 'med-disabled',
            name: 'Hydroxyurea',
            dosage: '1000 mg',
            frequency: 'Once daily',
            times: const ['08:00'],
            color: 0xFFDC2626,
            notes: 'Discontinued temporarily',
            enabled: false,
            createdAt: DateTime(2026, 1, 1),
          );

          final doctorPdf = await PdfReportService.buildBytes(
            settings: const AppSettings(
              doctorShareMode: true,
              patientName: 'Ari Rahman',
            ),
            medicines: [activeMed, disabledMed],
            transfusions: const [],
            labs: const [],
            symptoms: const [],
            hospitalVisits: const [],
            stocks: const [],
            donors: const [],
            growthRecords: const [],
            intelligence: CareIntelligenceSnapshot.empty(),
            patientId: 'TC-1234',
            generatedAt: DateTime(2026, 5, 17),
          );

          final normalPdf = await PdfReportService.buildBytes(
            settings: const AppSettings(
              doctorShareMode: false,
              patientName: 'Ari Rahman',
            ),
            medicines: [activeMed, disabledMed],
            transfusions: const [],
            labs: const [],
            symptoms: const [],
            hospitalVisits: const [],
            stocks: const [],
            donors: const [],
            growthRecords: const [],
            intelligence: CareIntelligenceSnapshot.empty(),
            patientId: 'TC-1234',
            generatedAt: DateTime(2026, 5, 17),
          );

          expect(doctorPdf.take(4), [37, 80, 68, 70]);
          expect(normalPdf.take(4), [37, 80, 68, 70]);
          expect(doctorPdf.length, greaterThan(500));

          final rows = PdfReportService.clinicalMedicineTableRows([
            activeMed,
            disabledMed,
          ], const {});
          expect(rows.length, 2);
          expect(rows[0][0], 'Deferasirox');
          expect(rows[1][0], 'Hydroxyurea');
          expect(rows[0][3], 'Active');
          expect(rows[1][3], 'Inactive');

          final activeOnlyPdf = await PdfReportService.buildBytes(
            settings: const AppSettings(
              doctorShareMode: true,
              patientName: 'Ari Rahman',
            ),
            medicines: [activeMed],
            transfusions: const [],
            labs: const [],
            symptoms: const [],
            hospitalVisits: const [],
            stocks: const [],
            donors: const [],
            growthRecords: const [],
            intelligence: CareIntelligenceSnapshot.empty(),
            patientId: 'TC-1234',
            generatedAt: DateTime(2026, 5, 17),
          );
          expect(doctorPdf.length, greaterThan(activeOnlyPdf.length));
        },
      );
    },
  );

  group('P1-2: PDF Unicode and Bangla / Bengali font rendering', () {
    test(
      'renders Bangla Unicode patient name, medicines, notes, and hospital without glyph errors',
      () async {
        final banglaMed = Medicine(
          id: 'med-b1',
          name: 'ফলিক এসিড (Folic Acid)',
          dosage: '৫ মি.গ্রা.',
          frequency: 'Once daily',
          times: const ['09:00'],
          color: 0xFF059669,
          notes: 'নিয়মিত সেবন করুন',
          enabled: true,
          createdAt: DateTime(2026, 1, 1),
        );
        final banglaVisit = HospitalVisit(
          id: 'v-b1',
          date: DateTime(2026, 5, 10),
          hospital: 'ঢাকা মেডিকেল কলেজ হাসপাতাল',
          doctor: 'ডাঃ রফিকুল ইসলাম',
          reason: 'নিয়মিত রক্ত সঞ্চালন ফলো-আপ',
          notes: 'রোগীর অবস্থা সন্তোষজনক',
          createdAt: DateTime(2026, 5, 10),
        );
        final banglaTransfusion = Transfusion(
          id: 't-b1',
          date: DateTime(2026, 5, 1),
          hemoglobin: 8.5,
          bloodType: 'B+',
          volume: 350,
          hospital: 'ঢাকা মেডিকেল কলেজ',
          notes: 'রক্তদান সম্পন্ন',
          createdAt: DateTime(2026, 5, 1),
        );

        final pdfBytes = await PdfReportService.buildBytes(
          settings: const AppSettings(
            patientName: 'আরিফ রহমান',
            doctorName: 'ডাঃ রফিকুল ইসলাম',
            hospitalName: 'ঢাকা মেডিকেল কলেজ হাসপাতাল',
            condition: 'থ্যালাসেমিয়া মেজর',
          ),
          medicines: [banglaMed],
          transfusions: [banglaTransfusion],
          labs: const [],
          symptoms: const [],
          hospitalVisits: [banglaVisit],
          stocks: const [],
          donors: const [],
          growthRecords: const [],
          intelligence: CareIntelligenceSnapshot.empty(),
          patientId: 'TC-বাংলা-01',
          generatedAt: DateTime(2026, 5, 17),
        );

        final clinicalBytes = await PdfReportService.buildBytes(
          settings: const AppSettings(
            doctorShareMode: true,
            patientName: 'আরিফ রহমান',
            doctorName: 'ডাঃ রফিকুল ইসলাম',
            hospitalName: 'ঢাকা মেডিকেল কলেজ হাসপাতাল',
            condition: 'থ্যালাসেমিয়া মেজর',
          ),
          medicines: [banglaMed],
          transfusions: [banglaTransfusion],
          labs: const [],
          symptoms: const [],
          hospitalVisits: [banglaVisit],
          stocks: const [],
          donors: const [],
          growthRecords: const [],
          intelligence: CareIntelligenceSnapshot.empty(),
          patientId: 'TC-বাংলা-01',
          generatedAt: DateTime(2026, 5, 17),
        );

        expect(pdfBytes.take(4), [37, 80, 68, 70]);
        expect(clinicalBytes.take(4), [37, 80, 68, 70]);
        final embeddedFonts = String.fromCharCodes(
          pdfBytes.where((byte) => byte >= 32 && byte <= 126),
        );
        expect(embeddedFonts, contains('NotoSans'));
        expect(embeddedFonts, contains('NotoSansBengali'));
      },
    );
  });

  group('P2-1: Notification cancellation fallback using persisted ownership', () {
    test(
      'persists medicine to reminder ID ownership and cancels owned IDs when pending enumeration fails',
      () async {
        // Seed SharedPreferences directly with a pre-built ownership map to
        // avoid calling scheduleSnoozedMedicine which requires the
        // FlutterLocalNotificationsPlugin singleton to be initialised
        // (unavailable in pure unit tests).
        const medicineId = 'med-fallback-test';
        const snoozeId = 123456789;
        SharedPreferences.setMockInitialValues({
          'thalcare_medicine_owned_notification_ids':
              '{"$medicineId":[$snoozeId]}',
          'notif_owned_ids': ['$snoozeId'],
        });
        final prefs = await SharedPreferences.getInstance();
        final notifService = NotificationService(prefs);

        // Verify the ownership map was loaded correctly.
        final ownershipMap = notifService.getPersistedMedicineOwnershipMap();
        expect(ownershipMap.containsKey(medicineId), isTrue);
        expect(ownershipMap[medicineId], isNotEmpty);

        // cancelMedicineReminders must be resilient: even when the plugin
        // platform channel is unavailable (no binding in unit tests), the
        // persisted ownership map must still be cleaned up.
        await notifService.cancelMedicineReminders(medicineId);
        final updatedMap = notifService.getPersistedMedicineOwnershipMap();
        expect(updatedMap.containsKey(medicineId), isFalse);
      },
    );
  });
}

Future<void> _pumpTestUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 50));
}

void _primeProviderForWidgetTest(MedicineProvider provider) {
  provider.isLoading = false;
}

class _FakeNotificationService extends NotificationService {
  _FakeNotificationService(
    super.prefs, {
    this.permission = true,
    bool? exactPermission,
    TestNotificationResult? testResult,
    this.throwPermission = false,
    this.throwCancel = false,
    this.hangSchedule = false,
  }) : exactPermission = exactPermission ?? permission,
       testResult =
           testResult ??
           (permission
               ? const TestNotificationResult.sent()
               : const TestNotificationResult.notificationsDisabled());

  final bool permission;
  final bool exactPermission;
  final TestNotificationResult testResult;
  final bool throwPermission;
  final bool throwCancel;
  final bool hangSchedule;
  int restoreCalls = 0;
  int verifyCalls = 0;
  List<Medicine> lastRestoredMedicines = const [];
  List<Transfusion> lastRestoredTransfusions = const [];
  AppSettings? lastRestoredSettings;

  @override
  Future<void> initialize() async {}

  @override
  Future<NotificationPermissionStatus> getPermissionStatus() async {
    return NotificationPermissionStatus(
      notification: permission
          ? PermissionStatus.granted
          : PermissionStatus.denied,
      exactAlarm: exactPermission,
    );
  }

  @override
  Future<PermissionResult> requestAllPermissions() async {
    if (throwPermission) throw StateError('permission failure');
    return PermissionResult(
      notificationGranted: permission,
      exactAlarmGranted: exactPermission,
    );
  }

  @override
  Future<bool> restoreAllNotifications(
    List<Medicine> medicines,
    List<Transfusion> transfusions,
    AppSettings settings,
  ) async {
    restoreCalls++;
    lastRestoredMedicines = List<Medicine>.from(medicines);
    lastRestoredTransfusions = List<Transfusion>.from(transfusions);
    lastRestoredSettings = settings;
    if (hangSchedule) {
      await Future<void>.delayed(const Duration(days: 1));
    }
    return permission && exactPermission;
  }

  @override
  Future<bool> verifyAndRescheduleIfNeeded(
    List<Medicine> medicines,
    List<Transfusion> transfusions,
    AppSettings settings,
  ) async {
    verifyCalls++;
    return permission && exactPermission;
  }

  @override
  Future<void> cancelAll() async {
    if (throwCancel) throw StateError('cancel failure');
  }

  @override
  Future<TestNotificationResult> sendTestNotification({
    bool sound = true,
  }) async => testResult;

  @override
  Future<NotificationDiagnostics> collectDiagnostics() async {
    return NotificationDiagnostics(
      initialized: true,
      timezoneInitialized: true,
      notificationGranted: permission,
      exactAlarmGranted: exactPermission,
      batteryOptimizationIgnored: true,
      channelExists: true,
      channelBlocked: false,
      channelHealthy: true,
      iconConfigured: true,
      pendingCount: permission && exactPermission ? 1 : 0,
      ownedIds: const [],
      lastScheduleTime: null,
      lastFailureReason: permission
          ? exactPermission
                ? null
                : 'Exact alarms are off. Allow Alarms & reminders for ThalCare+ in system settings'
          : 'Notifications are off. Allow notifications for ThalCare+ in system settings',
    );
  }

  @override
  Future<RepairReminderResult> repairReminderSystem(
    List<Medicine> medicines,
    List<Transfusion> transfusions,
    AppSettings settings,
  ) async {
    final diagnostics = await collectDiagnostics();
    return RepairReminderResult(
      repaired: permission && exactPermission,
      message: diagnostics.canSchedule
          ? 'Reminder system repaired successfully'
          : diagnostics.bestFailureMessage,
      diagnostics: diagnostics,
    );
  }

  String? lastSnoozeDoseDate;
  String? lastSnoozeTime;
  DateTime? lastSnoozeScheduledAt;

  @override
  Future<bool> scheduleSnoozedMedicine(
    Medicine medicine,
    String time,
    DateTime scheduledAt,
    bool sound, {
    String? doseDate,
  }) async {
    lastSnoozeDoseDate = doseDate;
    lastSnoozeTime = time;
    lastSnoozeScheduledAt = scheduledAt;
    return true;
  }
}

String _medicinePayloadForTest(
  String medicineId,
  String time,
  String scheduledDate,
) {
  return 'medicine|$medicineId|$time|$scheduledDate';
}
