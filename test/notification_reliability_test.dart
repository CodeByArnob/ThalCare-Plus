import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:thalcare_flutter/core/providers/medicine_provider.dart';
import 'package:thalcare_flutter/core/services/notification_service.dart';
import 'package:thalcare_flutter/core/services/storage_service.dart';
import 'package:thalcare_flutter/core/theme/app_theme.dart';
import 'package:thalcare_flutter/features/meds/meds_screen.dart';
import 'package:thalcare_flutter/features/settings/settings_screen.dart';
import 'package:thalcare_flutter/shared/models/app_models.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const _notifChannel = MethodChannel('dexterous.com/flutter/local_notifications');
const _permChannel = MethodChannel('flutter.baseflow.com/permissions/methods');

class _FakeAndroidNotificationHost {
  bool notificationsEnabled = true;
  bool exactAlarmsAllowed = true;
  bool batteryOptimizationIgnored = false;
  bool throwExactAlarmOnFirstZonedSchedule = false;
  bool notificationPermanentlyDenied = false;

  int requestNotifCount = 0;
  int requestExactCount = 0;
  int requestBatteryCount = 0;
  int openAppSettingsCount = 0;

  final List<Map<String, dynamic>> zonedSchedules = [];
  final List<int> cancelledIds = [];
  final Map<int, Map<String, dynamic>> pending = {};
  final List<Map<String, dynamic>> channels = [];

  Future<dynamic> handleNotifMethod(MethodCall call) async {
    switch (call.method) {
      case 'initialize':
        return true;
      case 'areNotificationsEnabled':
        return notificationsEnabled;
      case 'canScheduleExactNotifications':
        return exactAlarmsAllowed;
      case 'requestNotificationsPermission':
        requestNotifCount++;
        return notificationsEnabled;
      case 'requestExactAlarmsPermission':
        requestExactCount++;
        return exactAlarmsAllowed;
      case 'createNotificationChannel':
        final args = Map<String, dynamic>.from(call.arguments as Map);
        channels.removeWhere((c) => c['id'] == args['id']);
        channels.add(args);
        return null;
      case 'deleteNotificationChannel':
        final id = call.arguments as String;
        channels.removeWhere((c) => c['id'] == id);
        return null;
      case 'getNotificationChannels':
        return channels
            .map(
              (c) => <String, dynamic>{
                'id': c['id'],
                'name': c['name'],
                'description': c['description'],
                'groupId': c['groupId'],
                'showBadge': c['showBadge'] ?? true,
                'importance': c['importance'] ?? Importance.max.value,
                'bypassDnd': c['bypassDnd'] ?? false,
                'playSound': c['playSound'] ?? true,
                'enableVibration': c['enableVibration'] ?? true,
                'enableLights': c['enableLights'] ?? false,
                'ledColor': c['ledColor'] ?? 0,
                'audioAttributesUsage': c['audioAttributesUsage'] ?? 5,
              },
            )
            .toList();
      case 'zonedSchedule':
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final specifics = Map<String, dynamic>.from(
          args['platformSpecifics'] as Map,
        );
        final mode = specifics['scheduleMode'] as String?;
        if (throwExactAlarmOnFirstZonedSchedule &&
            mode != AndroidScheduleMode.inexactAllowWhileIdle.name) {
          throwExactAlarmOnFirstZonedSchedule = false;
          throw PlatformException(
            code: 'exact_alarms_not_permitted',
            message: 'Exact alarms are not permitted',
          );
        }
        zonedSchedules.add(args);
        pending[args['id'] as int] = args;
        return null;
      case 'pendingNotificationRequests':
        return pending.values
            .map(
              (e) => <String, dynamic>{
                'id': e['id'],
                'title': e['title'],
                'body': e['body'],
                'payload': e['payload'],
              },
            )
            .toList();
      case 'cancel':
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final id = args['id'] as int;
        cancelledIds.add(id);
        pending.remove(id);
        return null;
      case 'cancelAll':
        pending.clear();
        return null;
      case 'show':
        return null;
      default:
        return null;
    }
  }

  Future<dynamic> handlePermMethod(MethodCall call) async {
    switch (call.method) {
      case 'checkPermissionStatus':
        final perm = call.arguments as int;
        if (perm == Permission.notification.value) {
          return notificationsEnabled
              ? PermissionStatus.granted.index
              : PermissionStatus.denied.index;
        }
        if (perm == Permission.ignoreBatteryOptimizations.value) {
          return batteryOptimizationIgnored
              ? PermissionStatus.granted.index
              : PermissionStatus.denied.index;
        }
        return PermissionStatus.denied.index;
      case 'shouldShowRequestPermissionRationale':
        final perm = call.arguments as int;
        if (perm == Permission.notification.value) {
          return !notificationPermanentlyDenied;
        }
        return false;
      case 'requestPermissions':
        final perms = (call.arguments as List).cast<int>();
        final result = <int, int>{};
        for (final perm in perms) {
          if (perm == Permission.ignoreBatteryOptimizations.value) {
            requestBatteryCount++;
            result[perm] = batteryOptimizationIgnored
                ? PermissionStatus.granted.index
                : PermissionStatus.denied.index;
          } else if (perm == Permission.notification.value) {
            requestNotifCount++;
            result[perm] = notificationsEnabled
                ? PermissionStatus.granted.index
                : (notificationPermanentlyDenied
                      ? PermissionStatus.permanentlyDenied.index
                      : PermissionStatus.denied.index);
          } else {
            result[perm] = PermissionStatus.denied.index;
          }
        }
        return result;
      case 'openAppSettings':
        openAppSettingsCount++;
        return true;
      default:
        return null;
    }
  }
}

Medicine _sampleMedicine({
  String id = 'med-1',
  String name = 'Chelova',
  List<String> times = const ['09:00', '21:00'],
  String frequency = 'Twice daily',
  List<WeeklyReminderSlot> weeklySchedule = const [],
}) {
  return Medicine(
    id: id,
    name: name,
    dosage: '250 mg',
    frequency: frequency,
    times: times,
    weeklySchedule: weeklySchedule,
    color: 0xFFF97316,
    notes: '',
    enabled: true,
    createdAt: DateTime(2026, 5, 1),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  StorageService.useInMemoryKeyForTesting();

  late _FakeAndroidNotificationHost host;
  FlutterLocalNotificationsPlatform? originalPlatform;

  setUp(() {
    host = _FakeAndroidNotificationHost();
    try {
      originalPlatform = FlutterLocalNotificationsPlatform.instance;
    } catch (_) {
      originalPlatform = null;
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_notifChannel, host.handleNotifMethod);
    messenger.setMockMethodCallHandler(_permChannel, host.handlePermMethod);
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_notifChannel, null);
    messenger.setMockMethodCallHandler(_permChannel, null);
    if (originalPlatform != null) {
      FlutterLocalNotificationsPlatform.instance = originalPlatform!;
    }
    debugDefaultTargetPlatformOverride = null;
  });

  group('Schedule mode, fallback & visibility', () {
    test('resolveScheduleMode prefers alarmClock when exact granted and falls back to inexactAllowWhileIdle', () {
      expect(
        NotificationService.resolveScheduleMode(exactAlarmGranted: true),
        AndroidScheduleMode.alarmClock,
      );
      expect(
        NotificationService.resolveScheduleMode(
          exactAlarmGranted: true,
          preferAlarmClock: false,
        ),
        AndroidScheduleMode.exactAllowWhileIdle,
      );
      expect(
        NotificationService.resolveScheduleMode(exactAlarmGranted: false),
        AndroidScheduleMode.inexactAllowWhileIdle,
      );
    });

    test('notification details configure Priority.max and NotificationVisibility.public', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = NotificationService(prefs);

      final details = service.buildNotificationDetailsForTesting(
        sound: true,
        payload: 'medicine|med-1|09:00|',
      );
      expect(details.android?.importance, Importance.max);
      expect(details.android?.priority, Priority.max);
      expect(details.android?.visibility, NotificationVisibility.public);
      expect(details.android?.actions?.map((a) => a.id), [
        notificationActionTaken,
        notificationActionSkipped,
        notificationActionSnoozed,
      ]);
    });

    test('scheduleAllReminders uses alarmClock when exact alarm is permitted', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = NotificationService(prefs);
      final med = _sampleMedicine(times: const ['09:00']);

      final ok = await service.scheduleAllReminders(
        [med],
        const [],
        const AppSettings(notificationsEnabled: true),
      );

      expect(ok, isTrue);
      expect(host.zonedSchedules, hasLength(NotificationService.defaultPreScheduleDays));
      for (final call in host.zonedSchedules) {
        final specifics = Map<String, dynamic>.from(
          call['platformSpecifics'] as Map,
        );
        expect(specifics['scheduleMode'], AndroidScheduleMode.alarmClock.name);
        expect(specifics['priority'], Priority.max.value);
        expect(specifics['visibility'], NotificationVisibility.public.index);
      }
      expect(prefs.getBool('thalcare_reminders_active_mirror'), isTrue);
    });

    test('scheduleAllReminders falls back to inexactAllowWhileIdle when exact alarm permission is off', () async {
      host.exactAlarmsAllowed = false;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = NotificationService(prefs);
      final med = _sampleMedicine(times: const ['09:00']);

      final ok = await service.scheduleAllReminders(
        [med],
        const [],
        const AppSettings(notificationsEnabled: true),
      );

      expect(ok, isTrue);
      expect(host.zonedSchedules, hasLength(NotificationService.defaultPreScheduleDays));
      for (final call in host.zonedSchedules) {
        final specifics = Map<String, dynamic>.from(
          call['platformSpecifics'] as Map,
        );
        expect(
          specifics['scheduleMode'],
          AndroidScheduleMode.inexactAllowWhileIdle.name,
        );
      }
      final diagnostics = await service.collectDiagnostics();
      expect(diagnostics.exactAlarmGranted, isFalse);
      expect(diagnostics.pendingCount, NotificationService.defaultPreScheduleDays);
      expect(diagnostics.bestFailureMessage, contains('Exact alarms'));
    });

    test('zonedSchedule exact_alarms_not_permitted exception triggers inexactAllowWhileIdle fallback', () async {
      host.exactAlarmsAllowed = true;
      host.throwExactAlarmOnFirstZonedSchedule = true;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = NotificationService(prefs);
      final med = _sampleMedicine(times: const ['09:00']);

      final ok = await service.scheduleAllReminders(
        [med],
        const [],
        const AppSettings(notificationsEnabled: true),
      );

      expect(ok, isTrue);
      final firstSpecifics = Map<String, dynamic>.from(
        host.zonedSchedules.first['platformSpecifics'] as Map,
      );
      expect(
        firstSpecifics['scheduleMode'],
        AndroidScheduleMode.inexactAllowWhileIdle.name,
      );
      final diagnostics = await service.collectDiagnostics();
      expect(diagnostics.bestFailureMessage, contains('Exact alarms'));
    });

    test('scheduleSnoozedMedicine falls back to inexactAllowWhileIdle when exact alarm is off', () async {
      host.exactAlarmsAllowed = false;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.initialize();
      final med = _sampleMedicine(times: const ['09:00']);
      await storage.saveMedicines([med]);
      final service = NotificationService(prefs, storage: storage);

      final ok = await service.scheduleSnoozedMedicine(
        med,
        '09:00',
        DateTime.now().add(const Duration(minutes: 15)),
        true,
      );

      expect(ok, isTrue);
      expect(host.zonedSchedules, hasLength(1));
      final specifics = Map<String, dynamic>.from(
        host.zonedSchedules.single['platformSpecifics'] as Map,
      );
      expect(
        specifics['scheduleMode'],
        AndroidScheduleMode.inexactAllowWhileIdle.name,
      );
    });

    test('repairReminderSystem still schedules fallback reminders when exact alarm is off', () async {
      host.exactAlarmsAllowed = false;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = NotificationService(prefs);
      final med = _sampleMedicine(times: const ['09:00']);

      final result = await service.repairReminderSystem(
        [med],
        const [],
        const AppSettings(notificationsEnabled: true),
      );

      expect(result.repaired, isFalse);
      expect(result.message, contains('Exact alarms'));
      expect(
        result.diagnostics.pendingCount,
        NotificationService.defaultPreScheduleDays,
      );
    });
  });

  group('One-shot prompt trap elimination', () {
    test('requestAllPermissions re-prompts exact alarms and battery optimization even when prompted keys are already true', () async {
      host.exactAlarmsAllowed = false;
      host.batteryOptimizationIgnored = false;
      SharedPreferences.setMockInitialValues({
        'thalcare_notification_prompted': true,
        'thalcare_exact_alarm_prompted': true,
        'thalcare_battery_optimization_prompted': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final service = NotificationService(prefs);

      final res1 = await service.requestAllPermissions();
      expect(res1.notificationGranted, isTrue);
      expect(res1.exactAlarmGranted, isFalse);
      expect(host.requestExactCount, 1);

      // Simulate user granting exact alarm on second tap; battery prompt must still fire.
      host.exactAlarmsAllowed = true;
      await Future<void>.delayed(const Duration(milliseconds: 850));
      final res2 = await service.requestAllPermissions();
      expect(res2.allGranted, isTrue);
      expect(host.requestBatteryCount, 1);
    });

    test('explicit requestExactAlarmPermission and requestBatteryOptimizationExemption always re-prompt', () async {
      host.exactAlarmsAllowed = false;
      host.batteryOptimizationIgnored = false;
      SharedPreferences.setMockInitialValues({
        'thalcare_exact_alarm_prompted': true,
        'thalcare_battery_optimization_prompted': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final service = NotificationService(prefs);

      expect(await service.requestExactAlarmPermission(), isFalse);
      expect(await service.requestExactAlarmPermission(), isFalse);
      expect(host.requestExactCount, 2);

      expect(await service.requestBatteryOptimizationExemption(), isFalse);
      expect(await service.requestBatteryOptimizationExemption(), isFalse);
      expect(host.requestBatteryCount, 2);

      host.exactAlarmsAllowed = true;
      host.batteryOptimizationIgnored = true;
      expect(await service.requestExactAlarmPermission(), isTrue);
      expect(await service.requestBatteryOptimizationExemption(), isTrue);
    });

    test('requestNotificationPermission opens app settings when permanently denied', () async {
      host.notificationsEnabled = false;
      host.notificationPermanentlyDenied = true;
      SharedPreferences.setMockInitialValues({
        'thalcare_notification_prompted': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final service = NotificationService(prefs);

      final granted = await service.requestNotificationPermission();
      expect(granted, isFalse);
      expect(host.openAppSettingsCount, 1);
    });
  });

  group('Pre-scheduling & Asia/Dhaka schedule math', () {
    test('buildPreScheduledReminderPlans allocates 14 Dhaka days per daily slot and respects max cap round-robin', () {
      NotificationService.initializeTimezone();
      final dhaka = tz.getLocation(NotificationService.timeZoneName);
      final now = tz.TZDateTime(dhaka, 2026, 5, 5, 8, 59, 40); // 20s before 09:00

      final med = _sampleMedicine(times: const ['09:00', '21:00']);
      final plans = buildPreScheduledReminderPlans(
        [med],
        const [],
        const AppSettings(notificationsEnabled: true),
        now: now,
      );

      // 09:00 is <30s away so starts May 6; 21:00 starts May 5; 14 occurrences each = 28 plans.
      expect(plans, hasLength(28));
      expect(plans.map((p) => p.id).toSet(), hasLength(28));

      final morningPlans = plans
          .where((p) => p.logicalKey.contains('|09:00|'))
          .toList();
      final nightPlans = plans
          .where((p) => p.logicalKey.contains('|21:00|'))
          .toList();
      expect(morningPlans, hasLength(14));
      expect(nightPlans, hasLength(14));
      expect(morningPlans.first.scheduledDate.day, 6);
      expect(nightPlans.first.scheduledDate.day, 5);
      expect(morningPlans.every((p) => p.scheduledDate.location.name == 'Asia/Dhaka'), isTrue);

      // Verify round-robin cap distributes occurrences evenly when many medicines exist.
      final manyMeds = List.generate(
        10,
        (i) => _sampleMedicine(id: 'm-$i', times: const ['08:00', '20:00']),
      );
      final capped = buildPreScheduledReminderPlans(
        manyMeds,
        const [],
        const AppSettings(notificationsEnabled: true),
        now: now,
        maxTotalPlans: 40,
      );
      expect(capped, hasLength(40));
      // 10 medicines * 2 slots = 20 slots -> 2 days per slot (4 plans per medicine) in round-robin order.
      for (final m in manyMeds) {
        expect(
          capped.where((p) => p.logicalKey.startsWith('${m.id}|')),
          hasLength(4),
        );
      }
    });

    test('verifyAndRescheduleIfNeeded only schedules missing dates without duplicating existing pending alarms', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = NotificationService(prefs);
      final med = _sampleMedicine(times: const ['09:00']);
      const settings = AppSettings(notificationsEnabled: true);

      await service.scheduleAllReminders([med], const [], settings);
      final initialCount = host.zonedSchedules.length;
      expect(initialCount, NotificationService.defaultPreScheduleDays);

      // Simulate Day 0 firing and dropping from pending list.
      final firstId = host.pending.keys.first;
      host.pending.remove(firstId);
      host.zonedSchedules.clear();

      final ok = await service.verifyAndRescheduleIfNeeded(
        [med],
        const [],
        settings,
      );
      expect(ok, isTrue);
      expect(host.zonedSchedules, hasLength(1));
      expect(host.zonedSchedules.single['id'], firstId);
    });
  });

  group('MedicineProvider fallback & UI banners', () {
    test('provider refreshes fallback schedules on save and upgrades to alarmClock when exact alarm is later granted', () async {
      host.exactAlarmsAllowed = false;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.initialize();
      await storage.saveSettings(const AppSettings(notificationsEnabled: true));
      final service = NotificationService(prefs, storage: storage);
      final provider = MedicineProvider(
        storage: storage,
        notifications: service,
      );
      addTearDown(provider.dispose);
      await provider.load();
      await provider.syncPermissionState();

      expect(provider.areRemindersScheduledWithFallback, isTrue);
      expect(provider.shouldShowPermissionWarning, isTrue);
      expect(provider.isBatteryOptimizationWarningVisible, isTrue);

      final saved = await provider.saveMedicine(
        _sampleMedicine(times: const ['09:00']),
      );
      expect(saved, isTrue);
      expect(host.zonedSchedules, isNotEmpty);
      expect(
        Map<String, dynamic>.from(
          host.zonedSchedules.last['platformSpecifics'] as Map,
        )['scheduleMode'],
        AndroidScheduleMode.inexactAllowWhileIdle.name,
      );

      // Now grant exact alarm permission and sync on resume -> upgrades to alarmClock.
      host.zonedSchedules.clear();
      host.exactAlarmsAllowed = true;
      await provider.syncPermissionState();
      expect(provider.areRemindersActive, isTrue);
      expect(
        Map<String, dynamic>.from(
          host.zonedSchedules.last['platformSpecifics'] as Map,
        )['scheduleMode'],
        AndroidScheduleMode.alarmClock.name,
      );
    });

    testWidgets('MedsScreen displays exact-alarm & battery banners and Fix/Allow re-prompt', (tester) async {
      try {
        host.exactAlarmsAllowed = false;
        host.batteryOptimizationIgnored = false;
        SharedPreferences.setMockInitialValues({});
        final provider = await tester.runAsync(() async {
          final prefs = await SharedPreferences.getInstance();
          final storage = StorageService(prefs);
          await storage.initialize();
          await storage.saveSettings(
            const AppSettings(notificationsEnabled: true),
          );
          final service = NotificationService(prefs, storage: storage);
          final p = MedicineProvider(
            storage: storage,
            notifications: service,
          );
          await p.load();
          await p.syncPermissionState();
          return p;
        });
        addTearDown(provider!.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<MedicineProvider>.value(
            value: provider,
            child: MaterialApp(theme: buildAppTheme(), home: const MedsScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Exact alarm permission needed'), findsOneWidget);
        expect(find.text('Battery optimization active'), findsOneWidget);

        await tester.tap(find.text('Fix'));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(host.requestExactCount, 1);

        await tester.tap(find.text('Allow'));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(host.requestBatteryCount, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('SettingsScreen shows permission/battery banners and Repair re-prompts missing permissions', (tester) async {
      try {
        host.exactAlarmsAllowed = false;
        host.batteryOptimizationIgnored = false;
        SharedPreferences.setMockInitialValues({});
        final provider = await tester.runAsync(() async {
          final prefs = await SharedPreferences.getInstance();
          final storage = StorageService(prefs);
          await storage.initialize();
          await storage.saveSettings(
            const AppSettings(notificationsEnabled: true),
          );
          final service = NotificationService(prefs, storage: storage);
          final p = MedicineProvider(
            storage: storage,
            notifications: service,
          );
          await p.load();
          await p.syncPermissionState();
          return p;
        });
        addTearDown(provider!.dispose);

        tester.view.physicalSize = const Size(360, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ChangeNotifierProvider<MedicineProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: buildAppTheme(),
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Allow Exact Alarms'), findsOneWidget);
        expect(find.text('Battery Optimization Active'), findsOneWidget);

        await tester.ensureVisible(find.text('Repair Reminder System'));
        await tester.pump();
        await tester.tap(find.text('Repair Reminder System'));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(host.requestExactCount, greaterThanOrEqualTo(1));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('AndroidManifest & native receiver checks', () {
    test('AndroidManifest declares WAKE_LOCK, ActionBroadcastReceiver, and NotificationRescheduleReceiver while preserving activity & backup attrs', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android.permission.WAKE_LOCK'));
      expect(manifest, contains('android.permission.SCHEDULE_EXACT_ALARM'));
      expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
      expect(
        manifest,
        contains('android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS'),
      );
      expect(
        manifest,
        contains('com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver'),
      );
      expect(
        manifest,
        contains('com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver'),
      );
      expect(manifest, contains('.NotificationRescheduleReceiver'));
      expect(manifest, contains('android.intent.action.BOOT_COMPLETED'));
      expect(manifest, contains('android.intent.action.MY_PACKAGE_REPLACED'));
      expect(
        manifest,
        contains('android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED'),
      );
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:name=".MainActivity"'));

      final receiverKt = File(
        'android/app/src/main/kotlin/com/arnobrazz/thalcare_flutter/NotificationRescheduleReceiver.kt',
      ).readAsStringSync();
      expect(receiverKt, contains('@Keep'));
      expect(receiverKt, contains('PARTIAL_WAKE_LOCK'));
      expect(receiverKt, contains('inexactAllowWhileIdle'));
      expect(receiverKt, contains('alarmClock'));
    });
  });
}
