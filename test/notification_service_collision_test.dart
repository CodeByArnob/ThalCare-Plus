import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:thalcare_flutter/core/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late NotificationService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'notif_owned_ids': ['314159'],
      'thalcare_medicine_owned_notification_ids': '{"synthetic-med":[314159]}',
      'thalcare_last_schedule_time': '2026-01-02T03:04:05.000',
    });
    prefs = await SharedPreferences.getInstance();
    service = NotificationService(prefs);
  });

  test(
    'collision aborts before cancellation or replacement scheduling',
    () async {
      var pendingRead = 0;
      var cancellations = 0;
      var schedules = 0;
      var ownershipWrites = 0;

      final refreshed = await service.runRefreshTransactionForTesting(
        logicalIds: {
          'synthetic-med|09:00': 314159,
          'synthetic-med-2|08:00': 314159,
        },
        readPendingIds: () async {
          pendingRead++;
          return {314159};
        },
        cancelExisting: () async => cancellations++,
        scheduleReplacement: () async => schedules++,
        persistOwnership: () async => ownershipWrites++,
      );

      expect(refreshed, isFalse);
      expect(pendingRead, 1);
      expect(cancellations, 0);
      expect(schedules, 0);
      expect(ownershipWrites, 0);
    },
  );

  test(
    'collision leaves persisted ownership and schedule metadata unchanged',
    () async {
      final beforeOwned = prefs.getStringList('notif_owned_ids');
      final beforeMedicineMap = prefs.getString(
        'thalcare_medicine_owned_notification_ids',
      );
      final beforeScheduleTime = prefs.getString('thalcare_last_schedule_time');

      final refreshed = await service.runRefreshTransactionForTesting(
        logicalIds: {
          'synthetic-a|09:00': 314159,
          'synthetic-b|weekly-1-09:00': 314159,
        },
        readPendingIds: () async => {314159},
        cancelExisting: () async => fail('collision must not cancel'),
        scheduleReplacement: () async => fail('collision must not schedule'),
        persistOwnership: () async =>
            fail('collision must not write ownership'),
      );

      expect(refreshed, isFalse);
      expect(prefs.getStringList('notif_owned_ids'), beforeOwned);
      expect(
        prefs.getString('thalcare_medicine_owned_notification_ids'),
        beforeMedicineMap,
      );
      expect(
        prefs.getString('thalcare_last_schedule_time'),
        beforeScheduleTime,
      );
    },
  );

  test(
    'snooze collision is blocked before scheduling or ownership writes',
    () async {
      var schedules = 0;
      var ownershipWrites = 0;

      final scheduled = await service.runSnoozeTransactionForTesting(
        snoozeId: 271828,
        payload: 'medicine|synthetic-med|09:00|2026-01-02',
        logicalIds: {
          'synthetic-med|snooze-09:00': 271828,
          'synthetic-other|daily': 271828,
        },
        ownedIds: {},
        medicineOwnedIds: {},
        pending: const [],
        schedule: () async => schedules++,
        persistOwnership: () async => ownershipWrites++,
      );

      expect(scheduled, isFalse);
      expect(schedules, 0);
      expect(ownershipWrites, 0);
    },
  );

  test(
    'non-collision refresh keeps the normal cancellation and scheduling path',
    () async {
      final operations = <String>[];

      final refreshed = await service.runRefreshTransactionForTesting(
        logicalIds: {'synthetic-med|09:00': 101, 'synthetic-med|14:00': 202},
        readPendingIds: () async => <int>{},
        cancelExisting: () async => operations.add('cancel'),
        scheduleReplacement: () async => operations.add('schedule'),
        persistOwnership: () async => operations.add('persist'),
      );

      expect(refreshed, isTrue);
      expect(operations, ['cancel', 'schedule', 'persist']);
    },
  );
}
