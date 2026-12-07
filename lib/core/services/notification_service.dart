// ignore_for_file: prefer_interpolation_to_compose_strings

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../shared/models/app_models.dart';
import 'safe_diagnostics.dart';
import '../utils/time_format.dart';
import 'storage_service.dart';

enum NotificationLogLevel { verbose, debug, info, warning, error }

const notificationActionTaken = 'medicine_taken';
const notificationActionSkipped = 'medicine_skipped';
const notificationActionSnoozed = 'medicine_snoozed';

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse details) {
  NotificationService.handleBackgroundResponse(details);
}

class NotificationService {
  NotificationService(this._prefs, {StorageService? storage})
    : _storage = storage {
    _log(NotificationLogLevel.info, 'INIT', 'NotificationService created');
  }

  final SharedPreferences _prefs;
  final StorageService? _storage; // ignore: unused_field
  final _plugin = FlutterLocalNotificationsPlugin();

  static bool _timezoneInitialized = false;
  bool _initialized = false;
  Future<void>? _initializationFuture;
  DateTime? _lastPermissionOperation;
  bool _permissionRequestInProgress = false;
  bool _scheduleInProgress = false;
  Completer<bool>? _scheduleCompleter;
  String? _lastFailureReason;

  static const reminderChannelId = 'med_reminders_v2_high';
  static const _legacyChannelIds = ['med_reminders_high'];
  static const _notificationIcon = 'ic_stat_notify';
  static const _permissionCacheTimeKey = 'thalcare_last_permission_check';
  static const _cachedNotificationPermissionKey =
      'thalcare_notification_permission';
  static const _cachedExactAlarmPermissionKey =
      'thalcare_exact_alarm_permission';
  static const _onboardingCompletedKey = 'thalcare_permission_onboarding';
  static const _notificationPromptedKey = 'thalcare_notification_prompted';
  static const _exactAlarmPromptedKey = 'thalcare_exact_alarm_prompted';
  static const _batteryOptimizationPromptedKey =
      'thalcare_battery_optimization_prompted';
  static const _ownedIdsKey = 'notif_owned_ids';
  static const _medicineOwnershipMapKey =
      'thalcare_medicine_owned_notification_ids';
  static const _lastScheduleTimeKey = 'thalcare_last_schedule_time';
  static const _remindersActiveMirrorKey = 'thalcare_reminders_active_mirror';
  static const defaultPreScheduleDays = 14;
  static const defaultWeeklyPreScheduleWeeks = 4;
  static const maxPreScheduledAlarms = 70;
  static const _operationTimeout = Duration(seconds: 5);
  static const _toggleDebounceMs = 800;
  static const _minimumReminderLeadTime = Duration(seconds: 30);

  AndroidFlutterLocalNotificationsPlugin? get _androidPlugin => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  static String get timeZoneName => 'Asia/Dhaka';

  static void initializeTimezone() {
    try {
      if (!_timezoneInitialized) {
        tz.initializeTimeZones();
        _timezoneInitialized = true;
      }
      tz.setLocalLocation(tz.getLocation(timeZoneName));
      _log(
        NotificationLogLevel.info,
        'TIMEZONE',
        'Timezone set to ' + timeZoneName,
      );
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
    }
  }

  static void _log(NotificationLogLevel level, String tag, String message) {
    if (kDebugMode) {
      debugPrint('[NotifService][$tag] $message');
    } else {
      // Keep a release event marker while omitting dynamic message fields.
      debugPrint('[NotifService][$tag] event');
    }
  }

  Future<void> initialize() => ensureInitialized();

  Future<void> ensureInitialized({bool force = false}) {
    if (_initialized && !force) return Future<void>.value();
    if (_initializationFuture != null && !force) return _initializationFuture!;
    _initializationFuture = _initializeInternal(force: force);
    return _initializationFuture!;
  }

  Future<void> _initializeInternal({required bool force}) async {
    try {
      if (force) _initialized = false;
      initializeTimezone();
      const android = AndroidInitializationSettings(_notificationIcon);
      const initSettings = InitializationSettings(android: android);
      await _plugin
          .initialize(
            settings: initSettings,
            onDidReceiveNotificationResponse: (details) async {
              _log(
                NotificationLogLevel.info,
                'TAP',
                'Notification action received',
              );
              await _handleNotificationResponse(details);
            },
            onDidReceiveBackgroundNotificationResponse:
                notificationTapBackground,
          )
          .timeout(_operationTimeout);
      await recreateChannels();
      _initialized = true;
      _lastFailureReason = null;
      _log(NotificationLogLevel.info, 'INIT', 'Initialized');
    } catch (e) {
      _initialized = false;
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Notification setup',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      rethrow;
    } finally {
      _initializationFuture = null;
    }
  }

  Future<void> recreateChannels() async {
    await _createReminderChannel();
    await _deleteLegacyChannels();
  }

  Future<void> _createReminderChannel() async {
    await _androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        reminderChannelId,
        'Medicine Reminders',
        description: 'Critical medicine dosage alerts',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        showBadge: true,
      ),
    );
  }

  Future<void> _deleteLegacyChannels() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    for (final id in _legacyChannelIds) {
      try {
        await _androidPlugin?.deleteNotificationChannel(channelId: id);
      } catch (e) {
        logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      }
    }
  }

  NotificationPermissionStatus? getCachedPermissionStatus() {
    try {
      final cacheTime = _prefs.getString(_permissionCacheTimeKey);
      if (cacheTime == null || DateTime.tryParse(cacheTime) == null) {
        return null;
      }
      final notif = _prefs.getBool(_cachedNotificationPermissionKey);
      final exact = _prefs.getBool(_cachedExactAlarmPermissionKey);
      if (notif == null || exact == null) return null;
      return NotificationPermissionStatus(
        notification: notif
            ? PermissionStatus.granted
            : PermissionStatus.denied,
        exactAlarm: exact,
        batteryOptimizationIgnored: null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _cachePermissionStatus(
    NotificationPermissionStatus status,
  ) async {
    try {
      await Future.wait([
        _prefs.setString(
          _permissionCacheTimeKey,
          DateTime.now().toIso8601String(),
        ),
        _prefs.setBool(
          _cachedNotificationPermissionKey,
          status.notification.isGranted,
        ),
        _prefs.setBool(_cachedExactAlarmPermissionKey, status.exactAlarm),
      ]);
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
    }
  }

  Future<void> clearPermissionCache() async {
    await Future.wait([
      _prefs.remove(_permissionCacheTimeKey),
      _prefs.remove(_cachedNotificationPermissionKey),
      _prefs.remove(_cachedExactAlarmPermissionKey),
    ]);
  }

  bool isOnboardingCompleted() =>
      _prefs.getBool(_onboardingCompletedKey) ?? false;

  Future<void> setOnboardingCompleted(bool completed) =>
      _prefs.setBool(_onboardingCompletedKey, completed);

  Future<NotificationPermissionStatus> getPermissionStatus() async {
    try {
      await ensureInitialized();
      final notificationGranted = await _checkNotificationPermission();
      final exactStatus = await _checkExactAlarmPermission();
      final batteryIgnored = await _checkBatteryOptimizationIgnored();
      final status = NotificationPermissionStatus(
        notification: notificationGranted
            ? PermissionStatus.granted
            : PermissionStatus.denied,
        exactAlarm: exactStatus,
        batteryOptimizationIgnored: batteryIgnored,
      );
      await _cachePermissionStatus(status);
      _log(
        NotificationLogLevel.debug,
        'PERMISSION',
        'notification=${status.notification.name}, exact=${status.exactAlarm}, battery=${status.batteryOptimizationIgnored}',
      );
      return status;
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Permission check',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return const NotificationPermissionStatus(
        notification: PermissionStatus.denied,
        exactAlarm: false,
        batteryOptimizationIgnored: null,
      );
    }
  }

  Future<bool> _checkNotificationPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return (await Permission.notification.status).isGranted;
    }
    try {
      final enabled = await _androidPlugin?.areNotificationsEnabled();
      if (enabled != null) return enabled;
    } catch (e) {
      _log(
        NotificationLogLevel.warning,
        'PERMISSION',
        'Notification permission check failed',
      );
    }
    try {
      return (await Permission.notification.status).isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _requestNotificationPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return (await Permission.notification.request()).isGranted;
    }
    try {
      final granted = await _androidPlugin?.requestNotificationsPermission();
      if (granted != null) return granted;
    } catch (e) {
      _log(
        NotificationLogLevel.warning,
        'PERMISSION',
        'Notification permission request failed',
      );
    }
    try {
      return (await Permission.notification.request()).isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _checkExactAlarmPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      return await _androidPlugin?.canScheduleExactNotifications() ?? true;
    } catch (_) {
      return false;
    }
  }

  Future<bool?> _checkBatteryOptimizationIgnored() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      final status = await Permission.ignoreBatteryOptimizations.status;
      if (status.isGranted) return true;
      if (status.isDenied || status.isPermanentlyDenied) return false;
      return null;
    } catch (e) {
      _log(
        NotificationLogLevel.debug,
        'BATTERY',
        'Battery optimization status unavailable',
      );
      return null;
    }
  }

  Future<bool?> _requestBatteryOptimizationPrompt() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      final current = await _checkBatteryOptimizationIgnored();
      if (current == true) return true;
      await _prefs.setBool(_batteryOptimizationPromptedKey, true);
      final status = await Permission.ignoreBatteryOptimizations.request();
      if (status.isGranted) return true;
      return await _checkBatteryOptimizationIgnored();
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return await _checkBatteryOptimizationIgnored();
    }
  }

  Future<bool> _isNotificationPermanentlyDenied() async {
    try {
      return await Permission.notification.isPermanentlyDenied;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _openSystemAppSettings() async {
    try {
      return await openAppSettings();
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return false;
    }
  }

  /// Explicitly requests notification permission, opening system settings if
  /// the OS refuses the runtime dialog due to prior permanent denial.
  Future<bool> requestNotificationPermission() async {
    if (_permissionRequestInProgress) return false;
    _permissionRequestInProgress = true;
    _lastPermissionOperation = DateTime.now();
    try {
      await ensureInitialized();
      var granted = await _checkNotificationPermission();
      if (!granted) {
        final wasPrompted = _prefs.getBool(_notificationPromptedKey) ?? false;
        granted = await _requestNotificationPermission();
        await _prefs.setBool(_notificationPromptedKey, true);
        if (!granted) {
          granted = await _checkNotificationPermission();
        }
        if (!granted &&
            (wasPrompted || await _isNotificationPermanentlyDenied())) {
          await _openSystemAppSettings();
          granted = await _checkNotificationPermission();
        }
      }
      await _cachePermissionStatus(
        NotificationPermissionStatus(
          notification: granted
              ? PermissionStatus.granted
              : PermissionStatus.denied,
          exactAlarm: await _checkExactAlarmPermission(),
          batteryOptimizationIgnored: await _checkBatteryOptimizationIgnored(),
        ),
      );
      return granted;
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Notification permission request',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return false;
    } finally {
      _permissionRequestInProgress = false;
    }
  }

  /// Explicitly re-prompts Android's Alarms & reminders permission screen.
  Future<bool> requestExactAlarmPermission() async {
    if (_permissionRequestInProgress) return false;
    _permissionRequestInProgress = true;
    _lastPermissionOperation = DateTime.now();
    try {
      await ensureInitialized();
      await clearPermissionCache();
      var exact = await _checkExactAlarmPermission();
      if (!exact) {
        try {
          await _androidPlugin?.requestExactAlarmsPermission();
        } catch (e) {
          _log(
            NotificationLogLevel.warning,
            'PERMISSION',
            'Exact alarm permission request failed',
          );
        }
        await _prefs.setBool(_exactAlarmPromptedKey, true);
        exact = await _checkExactAlarmPermission();
      }
      final notificationGranted = await _checkNotificationPermission();
      final batteryIgnored = await _checkBatteryOptimizationIgnored();
      await _cachePermissionStatus(
        NotificationPermissionStatus(
          notification: notificationGranted
              ? PermissionStatus.granted
              : PermissionStatus.denied,
          exactAlarm: exact,
          batteryOptimizationIgnored: batteryIgnored,
        ),
      );
      return exact;
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Exact alarm permission request',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return false;
    } finally {
      _permissionRequestInProgress = false;
    }
  }

  /// Explicitly prompts the user to exempt ThalCare+ from battery optimization.
  Future<bool> requestBatteryOptimizationExemption() async {
    if (_permissionRequestInProgress) return false;
    _permissionRequestInProgress = true;
    _lastPermissionOperation = DateTime.now();
    try {
      await ensureInitialized();
      await clearPermissionCache();
      final granted = (await _requestBatteryOptimizationPrompt()) == true;
      final notificationGranted = await _checkNotificationPermission();
      final exact = await _checkExactAlarmPermission();
      await _cachePermissionStatus(
        NotificationPermissionStatus(
          notification: notificationGranted
              ? PermissionStatus.granted
              : PermissionStatus.denied,
          exactAlarm: exact,
          batteryOptimizationIgnored: granted,
        ),
      );
      return granted;
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Battery optimization exemption',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return false;
    } finally {
      _permissionRequestInProgress = false;
    }
  }

  Future<bool> arePermissionsGranted() async =>
      (await getPermissionStatus()).isFullyGranted;

  Future<bool> canShowImmediateNotifications() async {
    await ensureInitialized();
    return _checkNotificationPermission();
  }

  Future<bool> canScheduleExactReminders() async =>
      (await getPermissionStatus()).isFullyGranted;

  Future<PermissionResult> requestAllPermissions() async {
    if (_permissionRequestInProgress) {
      return const PermissionResult.deferred();
    }
    if (_lastPermissionOperation != null) {
      final elapsed = DateTime.now()
          .difference(_lastPermissionOperation!)
          .inMilliseconds;
      if (elapsed < _toggleDebounceMs) return const PermissionResult.deferred();
    }

    _permissionRequestInProgress = true;
    _lastPermissionOperation = DateTime.now();

    try {
      await ensureInitialized();
      await clearPermissionCache();
      var status = await getPermissionStatus();
      PermissionStatus notification = status.notification;
      var exact = status.exactAlarm;

      if (!notification.isGranted) {
        final wasPrompted = _prefs.getBool(_notificationPromptedKey) ?? false;
        var granted = await _requestNotificationPermission();
        await _prefs.setBool(_notificationPromptedKey, true);
        if (!granted) {
          granted = await _checkNotificationPermission();
        }
        if (!granted &&
            (wasPrompted || await _isNotificationPermanentlyDenied())) {
          await _openSystemAppSettings();
          granted = await _checkNotificationPermission();
        }
        notification = granted
            ? PermissionStatus.granted
            : PermissionStatus.denied;
      }

      if (notification.isGranted && !exact) {
        try {
          await _androidPlugin?.requestExactAlarmsPermission();
        } catch (e) {
          _log(
            NotificationLogLevel.warning,
            'PERMISSION',
            'Exact alarm permission request failed',
          );
        }
        await _prefs.setBool(_exactAlarmPromptedKey, true);
        exact = await _checkExactAlarmPermission();
      }

      bool? batteryIgnored = await _checkBatteryOptimizationIgnored();
      if (notification.isGranted && exact && batteryIgnored != true) {
        batteryIgnored = await _requestBatteryOptimizationPrompt();
      }

      status = NotificationPermissionStatus(
        notification: notification,
        exactAlarm: exact,
        batteryOptimizationIgnored: batteryIgnored,
      );
      await _cachePermissionStatus(status);
      await setOnboardingCompleted(true);

      final result = PermissionResult(
        notificationGranted: notification.isGranted,
        exactAlarmGranted: exact,
        batteryOptimizationIgnored: status.batteryOptimizationIgnored,
        message: !status.notification.isGranted
            ? 'Allow notifications for ThalCare+ in system settings'
            : !status.exactAlarm
            ? 'Exact alarms are off. Allow Alarms & reminders for ThalCare+ in system settings'
            : status.batteryOptimizationIgnored == false
            ? 'Reminder permissions are active, but battery optimization may delay closed-app alerts'
            : 'Reminder permissions are ready',
      );
      _lastFailureReason = result.allGranted ? null : result.message;
      return result;
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Permission request',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return PermissionResult.failed(_lastFailureReason!);
    } finally {
      _permissionRequestInProgress = false;
    }
  }

  static const _exactAlarmApproximateMessage =
      'Exact alarms are off; reminders scheduled with approximate timing. Allow Alarms & reminders for ThalCare+ in system settings';

  @visibleForTesting
  static AndroidScheduleMode resolveScheduleMode({
    required bool exactAlarmGranted,
    bool preferAlarmClock = true,
  }) {
    if (!exactAlarmGranted) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
    return preferAlarmClock
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.exactAllowWhileIdle;
  }

  static bool _isExactAlarmPermissionError(Object error) {
    if (error is PlatformException) {
      final code = error.code.toLowerCase();
      final msg = '${error.message ?? ''} ${error.details ?? ''}'.toLowerCase();
      if (code == 'exact_alarms_not_permitted' ||
          msg.contains('exact_alarms_not_permitted') ||
          msg.contains('exact alarm') ||
          msg.contains('schedule_exact_alarm')) {
        return true;
      }
    }
    final text = error.toString().toLowerCase();
    return text.contains('exact_alarms_not_permitted') ||
        text.contains('exact alarms are not permitted');
  }

  Future<bool> scheduleAllReminders(
    List<Medicine> medicines,
    List<Transfusion> transfusions,
    AppSettings settings,
  ) async {
    if (_scheduleInProgress) {
      // Do not let a save/delete join a plan built from older data. Wait for
      // the active transaction, then rebuild from this caller's snapshot.
      _log(NotificationLogLevel.warning, 'SCHEDULE', 'Queueing fresh rebuild');
      final active = _scheduleCompleter?.future ?? Future.value(false);
      await active;
      return scheduleAllReminders(medicines, transfusions, settings);
    }

    _scheduleInProgress = true;
    final completer = Completer<bool>();
    _scheduleCompleter = completer;

    try {
      await ensureInitialized();
      if (!settings.notificationsEnabled) {
        await cancelAll();
        completer.complete(true);
        return true;
      }

      final status = await getPermissionStatus();
      if (!status.isNotificationGranted) {
        _lastFailureReason =
            'Notifications are off. Allow notifications for ThalCare+ in system settings';
        _log(NotificationLogLevel.warning, 'SCHEDULE', _lastFailureReason!);
        completer.complete(false);
        return false;
      }

      final anchorNow = tz.TZDateTime.now(tz.local);
      final plans = buildPreScheduledReminderPlans(
        medicines,
        transfusions,
        settings,
        now: anchorNow,
      );
      _debugReminderPlanMetrics(plans);
      final logicalIds = _logicalReminderIds(
        medicines,
        transfusions,
        settings,
        plans: plans,
      );
      final scheduledIds = <int>{};
      final medicineOwnership = <String, Set<int>>{};
      var failCount = 0;
      var usedInexactFallback = !status.isExactAlarmGranted;
      final refreshed = await _runRefreshTransaction(
        logicalIds: logicalIds,
        readPendingIds: _readPendingIdsForCollisionCheck,
        cancelExisting: _cancelPreviousOwnedIds,
        scheduleReplacement: () async {
          for (final plan in plans) {
            final outcome = await _scheduleSingle(
              plan,
              settings.reminderSound,
              exactAlarmGranted: status.isExactAlarmGranted,
            );
            if (outcome.scheduled) {
              if (outcome.usedInexactFallback) {
                usedInexactFallback = true;
              }
              scheduledIds.add(plan.id);
              final medId = _extractMedicineIdFromPayload(plan.payload);
              if (medId != null) {
                medicineOwnership
                    .putIfAbsent(medId, () => <int>{})
                    .add(plan.id);
              }
            } else {
              failCount++;
            }
          }
        },
        persistOwnership: () async {
          await _saveOwnedIds(scheduledIds.toList());
          await _saveMedicineOwnershipMap(
            medicineOwnership.map((k, v) => MapEntry(k, v.toList())),
          );
          await _prefs.setBool(_remindersActiveMirrorKey, true);
          await _prefs.setString(
            _lastScheduleTimeKey,
            DateTime.now().toIso8601String(),
          );
        },
      );
      if (!refreshed) {
        _lastFailureReason =
            'Reminder ID conflict detected; existing reminders were preserved';
        completer.complete(false);
        return false;
      }

      final verified =
          failCount == 0 &&
          await _verifyAndRescheduleInternal(
            medicines,
            transfusions,
            settings,
            now: anchorNow,
          );
      if (!verified) {
        _lastFailureReason ??= 'Some reminders could not be scheduled';
      } else if (usedInexactFallback || !status.isExactAlarmGranted) {
        _lastFailureReason = _exactAlarmApproximateMessage;
      } else {
        _lastFailureReason = null;
      }
      completer.complete(verified);
      return verified;
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Reminder scheduling',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      if (!completer.isCompleted) completer.complete(false);
      return false;
    } finally {
      _scheduleInProgress = false;
      if (identical(_scheduleCompleter, completer)) {
        _scheduleCompleter = null;
      }
    }
  }

  void _debugReminderPlanMetrics(List<ReminderPlan> plans) {
    if (!kDebugMode) return;
    final seen = <int>{};
    final duplicates = <int>{};
    for (final plan in plans) {
      if (!seen.add(plan.id)) duplicates.add(plan.id);
    }
    _log(
      duplicates.isEmpty
          ? NotificationLogLevel.debug
          : NotificationLogLevel.warning,
      'SCHEDULE',
      'plans=${plans.length}, unique=${seen.length}, duplicates=${duplicates.length}',
    );
  }

  Future<({bool scheduled, bool usedInexactFallback})> _zonedScheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails details,
    required bool exactAlarmGranted,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) async {
    final primaryMode = resolveScheduleMode(
      exactAlarmGranted: exactAlarmGranted,
    );
    try {
      await _plugin
          .zonedSchedule(
            id: id,
            title: title,
            body: body,
            scheduledDate: scheduledDate,
            notificationDetails: details,
            androidScheduleMode: primaryMode,
            matchDateTimeComponents: matchDateTimeComponents,
            payload: payload,
          )
          .timeout(_operationTimeout);
      return (
        scheduled: true,
        usedInexactFallback:
            primaryMode == AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (firstError) {
      if (primaryMode == AndroidScheduleMode.inexactAllowWhileIdle) {
        rethrow;
      }
      if (!_isExactAlarmPermissionError(firstError) &&
          primaryMode == AndroidScheduleMode.alarmClock) {
        try {
          await _plugin
              .zonedSchedule(
                id: id,
                title: title,
                body: body,
                scheduledDate: scheduledDate,
                notificationDetails: details,
                androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
                matchDateTimeComponents: matchDateTimeComponents,
                payload: payload,
              )
              .timeout(_operationTimeout);
          return (scheduled: true, usedInexactFallback: false);
        } catch (secondError) {
          if (!_isExactAlarmPermissionError(secondError)) {
            rethrow;
          }
        }
      }
      // Fall back to Doze-aware inexact alarms instead of dropping all reminders.
      await _plugin
          .zonedSchedule(
            id: id,
            title: title,
            body: body,
            scheduledDate: scheduledDate,
            notificationDetails: details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: matchDateTimeComponents,
            payload: payload,
          )
          .timeout(_operationTimeout);
      return (scheduled: true, usedInexactFallback: true);
    }
  }

  Future<({bool scheduled, bool usedInexactFallback})> _scheduleSingle(
    ReminderPlan plan,
    bool sound, {
    required bool exactAlarmGranted,
  }) async {
    try {
      await ensureInitialized();
      return await _zonedScheduleWithFallback(
        id: plan.id,
        title: plan.title,
        body: plan.body,
        scheduledDate: plan.scheduledDate,
        details: _details(sound, payload: plan.payload),
        exactAlarmGranted: exactAlarmGranted,
        matchDateTimeComponents: plan.matchDateTimeComponents,
        payload: plan.payload,
      );
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Reminder scheduling',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return (scheduled: false, usedInexactFallback: false);
    }
  }

  @visibleForTesting
  NotificationDetails buildNotificationDetailsForTesting({
    required bool sound,
    String? payload,
  }) => _details(sound, payload: payload);

  NotificationDetails _details(bool sound, {String? payload}) {
    final medicineActions = payload?.startsWith('medicine|') == true
        ? const [
            AndroidNotificationAction(
              notificationActionTaken,
              'Taken',
              showsUserInterface: false,
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              notificationActionSkipped,
              'Skip',
              showsUserInterface: false,
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              notificationActionSnoozed,
              'Snooze',
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ]
        : const <AndroidNotificationAction>[];
    return NotificationDetails(
      android: AndroidNotificationDetails(
        reminderChannelId,
        'Medicine Reminders',
        channelDescription: 'Critical medicine dosage alerts',
        importance: Importance.max,
        priority: Priority.max,
        visibility: NotificationVisibility.public,
        playSound: sound,
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
        icon: _notificationIcon,
        ticker: 'ThalCare+ medicine reminder',
        actions: medicineActions,
      ),
    );
  }

  Future<bool> scheduleSnoozedMedicine(
    Medicine medicine,
    String time,
    DateTime scheduledAt,
    bool sound, {
    String? doseDate,
  }) async {
    try {
      await ensureInitialized();
      final scheduled = tz.TZDateTime.from(scheduledAt, tz.local);
      // Preserve the logical dose day (the day the reminder originally fired)
      // rather than the snooze-fire time. A snooze that crosses midnight would
      // otherwise stamp the next calendar day into the payload, causing the
      // Taken/Skip action to log the dose against the wrong day.
      final payloadDate = doseDate ?? isoDate(scheduledAt);
      final payload = _medicinePayload(
        medicine.id,
        time,
        scheduledDate: payloadDate,
      );
      final snoozeId = stableReminderId(medicine.id, 'snooze-$time');
      final storage = _storage;
      if (storage == null) {
        _lastFailureReason =
            'Reminder ID conflict detected; the snoozed reminder was not scheduled';
        _log(NotificationLogLevel.warning, 'COLLISION', 'Snooze blocked');
        return false;
      }
      final exactGranted = await _checkExactAlarmPermission();
      final logicalIds = _logicalReminderIds(
        storage.getMedicines(),
        storage.getTransfusions(),
        storage.getSettings(),
      )..['${medicine.id}|snooze-$time'] = snoozeId;
      final pending = await _plugin.pendingNotificationRequests();
      return _runSnoozeTransaction(
        snoozeId: snoozeId,
        payload: payload,
        logicalIds: logicalIds,
        ownedIds: _loadOwnedIds().toSet(),
        medicineOwnedIds: (_loadMedicineOwnershipMap()[medicine.id] ?? [])
            .toSet(),
        pending: pending
            .map(
              (item) => (id: item.id, title: item.title, payload: item.payload),
            )
            .toList(),
        schedule: () async {
          await _zonedScheduleWithFallback(
            id: snoozeId,
            title: 'Gentle medicine reminder',
            body: _medicineReminderBody(medicine, time),
            scheduledDate: scheduled,
            details: _details(sound, payload: payload),
            exactAlarmGranted: exactGranted,
            payload: payload,
          );
        },
        persistOwnership: () async {
          final ids = _loadOwnedIds().toSet()..add(snoozeId);
          await _saveOwnedIds(ids.toList());
          final map = _loadMedicineOwnershipMap();
          final medIds = (map[medicine.id] ?? <int>[]).toSet()..add(snoozeId);
          map[medicine.id] = medIds.toList();
          await _saveMedicineOwnershipMap(map);
        },
      );
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Snoozing reminder',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return false;
    }
  }

  Future<void> _handleNotificationResponse(NotificationResponse details) async {
    final storage = _storage;
    if (storage == null) return;
    await applyNotificationAction(details, storage, this);
  }

  static Future<void> handleBackgroundResponse(
    NotificationResponse details,
  ) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      initializeTimezone();
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      await storage.initialize();
      final service = NotificationService(prefs, storage: storage);
      await service.ensureInitialized();
      await applyNotificationAction(details, storage, service);
      final settings = storage.getSettings();
      if (settings.notificationsEnabled) {
        try {
          await service
              .verifyAndRescheduleIfNeeded(
                storage.getMedicines(),
                storage.getTransfusions(),
                settings,
              )
              .timeout(const Duration(seconds: 4));
        } catch (_) {}
      }
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.reminderActionFailure, e);
    }
  }

  @visibleForTesting
  static Future<void> applyNotificationAction(
    NotificationResponse details,
    StorageService storage,
    NotificationService service, {
    DateTime? now,
  }) async {
    final actionTime = now ?? DateTime.now();
    final payload = details.payload ?? '';
    if (!payload.startsWith('medicine|')) return;
    final parts = payload.split('|');
    if (parts.length < 3) return;
    final medicineId = parts[1];
    final time = parts[2];
    // The 4th payload part is the dose date. Recurring reminders are scheduled
    // with an empty date (a fixed date would go stale after the first OS
    // repeat), and snooze notifications carry the original dose day. Resolve
    // the logical dose day from the reminder time + action time so a dose that
    // fires just before midnight and is actioned after midnight is logged to
    // the correct day.
    final payloadDate = (parts.length >= 4 && parts[3].isNotEmpty)
        ? parts[3]
        : null;
    final doseDate = resolveDoseDate(time, payloadDate, actionTime);
    final key = '$medicineId|$time';
    final medicine = storage
        .getMedicines()
        .where((m) => m.id == medicineId)
        .firstOrNull;
    // A displayed notification can outlive a delete/disable. Never let an
    // action mutate dose state, stock, or create a snooze for stale medicine.
    if (medicine == null || !medicine.enabled) {
      await service.cancelMedicineReminders(medicineId);
      return;
    }
    // Merge against the status for the logical dose day, not "today". Using
    // getDoseStatusToday() here would drop the prior day's slots after the
    // calendar rolled over and then overwrite that day's history with a sparse
    // slot set.
    final current = storage.getDoseStatusForDate(doseDate);
    final takenSlots = {...current.takenSlots};
    final skippedSlots = {...current.skippedSlots};
    final snoozedSlots = Map<String, String>.from(current.snoozedSlots);

    switch (details.actionId) {
      case notificationActionTaken:
        takenSlots.add(key);
        skippedSlots.remove(key);
        snoozedSlots.remove(key);
        await _decrementStoredStock(storage, medicineId);
        break;
      case notificationActionSkipped:
        takenSlots.remove(key);
        skippedSlots.add(key);
        snoozedSlots.remove(key);
        break;
      case notificationActionSnoozed:
        takenSlots.remove(key);
        skippedSlots.remove(key);
        final snoozedUntil = actionTime.add(const Duration(minutes: 15));
        snoozedSlots[key] = snoozedUntil.toIso8601String();
        await service.scheduleSnoozedMedicine(
          medicine,
          time,
          snoozedUntil,
          true,
          doseDate: doseDate,
        );
        break;
      default:
        return;
    }

    await storage.saveDoseStatusForDate(
      DailyDoseStatus(
        date: doseDate,
        takenSlots: takenSlots,
        skippedSlots: skippedSlots,
        snoozedSlots: snoozedSlots,
      ),
    );
  }

  static Future<void> _decrementStoredStock(
    StorageService storage,
    String medicineId,
  ) async {
    final stocks = storage.getMedicineStocks();
    final index = stocks.indexWhere((e) => e.medicineId == medicineId);
    if (index == -1 || stocks[index].quantity <= 0) return;
    stocks[index] = stocks[index].copyWith(
      quantity: stocks[index].quantity - 1,
      updatedAt: DateTime.now(),
    );
    await storage.saveMedicineStocks(stocks);
  }

  Future<void> cancelAll() async {
    await ensureInitialized();
    _log(NotificationLogLevel.info, 'CANCEL', 'Cancelling app reminders');
    final ids = _loadOwnedIds();
    if (ids.isEmpty) {
      await _plugin.cancelAll();
    } else {
      for (final id in ids) {
        try {
          await _plugin
              .cancel(id: id)
              .timeout(const Duration(milliseconds: 500));
        } catch (_) {}
      }
    }
    await _saveOwnedIds([]);
    await _saveMedicineOwnershipMap({});
    await _prefs.setBool(_remindersActiveMirrorKey, false);
  }

  /// Cancellation is permission-free and must run for deleted/disabled meds.
  /// This method is resilient: if plugin initialisation fails (e.g. in unit
  /// tests or when the OS refuses the channel), we still clean up persisted
  /// ownership records so the medicine is no longer tracked.
  Future<void> cancelMedicineReminders(String medicineId) async {
    // Load ownership and pending lists before touching the plugin; prefs are
    // always available even when the notification plugin is not initialised.
    final owned = _loadOwnedIds().toSet();
    final ownershipMap = _loadMedicineOwnershipMap();
    final persistedIds = (ownershipMap[medicineId] ?? <int>[]).toSet();

    // Try to query and cancel via the plugin, but never let plugin errors
    // prevent the persisted ownership map from being cleaned up.
    Set<int> pendingMatchingIds = {};
    try {
      await ensureInitialized();
      final pending = await getPendingNotifications();
      pendingMatchingIds = pending
          .where(
            (item) => item.payload?.startsWith('medicine|$medicineId|') == true,
          )
          .map((item) => item.id)
          .toSet();
    } catch (e) {
      _log(
        NotificationLogLevel.warning,
        'CANCEL',
        'Plugin unavailable; using persisted reminder IDs',
      );
    }

    final targetIds = {...persistedIds, ...pendingMatchingIds};

    for (final id in targetIds) {
      try {
        await _plugin.cancel(id: id).timeout(const Duration(milliseconds: 500));
      } catch (_) {}
    }
    owned.removeAll(targetIds);
    await _saveOwnedIds(owned.toList());

    ownershipMap.remove(medicineId);
    await _saveMedicineOwnershipMap(ownershipMap);
  }

  Future<void> _cancelPreviousOwnedIds() async {
    final ids = _loadOwnedIds();
    for (final id in ids) {
      try {
        await _plugin.cancel(id: id).timeout(const Duration(milliseconds: 500));
      } catch (_) {}
    }
  }

  Future<Set<int>> _readPendingIdsForCollisionCheck() async {
    await ensureInitialized();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.map((item) => item.id).toSet();
  }

  Future<bool> _runRefreshTransaction({
    required Map<String, int> logicalIds,
    required Future<Set<int>> Function() readPendingIds,
    required Future<void> Function() cancelExisting,
    required Future<void> Function() scheduleReplacement,
    required Future<void> Function() persistOwnership,
  }) async {
    final conflictingIds = _duplicateReminderIds(logicalIds);
    if (conflictingIds.isNotEmpty) {
      final ownedIds = _loadOwnedIds().toSet();
      Set<int>? pendingIds;
      try {
        pendingIds = await readPendingIds();
      } catch (error) {
        logSafeFailure(SafeDiagnosticEvent.notificationFailure, error);
      }
      final ownedConflict = conflictingIds.any(ownedIds.contains);
      final pendingConflict = pendingIds == null
          ? true
          : conflictingIds.any(pendingIds.contains);
      _log(
        NotificationLogLevel.warning,
        'COLLISION',
        'Refresh blocked; owned=$ownedConflict pending=$pendingConflict',
      );
      return false;
    }

    await cancelExisting();
    await scheduleReplacement();
    await persistOwnership();
    return true;
  }

  @visibleForTesting
  Future<bool> runRefreshTransactionForTesting({
    required Map<String, int> logicalIds,
    required Future<Set<int>> Function() readPendingIds,
    required Future<void> Function() cancelExisting,
    required Future<void> Function() scheduleReplacement,
    required Future<void> Function() persistOwnership,
  }) => _runRefreshTransaction(
    logicalIds: logicalIds,
    readPendingIds: readPendingIds,
    cancelExisting: cancelExisting,
    scheduleReplacement: scheduleReplacement,
    persistOwnership: persistOwnership,
  );

  Future<bool> _runSnoozeTransaction({
    required int snoozeId,
    required String payload,
    required Map<String, int> logicalIds,
    required Set<int> ownedIds,
    required Set<int> medicineOwnedIds,
    required List<({int id, String? title, String? payload})> pending,
    required Future<void> Function() schedule,
    required Future<void> Function() persistOwnership,
  }) async {
    final conflict = _duplicateReminderIds(logicalIds).contains(snoozeId);
    final existing = pending.where((item) => item.id == snoozeId).toList();
    final owned = ownedIds.contains(snoozeId);
    final sameExistingSnooze =
        existing.length == 1 &&
        existing.single.title == 'Gentle medicine reminder' &&
        _sameMedicineDosePayload(existing.single.payload, payload);
    final occupiedButUnverified =
        (owned || existing.isNotEmpty) &&
        (!sameExistingSnooze ||
            (owned && !medicineOwnedIds.contains(snoozeId)));
    if (conflict || occupiedButUnverified) {
      _log(NotificationLogLevel.warning, 'COLLISION', 'Snooze blocked');
      return false;
    }

    await schedule();
    await persistOwnership();
    return true;
  }

  @visibleForTesting
  Future<bool> runSnoozeTransactionForTesting({
    required int snoozeId,
    required String payload,
    required Map<String, int> logicalIds,
    required Set<int> ownedIds,
    required Set<int> medicineOwnedIds,
    required List<({int id, String? title, String? payload})> pending,
    required Future<void> Function() schedule,
    required Future<void> Function() persistOwnership,
  }) => _runSnoozeTransaction(
    snoozeId: snoozeId,
    payload: payload,
    logicalIds: logicalIds,
    ownedIds: ownedIds,
    medicineOwnedIds: medicineOwnedIds,
    pending: pending,
    schedule: schedule,
    persistOwnership: persistOwnership,
  );

  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    try {
      await ensureInitialized();
      return await _plugin.pendingNotificationRequests();
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Reading pending reminders',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return [];
    }
  }

  Future<bool> verifyAndRescheduleIfNeeded(
    List<Medicine> medicines,
    List<Transfusion> transfusions,
    AppSettings settings,
  ) => _verifyAndRescheduleInternal(medicines, transfusions, settings);

  Future<bool> _verifyAndRescheduleInternal(
    List<Medicine> medicines,
    List<Transfusion> transfusions,
    AppSettings settings, {
    tz.TZDateTime? now,
  }) async {
    try {
      if (!settings.notificationsEnabled) return true;
      final status = await getPermissionStatus();
      if (!status.isNotificationGranted) {
        _lastFailureReason =
            'Notifications are off. Reminder schedules cannot be restored';
        return false;
      }

      final anchorNow = now ?? tz.TZDateTime.now(tz.local);
      final expectedPlans = buildPreScheduledReminderPlans(
        medicines,
        transfusions,
        settings,
        now: anchorNow,
      );
      if (expectedPlans.isEmpty) return true;
      var pending = await getPendingNotifications();
      var pendingIds = pending.map((p) => p.id).toSet();
      var missing = expectedPlans
          .where((p) => !pendingIds.contains(p.id))
          .toList();
      if (missing.isEmpty) {
        _lastFailureReason = status.isExactAlarmGranted
            ? null
            : _exactAlarmApproximateMessage;
        _log(
          NotificationLogLevel.info,
          'VERIFY',
          'All ${expectedPlans.length} reminders are pending',
        );
        return true;
      }

      _log(NotificationLogLevel.warning, 'VERIFY', 'Missing ${missing.length}');
      var usedInexactFallback = !status.isExactAlarmGranted;
      for (final plan in missing) {
        final outcome = await _scheduleSingle(
          plan,
          settings.reminderSound,
          exactAlarmGranted: status.isExactAlarmGranted,
        );
        if (outcome.usedInexactFallback) {
          usedInexactFallback = true;
        }
      }

      pending = await getPendingNotifications();
      pendingIds = pending.map((p) => p.id).toSet();
      missing = expectedPlans.where((p) => !pendingIds.contains(p.id)).toList();
      if (missing.isEmpty) {
        final preservedSnoozes = _loadOwnedIds().where(pendingIds.contains);
        await _saveOwnedIds(
          {...expectedPlans.map((p) => p.id), ...preservedSnoozes}.toList(),
        );
        await _prefs.setBool(_remindersActiveMirrorKey, true);
        _lastFailureReason = (usedInexactFallback || !status.isExactAlarmGranted)
            ? _exactAlarmApproximateMessage
            : null;
        return true;
      }

      _lastFailureReason =
          'Missing ${missing.length} reminder(s) after scheduling. Check alarm and battery settings';
      return false;
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Reminder verification',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return false;
    }
  }

  Future<bool> restoreAllNotifications(
    List<Medicine> medicines,
    List<Transfusion> transfusions,
    AppSettings settings,
  ) async {
    _log(NotificationLogLevel.info, 'RESTORE', 'Restoring notifications');
    await ensureInitialized();
    if (!settings.notificationsEnabled) {
      await cancelAll();
      return true;
    }
    return scheduleAllReminders(medicines, transfusions, settings);
  }

  Future<TestNotificationResult> sendTestNotification({
    bool sound = true,
  }) async {
    try {
      await ensureInitialized();
      var notificationsEnabled = await _checkNotificationPermission();
      if (!notificationsEnabled) {
        await _requestNotificationPermission();
        notificationsEnabled = await _checkNotificationPermission();
      }
      if (!notificationsEnabled) {
        await _cachePermissionStatus(
          NotificationPermissionStatus(
            notification: PermissionStatus.denied,
            exactAlarm: await _checkExactAlarmPermission(),
            batteryOptimizationIgnored:
                await _checkBatteryOptimizationIgnored(),
          ),
        );
        return const TestNotificationResult.notificationsDisabled();
      }

      final channel = await _getReminderChannelStatus();
      if (channel.blocked) return const TestNotificationResult.channelBlocked();
      if (!channel.exists || !channel.healthy) {
        await recreateChannels();
      }

      await _plugin
          .show(
            id: Random().nextInt(1000) + 9000,
            title: 'ThalCare+ Test',
            body: 'Medicine reminders are working!',
            notificationDetails: _details(sound),
          )
          .timeout(_operationTimeout);
      await _cachePermissionStatus(
        NotificationPermissionStatus(
          notification: PermissionStatus.granted,
          exactAlarm: await _checkExactAlarmPermission(),
          batteryOptimizationIgnored: await _checkBatteryOptimizationIgnored(),
        ),
      );
      _lastFailureReason = null;
      return const TestNotificationResult.sent();
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Test notification',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return TestNotificationResult.pluginError(_lastFailureReason!);
    }
  }

  Future<NotificationDiagnostics> collectDiagnostics() async {
    try {
      await ensureInitialized();
    } catch (_) {}
    final status = await getPermissionStatus();
    final channel = await _getReminderChannelStatus();
    final pending = await getPendingNotifications();
    return NotificationDiagnostics(
      initialized: _initialized,
      timezoneInitialized: _timezoneInitialized,
      notificationGranted: status.notification.isGranted,
      exactAlarmGranted: status.exactAlarm,
      batteryOptimizationIgnored: status.batteryOptimizationIgnored,
      channelExists: channel.exists,
      channelBlocked: channel.blocked,
      channelHealthy: channel.healthy,
      iconConfigured: true,
      pendingCount: pending.length,
      ownedIds: _loadOwnedIds(),
      lastScheduleTime: getLastScheduleTime(),
      lastFailureReason: _lastFailureReason,
    );
  }

  Future<RepairReminderResult> repairReminderSystem(
    List<Medicine> medicines,
    List<Transfusion> transfusions,
    AppSettings settings,
  ) async {
    try {
      _log(NotificationLogLevel.info, 'REPAIR', 'Repair started');
      await ensureInitialized(force: true);
      await recreateChannels();
      await clearPermissionCache();
      final permissions = await getPermissionStatus();
      if (!permissions.isNotificationGranted) {
        final diagnostics = await collectDiagnostics();
        return RepairReminderResult(
          repaired: false,
          message:
              'Notifications are off. Allow notifications for ThalCare+ in system settings',
          diagnostics: diagnostics,
        );
      }
      await _cancelPreviousOwnedIds();
      await _saveOwnedIds([]);
      final restored = await restoreAllNotifications(
        medicines,
        transfusions,
        settings,
      );
      final verified =
          restored &&
          await verifyAndRescheduleIfNeeded(medicines, transfusions, settings);
      final diagnostics = await collectDiagnostics();
      final exactGranted = permissions.exactAlarm;
      final batteryIgnored = permissions.batteryOptimizationIgnored;
      final message = !verified
          ? diagnostics.bestFailureMessage
          : !exactGranted
          ? _exactAlarmApproximateMessage
          : batteryIgnored == false
          ? 'Reminders repaired. Disable battery optimization so alarms fire reliably when closed'
          : 'Reminder system repaired successfully';
      return RepairReminderResult(
        repaired: verified && exactGranted,
        message: message,
        diagnostics: diagnostics,
      );
    } catch (e) {
      _lastFailureReason = safeNotificationFailureMessage(
        e,
        operation: 'Reminder repair',
      );
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      final diagnostics = await collectDiagnostics();
      return RepairReminderResult(
        repaired: false,
        message: diagnostics.bestFailureMessage,
        diagnostics: diagnostics,
      );
    }
  }

  Future<ChannelStatus> _getReminderChannelStatus() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const ChannelStatus(exists: true, blocked: false, healthy: true);
    }
    try {
      final channels = await _androidPlugin?.getNotificationChannels();
      AndroidNotificationChannel? channel;
      for (final item in channels ?? const <AndroidNotificationChannel>[]) {
        if (item.id == reminderChannelId) {
          channel = item;
          break;
        }
      }
      if (channel == null) {
        return const ChannelStatus(
          exists: false,
          blocked: false,
          healthy: false,
        );
      }
      final blocked = channel.importance == Importance.none;
      final healthy =
          !blocked &&
          channel.importance.index >= Importance.high.index &&
          channel.playSound &&
          channel.enableVibration;
      return ChannelStatus(exists: true, blocked: blocked, healthy: healthy);
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.notificationFailure, e);
      return const ChannelStatus(exists: false, blocked: false, healthy: false);
    }
  }

  Future<bool> checkBatteryOptimizationStatus() async =>
      await _checkBatteryOptimizationIgnored() ?? false;

  List<int> _loadOwnedIds() {
    return _prefs
            .getStringList(_ownedIdsKey)
            ?.map((e) => int.tryParse(e) ?? -1)
            .where((e) => e != -1)
            .toList() ??
        [];
  }

  Future<void> _saveOwnedIds(List<int> ids) async {
    await _prefs.setStringList(
      _ownedIdsKey,
      ids.map((e) => e.toString()).toList(),
    );
  }

  Map<String, List<int>> _loadMedicineOwnershipMap() {
    final raw = _prefs.getString(_medicineOwnershipMapKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) {
          final list = (v is List)
              ? v
                    .map((e) => int.tryParse(e.toString()) ?? -1)
                    .where((e) => e != -1)
                    .toList()
              : <int>[];
          return MapEntry(k.toString(), list);
        });
      }
    } catch (_) {}
    return {};
  }

  Future<void> _saveMedicineOwnershipMap(Map<String, List<int>> map) async {
    await _prefs.setString(_medicineOwnershipMapKey, jsonEncode(map));
  }

  @visibleForTesting
  Map<String, List<int>> getPersistedMedicineOwnershipMap() =>
      _loadMedicineOwnershipMap();

  static String? _extractMedicineIdFromPayload(String? payload) {
    if (payload == null || !payload.startsWith('medicine|')) return null;
    final parts = payload.split('|');
    if (parts.length >= 2 && parts[1].isNotEmpty) {
      return parts[1];
    }
    return null;
  }

  DateTime? getLastScheduleTime() {
    final raw = _prefs.getString(_lastScheduleTimeKey);
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  Future<void> resetAllState() async {
    await Future.wait([
      cancelAll(),
      clearPermissionCache(),
      _prefs.remove(_onboardingCompletedKey),
      _prefs.remove(_notificationPromptedKey),
      _prefs.remove(_exactAlarmPromptedKey),
      _prefs.remove(_batteryOptimizationPromptedKey),
      _prefs.remove(_lastScheduleTimeKey),
      _prefs.remove(_medicineOwnershipMapKey),
      _prefs.remove(_remindersActiveMirrorKey),
    ]);
  }
}

class NotificationPermissionStatus {
  final PermissionStatus notification;
  final bool exactAlarm;
  final bool? batteryOptimizationIgnored;
  const NotificationPermissionStatus({
    required this.notification,
    required this.exactAlarm,
    this.batteryOptimizationIgnored,
  });
  bool get isFullyGranted => notification.isGranted && exactAlarm;
  bool get isNotificationGranted => notification.isGranted;
  bool get isExactAlarmGranted => exactAlarm;
}

class PermissionResult {
  final bool notificationGranted;
  final bool exactAlarmGranted;
  final bool wasDeferred;
  final bool? batteryOptimizationIgnored;
  final String message;
  const PermissionResult({
    required this.notificationGranted,
    required this.exactAlarmGranted,
    this.wasDeferred = false,
    this.batteryOptimizationIgnored,
    this.message = '',
  });
  const PermissionResult.deferred()
    : notificationGranted = false,
      exactAlarmGranted = false,
      wasDeferred = true,
      batteryOptimizationIgnored = null,
      message = 'Permission request already in progress';
  const PermissionResult.failed(this.message)
    : notificationGranted = false,
      exactAlarmGranted = false,
      wasDeferred = false,
      batteryOptimizationIgnored = null;
  bool get allGranted => notificationGranted && exactAlarmGranted;
}

class ChannelStatus {
  final bool exists;
  final bool blocked;
  final bool healthy;
  const ChannelStatus({
    required this.exists,
    required this.blocked,
    required this.healthy,
  });
}

class NotificationDiagnostics {
  final bool initialized;
  final bool timezoneInitialized;
  final bool notificationGranted;
  final bool exactAlarmGranted;
  final bool? batteryOptimizationIgnored;
  final bool channelExists;
  final bool channelBlocked;
  final bool channelHealthy;
  final bool iconConfigured;
  final int pendingCount;
  final List<int> ownedIds;
  final DateTime? lastScheduleTime;
  final String? lastFailureReason;

  const NotificationDiagnostics({
    required this.initialized,
    required this.timezoneInitialized,
    required this.notificationGranted,
    required this.exactAlarmGranted,
    required this.batteryOptimizationIgnored,
    required this.channelExists,
    required this.channelBlocked,
    required this.channelHealthy,
    required this.iconConfigured,
    required this.pendingCount,
    required this.ownedIds,
    required this.lastScheduleTime,
    required this.lastFailureReason,
  });

  bool get canSchedule =>
      initialized && notificationGranted && exactAlarmGranted && channelHealthy;

  String get bestFailureMessage {
    if (lastFailureReason != null && lastFailureReason!.isNotEmpty) {
      return lastFailureReason!;
    }
    if (!notificationGranted) {
      return 'Notifications are off. Allow notifications for ThalCare+ in system settings';
    }
    if (!exactAlarmGranted) {
      return 'Exact alarms are off. Allow Alarms & reminders for ThalCare+ in system settings';
    }
    if (channelBlocked) {
      return 'Medicine reminder channel is blocked. Enable it in notification settings';
    }
    if (!channelHealthy) {
      return 'Medicine reminder channel needs repair';
    }
    if (batteryOptimizationIgnored == false) {
      return 'Battery optimization may delay reminders on this device';
    }
    return 'Reminder system needs repair';
  }
}

class RepairReminderResult {
  final bool repaired;
  final String message;
  final NotificationDiagnostics diagnostics;
  const RepairReminderResult({
    required this.repaired,
    required this.message,
    required this.diagnostics,
  });
}

enum TestNotificationFailure {
  none,
  notificationsDisabled,
  channelBlocked,
  pluginError,
}

class TestNotificationResult {
  final bool sent;
  final TestNotificationFailure failure;
  final String message;

  const TestNotificationResult._({
    required this.sent,
    required this.failure,
    required this.message,
  });

  const TestNotificationResult.sent()
    : this._(
        sent: true,
        failure: TestNotificationFailure.none,
        message: 'Test notification sent',
      );

  const TestNotificationResult.notificationsDisabled()
    : this._(
        sent: false,
        failure: TestNotificationFailure.notificationsDisabled,
        message: 'Allow notifications for ThalCare+ in system settings',
      );

  const TestNotificationResult.channelBlocked()
    : this._(
        sent: false,
        failure: TestNotificationFailure.channelBlocked,
        message:
            'Medicine reminder channel is blocked. Enable it in notification settings',
      );

  TestNotificationResult.pluginError(String error)
    : this._(
        sent: false,
        failure: TestNotificationFailure.pluginError,
        message: error.isEmpty ? 'Test notification failed' : error,
      );

  bool get notificationsDisabled =>
      failure == TestNotificationFailure.notificationsDisabled;
  bool get channelBlocked => failure == TestNotificationFailure.channelBlocked;
  bool get pluginError => failure == TestNotificationFailure.pluginError;
}

class ReminderPlan {
  final int id;
  final String logicalKey;
  final String title;
  final String body;
  final tz.TZDateTime scheduledDate;
  final DateTimeComponents? matchDateTimeComponents;
  final String? payload;
  const ReminderPlan({
    required this.id,
    required this.logicalKey,
    required this.title,
    required this.body,
    required this.scheduledDate,
    this.matchDateTimeComponents,
    this.payload,
  });
}

Map<String, int> _logicalReminderIds(
  List<Medicine> medicines,
  List<Transfusion> transfusions,
  AppSettings settings, {
  List<ReminderPlan>? plans,
}) {
  final result = <String, int>{};
  for (final plan
      in plans ??
          buildPreScheduledReminderPlans(medicines, transfusions, settings)) {
    result[plan.logicalKey] = plan.id;
  }

  for (final medicine in medicines.where((item) => item.enabled)) {
    final candidateTimes =
        medicine.frequency == 'Custom Weekly' &&
            medicine.weeklySchedule.isNotEmpty
        ? medicine.weeklySchedule.map((slot) => canonicalTime(slot.time))
        : medicine.times.map(canonicalTime);
    for (final time in candidateTimes.toSet()) {
      if (!validReminderTimes([time]).contains(time)) continue;
      final key = '${medicine.id}|snooze-$time';
      result[key] = stableReminderId(medicine.id, 'snooze-$time');
    }
  }
  return result;
}

Set<int> _duplicateReminderIds(Map<String, int> logicalIds) {
  final keysById = <int, Set<String>>{};
  for (final entry in logicalIds.entries) {
    keysById.putIfAbsent(entry.value, () => <String>{}).add(entry.key);
  }
  return keysById.entries
      .where((entry) => entry.value.length > 1)
      .map((entry) => entry.key)
      .toSet();
}

bool _sameMedicineDosePayload(String? existing, String next) {
  if (existing == null) return false;
  final existingParts = existing.split('|');
  final nextParts = next.split('|');
  return existingParts.length >= 3 &&
      nextParts.length >= 3 &&
      existingParts[0] == 'medicine' &&
      nextParts[0] == 'medicine' &&
      existingParts[1] == nextParts[1] &&
      existingParts[2] == nextParts[2];
}

int stableReminderId(String medicineId, String time) {
  var hash = 0x1fffffff;
  final key = '$medicineId|$time';
  for (final unit in key.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash == 0 ? 1 : hash;
}

List<Medicine> schedulableMedicines(List<Medicine> medicines) {
  return medicines.where((m) => m.enabled).toList();
}

List<String> validReminderTimes(List<String> times) {
  return times.where((t) {
    final parts = t.split(':');
    if (parts.length != 2) return false;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return false;
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
  }).toList();
}

List<ReminderPlan> buildReminderPlans(
  List<Medicine> medicines,
  List<Transfusion> transfusions,
  AppSettings settings, {
  tz.TZDateTime? now,
}) {
  final plans = <ReminderPlan>[];
  final effectiveNow = now ?? tz.TZDateTime.now(tz.local);

  for (final med in medicines) {
    if (!med.enabled) continue;
    if (med.frequency == 'Custom Weekly' && med.weeklySchedule.isNotEmpty) {
      for (final slot in med.weeklySchedule) {
        final time = canonicalTime(slot.time);
        if (slot.weekday < DateTime.monday ||
            slot.weekday > DateTime.sunday ||
            !validReminderTimes([time]).contains(time)) {
          continue;
        }
        try {
          final parts = time.split(':');
          final hour = int.parse(parts[0]);
          final minute = int.parse(parts[1]);
          final scheduledDate = _nextWeeklyOccurrence(
            effectiveNow,
            slot.weekday,
            hour,
            minute,
          );
          plans.add(
            ReminderPlan(
              id: stableReminderId(med.id, 'weekly-${slot.weekday}-$time'),
              logicalKey: '${med.id}|weekly-${slot.weekday}-$time',
              title: _medicineReminderTitle(med, time),
              body: _medicineReminderBody(med, time),
              payload: _medicinePayload(med.id, time, scheduledDate: ''),
              scheduledDate: scheduledDate,
              matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            ),
          );
        } catch (e) {
          logSafeFailure(SafeDiagnosticEvent.reminderPlanValidationFailure, e);
        }
      }
      continue;
    }
    final normalizedTimes = med.times
        .map(canonicalTime)
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
    for (final time in normalizedTimes) {
      try {
        final parts = time.split(':');
        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);
        var scheduled = tz.TZDateTime(
          tz.local,
          effectiveNow.year,
          effectiveNow.month,
          effectiveNow.day,
          hour,
          minute,
        );
        scheduled =
            scheduled.isBefore(
              effectiveNow.add(NotificationService._minimumReminderLeadTime),
            )
            ? scheduled.add(const Duration(days: 1))
            : scheduled;
        plans.add(
          ReminderPlan(
            id: stableReminderId(med.id, time),
            logicalKey: '${med.id}|$time',
            title: _medicineReminderTitle(med, time),
            body: _medicineReminderBody(med, time),
            payload: _medicinePayload(med.id, time, scheduledDate: ''),
            scheduledDate: scheduled,
            matchDateTimeComponents: DateTimeComponents.time,
          ),
        );
      } catch (e) {
        logSafeFailure(SafeDiagnosticEvent.reminderPlanValidationFailure, e);
      }
    }
  }

  // A transfusion reminder represents the active schedule, never a
  // historical record. This prevents an imported or edited older entry with
  // a future nextDate from creating a stale alert.
  final latest = transfusions.firstOrNull;
  if (latest != null) {
    // A user-defined date remains the permanent primary source of truth.
    final nextDate =
        settings.userNextExpectedDate ??
        expectedTransfusionDate(latest, settings.transfusionThreshold);
    final alertDate = nextDate.subtract(
      Duration(days: settings.alertDaysBefore),
    );
    final transfusionPlans =
        <({String key, DateTime date, String title, String body})>[
          (
            key: 'alert',
            date: alertDate,
            title: 'রক্ত দেওয়ার সম্ভাব্য সময় এগিয়ে আসছে',
            body:
                'আগামী ' +
                formatBanglaNumber(settings.alertDaysBefore) +
                ' দিনের মধ্যে ট্রান্সফিউশন প্রয়োজন হতে পারে',
          ),
          (
            key: 'due',
            date: nextDate,
            title: 'আজ ট্রান্সফিউশনের সম্ভাব্য দিন',
            body:
                'শান্তভাবে প্রস্তুতি নিন এবং প্রয়োজন হলে চিকিৎসকের সঙ্গে যোগাযোগ করুন',
          ),
        ];
    for (final item in transfusionPlans) {
      final scheduled = tz.TZDateTime(
        tz.local,
        item.date.year,
        item.date.month,
        item.date.day,
        9,
      );
      if (scheduled.isAfter(effectiveNow)) {
        plans.add(
          ReminderPlan(
            id: stableReminderId(latest.id, 'transfusion-${item.key}'),
            logicalKey: '${latest.id}|transfusion-${item.key}',
            title: item.title,
            body: item.body,
            scheduledDate: scheduled,
          ),
        );
      }
    }
  }
  return plans;
}

/// Builds a rolling multi-day horizon of independent pre-scheduled one-shot
/// [ReminderPlan]s in [NotificationService.timeZoneName] (Asia/Dhaka) so alarms
/// survive app swipe-away, Doze, and reboot without relying on single-alarm OS
/// chain callbacks. Round-robin allocation guarantees every slot gets its
/// immediate upcoming occurrences before expanding further days/weeks, bounded
/// by [maxTotalPlans] to stay fast and safely below OEM alarm limits.
List<ReminderPlan> buildPreScheduledReminderPlans(
  List<Medicine> medicines,
  List<Transfusion> transfusions,
  AppSettings settings, {
  tz.TZDateTime? now,
  int dailyHorizonDays = NotificationService.defaultPreScheduleDays,
  int weeklyHorizonWeeks = NotificationService.defaultWeeklyPreScheduleWeeks,
  int maxTotalPlans = NotificationService.maxPreScheduledAlarms,
}) {
  final effectiveNow = now ?? tz.TZDateTime.now(tz.local);
  final plans = <ReminderPlan>[];

  final latest = transfusions.firstOrNull;
  final transfusionPlans = <ReminderPlan>[];
  if (latest != null) {
    final nextDate =
        settings.userNextExpectedDate ??
        expectedTransfusionDate(latest, settings.transfusionThreshold);
    final alertDate = nextDate.subtract(
      Duration(days: settings.alertDaysBefore),
    );
    final candidates =
        <({String key, DateTime date, String title, String body})>[
          (
            key: 'alert',
            date: alertDate,
            title: 'রক্ত দেওয়ার সম্ভাব্য সময় এগিয়ে আসছে',
            body:
                'আগামী ' +
                formatBanglaNumber(settings.alertDaysBefore) +
                ' দিনের মধ্যে ট্রান্সফিউশন প্রয়োজন হতে পারে',
          ),
          (
            key: 'due',
            date: nextDate,
            title: 'আজ ট্রান্সফিউশনের সম্ভাব্য দিন',
            body:
                'শান্তভাবে প্রস্তুতি নিন এবং প্রয়োজন হলে চিকিৎসকের সঙ্গে যোগাযোগ করুন',
          ),
        ];
    for (final item in candidates) {
      final scheduled = tz.TZDateTime(
        tz.local,
        item.date.year,
        item.date.month,
        item.date.day,
        9,
      );
      if (scheduled.isAfter(effectiveNow)) {
        transfusionPlans.add(
          ReminderPlan(
            id: stableReminderId(latest.id, 'transfusion-${item.key}'),
            logicalKey: '${latest.id}|transfusion-${item.key}',
            title: item.title,
            body: item.body,
            scheduledDate: scheduled,
          ),
        );
      }
    }
  }

  final medicineSlots = <({
    Medicine med,
    String time,
    int hour,
    int minute,
    int? weekday,
    tz.TZDateTime first,
  })>[];

  for (final med in medicines) {
    if (!med.enabled) continue;
    if (med.frequency == 'Custom Weekly' && med.weeklySchedule.isNotEmpty) {
      for (final slot in med.weeklySchedule) {
        final time = canonicalTime(slot.time);
        if (slot.weekday < DateTime.monday ||
            slot.weekday > DateTime.sunday ||
            !validReminderTimes([time]).contains(time)) {
          continue;
        }
        try {
          final parts = time.split(':');
          final hour = int.parse(parts[0]);
          final minute = int.parse(parts[1]);
          final first = _nextWeeklyOccurrence(
            effectiveNow,
            slot.weekday,
            hour,
            minute,
          );
          medicineSlots.add((
            med: med,
            time: time,
            hour: hour,
            minute: minute,
            weekday: slot.weekday,
            first: first,
          ));
        } catch (e) {
          logSafeFailure(SafeDiagnosticEvent.reminderPlanValidationFailure, e);
        }
      }
      continue;
    }

    final normalizedTimes = med.times
        .map(canonicalTime)
        .where((t) => t.isNotEmpty && validReminderTimes([t]).contains(t))
        .toSet()
        .toList();
    for (final time in normalizedTimes) {
      try {
        final parts = time.split(':');
        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);
        var first = tz.TZDateTime(
          tz.local,
          effectiveNow.year,
          effectiveNow.month,
          effectiveNow.day,
          hour,
          minute,
        );
        if (first.isBefore(
          effectiveNow.add(NotificationService._minimumReminderLeadTime),
        )) {
          first = tz.TZDateTime(
            tz.local,
            effectiveNow.year,
            effectiveNow.month,
            effectiveNow.day + 1,
            hour,
            minute,
          );
        }
        medicineSlots.add((
          med: med,
          time: time,
          hour: hour,
          minute: minute,
          weekday: null,
          first: first,
        ));
      } catch (e) {
        logSafeFailure(SafeDiagnosticEvent.reminderPlanValidationFailure, e);
      }
    }
  }

  final medicineBudget = max(0, maxTotalPlans - transfusionPlans.length);
  final maxRounds = max(dailyHorizonDays, weeklyHorizonWeeks);
  for (var round = 0; round < maxRounds && plans.length < medicineBudget; round++) {
    for (final slot in medicineSlots) {
      if (plans.length >= medicineBudget) break;
      final isWeekly = slot.weekday != null;
      if (isWeekly && round >= weeklyHorizonWeeks) continue;
      if (!isWeekly && round >= dailyHorizonDays) continue;

      final dayOffset = isWeekly ? round * 7 : round;
      final occurrence = tz.TZDateTime(
        tz.local,
        slot.first.year,
        slot.first.month,
        slot.first.day + dayOffset,
        slot.hour,
        slot.minute,
      );
      final dateKey = _planDateKey(occurrence);
      final keySuffix = isWeekly
          ? 'weekly-${slot.weekday}-${slot.time}|$dateKey'
          : '${slot.time}|$dateKey';
      plans.add(
        ReminderPlan(
          id: stableReminderId(slot.med.id, keySuffix),
          logicalKey: '${slot.med.id}|$keySuffix',
          title: _medicineReminderTitle(slot.med, slot.time),
          body: _medicineReminderBody(slot.med, slot.time),
          payload: _medicinePayload(slot.med.id, slot.time, scheduledDate: ''),
          scheduledDate: occurrence,
        ),
      );
    }
  }

  plans.addAll(transfusionPlans);
  return plans;
}

String _planDateKey(tz.TZDateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

tz.TZDateTime _nextWeeklyOccurrence(
  tz.TZDateTime now,
  int weekday,
  int hour,
  int minute,
) {
  var daysAhead = (weekday - now.weekday + 7) % 7;
  var scheduled = tz.TZDateTime(
    tz.local,
    now.year,
    now.month,
    now.day + daysAhead,
    hour,
    minute,
  );
  if (scheduled.isBefore(
    now.add(NotificationService._minimumReminderLeadTime),
  )) {
    scheduled = scheduled.add(const Duration(days: 7));
  }
  return scheduled;
}

String _medicinePayload(
  String medicineId,
  String time, {
  String? scheduledDate,
}) {
  final datePart = scheduledDate ?? isoDate(DateTime.now());
  return 'medicine|$medicineId|$time|$datePart';
}

/// Resolves the logical dose day for a medicine notification action.
///
/// Recurring reminders (daily/weekly) repeat via the OS using
/// [DateTimeComponents], so a calendar date baked into the payload goes stale
/// after the first fire. Snooze notifications carry the original dose day. To
/// cover both cases reliably, the dose day is derived from the reminder's time
/// of day against the action time:
///
/// * If the action happens at/after today's slot (within a small grace for
///   exact-alarms that may fire a few seconds early), the dose belongs to
///   today.
/// * If the action happens before today's slot, this fire belongs to
///   yesterday's slot — e.g. a 23:50 reminder snoozed to 00:05 and actioned
///   then.
///
/// [payloadDate] (when present) is trusted only if it equals today or
/// yesterday. Snooze payloads carry the original dose day and are authoritative
/// for recent actions; a date older than yesterday (e.g. a stale recurring
/// payload scheduled before this fix) is ignored in favour of the heuristic so
/// doses are never logged to a long-past day. When [time] cannot be parsed,
/// [payloadDate] ?? today is returned, preserving 3-part legacy payloads.
@visibleForTesting
String resolveDoseDate(String time, String? payloadDate, DateTime now) {
  final today = isoDate(now);
  final yesterday = isoDate(now.subtract(const Duration(days: 1)));
  final parts = time.split(':');
  if (parts.length != 2) return payloadDate ?? today;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return payloadDate ?? today;

  // Snooze notifications carry the exact original dose day. Trust it for
  // recent actions so a snooze delayed past the next-day slot is still logged
  // to the correct day, not the heuristic's "yesterday".
  if (payloadDate == today || payloadDate == yesterday) {
    return payloadDate!;
  }

  const graceMinutes = 1;
  final nowMinutes = now.hour * 60 + now.minute;
  final slotMinutes = hour * 60 + minute;
  if (nowMinutes + graceMinutes >= slotMinutes) {
    return today;
  }
  return yesterday;
}

String _medicineReminderTitle(Medicine med, String time) =>
    '${formatReminderMoment(time)} ${med.name} রিমাইন্ডার';

String _medicineReminderBody(Medicine med, String time) {
  final dosage = med.dosage.trim().isEmpty ? '' : ' (${med.dosage.trim()})';
  return '${formatReminderMoment(time)} ${med.name}$dosage খাওয়ার সময় হয়েছে';
}
