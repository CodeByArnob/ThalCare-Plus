import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../services/notification_service.dart';
import '../services/safe_diagnostics.dart';
import '../services/pdf_report_service.dart';
import '../services/storage_service.dart';
import '../services/background_task_queue.dart';
import '../services/care_intelligence_engine.dart';
import '../services/medical_contact_suggestion_service.dart';
import '../utils/time_format.dart';
import '../utils/medicine_schedule.dart';
import '../../shared/models/app_models.dart';

/// Provider for medicine, transfusion, and notification state management.
/// Handles all data operations and ensures notification state stays in sync
/// with actual system permissions.

/// Disposition the UI should use after a transfusion is saved.
enum ScheduleAfterTransfusionDisposition {
  /// No standing user schedule — the sheet should not be shown.
  none,

  /// A standing user schedule exists — show the keep/reset sheet.
  prompt,
}

class MedicineProvider extends ChangeNotifier {
  MedicineProvider({
    required StorageService storage,
    required NotificationService notifications,
    Duration notificationTimeout = const Duration(seconds: 15),
  }) : _storage = storage,
       _notifications = notifications,
       _notificationTimeout = notificationTimeout;

  final StorageService _storage;
  final NotificationService _notifications;
  final Duration _notificationTimeout;
  final CareIntelligenceEngine _intelligenceEngine =
      const CareIntelligenceEngine();
  final MedicalContactSuggestionService _contactSuggestions =
      MedicalContactSuggestionService();
  final _uuid = const Uuid();

  bool isLoading = true;
  bool isMutating = false;
  String? backupImportError;
  NotificationPermissionStatus? permissionStatus;
  NotificationDiagnostics? notificationDiagnostics;

  List<Medicine> medicines = [];
  List<Transfusion> transfusions = [];
  List<LabReport> labs = [];
  List<SymptomEntry> symptoms = [];
  List<HospitalVisit> hospitalVisits = [];
  List<MedicineStock> medicineStocks = [];
  List<DoseHistoryEntry> doseHistory = [];
  List<PatientProfile> patientProfiles = [];
  List<BloodDonor> bloodDonors = [];
  List<GrowthRecord> growthRecords = [];
  List<MedicalContactHistory> medicalContactHistory = [];
  AppSettings settings = const AppSettings();
  BabyAgeProfile? baby;
  TakenToday taken = TakenToday.emptyToday();
  DailyDoseStatus doseStatus = DailyDoseStatus.emptyToday();
  Map<String, MedicineStock> _stockByMedicineId = const {};
  DashboardSummary? _dashboardSummaryCache;
  int? _dashboardSummaryMinuteKey;
  CareIntelligenceSnapshot? _intelligenceCache;
  int? _intelligenceMinuteKey;
  String? _intelligencePatientKey;

  @override
  void notifyListeners() {
    _dashboardSummaryCache = null;
    _dashboardSummaryMinuteKey = null;
    _intelligenceCache = null;
    _intelligenceMinuteKey = null;
    _intelligencePatientKey = null;
    super.notifyListeners();
  }

  /// Load all data from storage and sync permission state
  Future<void> load() async {
    if (isLoading && medicines.isNotEmpty) return;
    isLoading = true;
    permissionStatus = _notifications.getCachedPermissionStatus();
    notifyListeners();
    try {
      final snapshot = await _storage.loadSnapshot();
      settings = snapshot.settings;
      medicines = snapshot.medicines;
      transfusions = snapshot.transfusions;
      labs = snapshot.labs;
      symptoms = snapshot.symptoms;
      hospitalVisits = snapshot.hospitalVisits;
      medicineStocks = snapshot.medicineStocks;
      doseHistory = snapshot.doseHistory;
      _rebuildIndexes();
      patientProfiles = snapshot.patientProfiles;
      await _ensurePatientIdsPersisted();
      bloodDonors = snapshot.bloodDonors;
      growthRecords = snapshot.growthRecords;
      medicalContactHistory = snapshot.medicalContactHistory;
      baby = snapshot.baby;
      doseStatus = snapshot.doseStatus;
      taken = TakenToday(date: doseStatus.date, slots: doseStatus.takenSlots);
      await _contactSuggestions.loadDirectory();

      unawaited(syncPermissionState());
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Internal permission sync without notification
  Future<void> _syncPermissionStateInternal() async {
    try {
      final status = await _notifications.getPermissionStatus();
      permissionStatus = status;
      notificationDiagnostics = await _notifications.collectDiagnostics();
      debugPrint(
        '[MedicineProvider] Permission status synced: '
        'notification=${status.notification.name}, exact=${status.exactAlarm}',
      );
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
    }
  }

  void _rebuildIndexes() {
    _stockByMedicineId = {
      for (final stock in medicineStocks) stock.medicineId: stock,
    };
  }

  /// Sync permission state and optionally notify listeners.
  /// Call this when app resumes from background or settings change.
  Future<void> syncPermissionState({bool notify = true}) async {
    try {
      final oldNotif = permissionStatus?.isNotificationGranted ?? false;
      final oldFull = permissionStatus?.isFullyGranted ?? false;
      await _syncPermissionStateInternal();
      final newNotif = permissionStatus?.isNotificationGranted ?? false;
      final newFull = permissionStatus?.isFullyGranted ?? false;

      // If permissions were newly granted (including exact alarm upgrade) and
      // notifications are enabled in settings, restore notifications cleanly.
      if (settings.notificationsEnabled &&
          ((!oldFull && newFull) || (!oldNotif && newNotif))) {
        debugPrint(
          '[MedicineProvider] Permissions newly granted, restoring notifications',
        );
        await restoreNotifications();
      }

      if (notify) notifyListeners();
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
    }
  }

  /// Called on app launch to restore notifications if enabled
  Future<bool> restoreRemindersOnLaunch() async {
    debugPrint('[MedicineProvider] Restoring reminders on launch');
    await _syncPermissionStateInternal();
    if (settings.notificationsEnabled &&
        (permissionStatus?.isNotificationGranted ?? false)) {
      return await restoreNotifications();
    }
    return false;
  }

  /// Restore all notifications. Used after permission grant or medicine changes.
  Future<bool> restoreNotifications() async {
    try {
      debugPrint('[MedicineProvider] Scheduling all reminders...');
      return await _notifications
          .restoreAllNotifications(medicines, transfusions, settings)
          .timeout(
            _notificationTimeout,
            onTimeout: () {
              debugPrint('[MedicineProvider] restoreNotifications timed out');
              return false;
            },
          );
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
      return false;
    }
  }

  /// Verify and reschedule any missing notifications
  Future<bool> verifyNotifications() async {
    try {
      return await _notifications
          .verifyAndRescheduleIfNeeded(medicines, transfusions, settings)
          .timeout(_notificationTimeout, onTimeout: () => false);
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
      return false;
    }
  }

  /// Enable reminders with permission request.
  /// Returns true if reminders are now enabled (permissions granted), false otherwise.
  /// Toggle will automatically turn ON if permissions are granted.
  Future<bool> enableReminders() async {
    if (isMutating) return false;

    // Check if already enabled with permissions
    if (settings.notificationsEnabled &&
        (permissionStatus?.isFullyGranted ?? false)) {
      debugPrint('[MedicineProvider] Reminders already enabled');
      return true;
    }

    isMutating = true;
    notifyListeners();

    try {
      debugPrint('[MedicineProvider] Requesting permissions for reminders');
      final result = await _notifications.requestAllPermissions();

      // Refresh permission status
      await _syncPermissionStateInternal();

      if (result.wasDeferred) {
        debugPrint(
          '[MedicineProvider] Permission request was deferred (debounced)',
        );
        return false;
      }

      final previous = settings;
      if (result.allGranted) {
        settings = settings.copyWith(notificationsEnabled: true);
        final ok = await restoreNotifications();
        if (ok) {
          await _storage.saveSettings(settings);
        } else {
          settings = previous.copyWith(notificationsEnabled: false);
          await _storage.saveSettings(settings);
        }
        debugPrint('[MedicineProvider] Reminders enabled and scheduled: $ok');
        return ok;
      } else {
        if (previous.notificationsEnabled && result.notificationGranted) {
          // Existing reminders stay active via approximate fallback scheduling.
          await restoreNotifications();
        } else {
          // Permissions denied on enable - keep notificationsEnabled false;
          // UI will show appropriate warning.
          settings = settings.copyWith(notificationsEnabled: false);
          await _storage.saveSettings(settings);
        }
        debugPrint(
          '[MedicineProvider] Permissions not fully granted: '
          'notification=${permissionStatus?.notification.name}, '
          'exact=${permissionStatus?.exactAlarm}',
        );
        return false;
      }
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
      return false;
    } finally {
      isMutating = false;
      notifyListeners();
    }
  }

  /// Legacy alias for enableReminders
  Future<bool> enableNotifications() async => enableReminders();

  /// Disable reminders (no permission needed)
  Future<bool> disableReminders() async {
    if (isMutating) return false;
    isMutating = true;
    notifyListeners();

    try {
      settings = settings.copyWith(notificationsEnabled: false);
      await _storage.saveSettings(settings);

      await _notifications.cancelAll();
      debugPrint('[MedicineProvider] Reminders disabled and cleared');
      return true;
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
      return false;
    } finally {
      isMutating = false;
      notifyListeners();
    }
  }

  /// Check if reminders are truly active (enabled AND permissions granted)
  bool get areRemindersActive {
    return settings.notificationsEnabled &&
        (permissionStatus?.isFullyGranted ?? false);
  }

  /// True when reminders are enabled and notifications are permitted, even if
  /// exact alarms are currently off (approximate inexact fallback active).
  bool get areRemindersScheduledWithFallback {
    return settings.notificationsEnabled &&
        (permissionStatus?.isNotificationGranted ?? false) &&
        !(permissionStatus?.isExactAlarmGranted ?? false);
  }

  /// Check if there's a permission mismatch (enabled in settings but no permission)
  bool get hasPermissionMismatch {
    return settings.notificationsEnabled &&
        !(permissionStatus?.isFullyGranted ?? false);
  }

  /// Show a quiet warning after the user has already attempted setup or when
  /// saved reminder intent cannot be honored because permissions changed.
  bool get shouldShowPermissionWarning {
    final status = permissionStatus;
    if (status == null || status.isFullyGranted) return false;
    return settings.notificationsEnabled ||
        _notifications.isOnboardingCompleted();
  }

  /// Show a warning when Android battery optimization may defer closed-app alarms.
  bool get isBatteryOptimizationWarningVisible {
    final status = permissionStatus;
    if (status == null || status.batteryOptimizationIgnored != false) {
      return false;
    }
    return settings.notificationsEnabled ||
        _notifications.isOnboardingCompleted() ||
        status.isNotificationGranted;
  }

  /// Explicitly prompts Android's Alarms & reminders settings page and upgrades
  /// scheduled reminders if exact alarms become granted.
  Future<bool> requestExactAlarmPermission() async {
    if (isMutating) return false;
    isMutating = true;
    notifyListeners();
    try {
      final granted = await _notifications.requestExactAlarmPermission();
      await _syncPermissionStateInternal();
      if (granted && settings.notificationsEnabled) {
        await restoreNotifications();
      }
      return granted;
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
      return false;
    } finally {
      isMutating = false;
      notifyListeners();
    }
  }

  /// Explicitly prompts the user to exempt ThalCare+ from battery optimization.
  Future<bool> requestBatteryOptimizationExemption() async {
    if (isMutating) return false;
    isMutating = true;
    notifyListeners();
    try {
      final granted = await _notifications
          .requestBatteryOptimizationExemption();
      await _syncPermissionStateInternal();
      return granted;
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
      return false;
    } finally {
      isMutating = false;
      notifyListeners();
    }
  }

  CareIntelligenceSnapshot get careIntelligence {
    final patientKey = activePatientId;
    final minuteKey = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    final cached = _intelligenceCache;
    if (cached != null &&
        _intelligenceMinuteKey == minuteKey &&
        _intelligencePatientKey == patientKey) {
      return cached;
    }
    final snapshot = _intelligenceEngine.analyze(
      patientId: patientKey,
      transfusions: transfusions,
      labs: labs,
      symptoms: symptoms,
      medicines: medicines,
      doseHistory: doseHistory,
      settings: settings,
      now: DateTime.now(),
    );
    _intelligenceCache = snapshot;
    _intelligenceMinuteKey = minuteKey;
    _intelligencePatientKey = patientKey;
    unawaited(
      BackgroundTaskQueue.instance.enqueue(
        'intelligence.cache',
        () => _storage.saveIntelligenceCache(patientKey, snapshot),
        priority: AppTaskPriority.low,
      ),
    );
    return snapshot;
  }

  CyclePrediction? get cyclePrediction => careIntelligence.cyclePrediction;

  /// Standing next-expected-date for the active patient.
  ///
  /// Resolution chain (highest priority first):
  ///   1. [AppSettings.userNextExpectedDate] — user-defined standing schedule.
  ///   2. [cyclePrediction] AI prediction.
  ///   3. Threshold fallback from the latest transfusion record.
  ///
  /// The user-defined schedule is the permanent primary source of truth and
  /// must never be overwritten by the AI engine.
  DateTime? get nextExpectedDate {
    return resolveNextExpected(
      settings: settings,
      transfusions: transfusions,
      prediction: cyclePrediction,
    ).date;
  }

  /// Source of [nextExpectedDate] for UI/source-label rendering.
  NextExpectedSource get nextExpectedSource {
    return resolveNextExpected(
      settings: settings,
      transfusions: transfusions,
      prediction: cyclePrediction,
    ).source;
  }

  /// Days until [nextExpectedDate]. Negative when overdue.
  int? get nextExpectedDaysLeft {
    final d = nextExpectedDate;
    return d == null ? null : daysUntil(d);
  }

  /// Cycle progress percent derived from [nextExpectedDate] and the
  /// configured cycle length. Resolution order:
  ///   1. [AppSettings.userCycleIntervalDays] when explicitly set.
  ///   2. Auto-derived from the user-defined date gap.
  ///   3. [AppSettings.transfusionThreshold] fallback.
  ///
  /// The "days into the cycle" is always measured from the most recent
  /// transfusion to today. This decouples the percent from the user-defined
  /// interval so an over- or under-estimated cycle still reflects real
  /// elapsed time.
  double? get nextExpectedPercent {
    final last = transfusions.firstOrNull;
    if (last == null) return null;
    int interval;
    final explicit = settings.userCycleIntervalDays;
    if (explicit != null && explicit > 0) {
      interval = explicit;
    } else if (settings.userNextExpectedDate != null) {
      final derived = settings.userNextExpectedDate!
          .difference(last.date)
          .inDays;
      interval = derived > 0 ? derived : settings.transfusionThreshold;
    } else {
      interval = settings.transfusionThreshold;
    }
    if (interval <= 0) return null;
    final daysInto = daysSince(last.date).clamp(0, interval);
    return (daysInto / interval * 100).clamp(0, 100).toDouble();
  }

  /// Whether the post-save schedule confirmation sheet should be presented
  /// to the user.
  ScheduleAfterTransfusionDisposition get scheduleAfterTransfusionDisposition {
    if (settings.userNextExpectedDate == null) {
      return ScheduleAfterTransfusionDisposition.none;
    }
    return ScheduleAfterTransfusionDisposition.prompt;
  }

  String get activePatientId => patientProfiles.firstOrNull?.id ?? 'default';

  int get availableDonorCount =>
      bloodDonors.where((donor) => donor.isLikelyEligible()).length;

  GrowthRecord? get latestGrowthRecord => growthRecords.firstOrNull;

  double? get recentWeightChangeKg {
    if (growthRecords.length < 2) return null;
    final latest = growthRecords[0].weightKg;
    final previous = growthRecords[1].weightKg;
    if (latest == null || previous == null) return null;
    return latest - previous;
  }

  DateTime? get nextFollowUpDate {
    final upcoming =
        hospitalVisits
            .map((visit) => visit.nextFollowUp)
            .nonNulls
            .where((date) => !date.isBefore(DateTime.now()))
            .toList()
          ..sort();
    return upcoming.firstOrNull;
  }

  String get reportPatientId => _reportPatientIdFor(patientProfiles);

  List<MedicalContactDirectoryEntry> medicalContactSuggestions(
    MedicalContactType type, {
    String query = '',
    int limit = 80,
  }) {
    return _contactSuggestions.suggestions(
      type: type,
      history: medicalContactHistory,
      query: query,
      limit: limit,
    );
  }

  List<String> recentMedicalContacts(MedicalContactType type) {
    return _contactSuggestions.recent(
      type: type,
      history: medicalContactHistory,
    );
  }

  List<String> frequentMedicalContacts(MedicalContactType type) {
    return _contactSuggestions.frequent(
      type: type,
      history: medicalContactHistory,
    );
  }

  MedicalContactDirectoryEntry? medicalContactEntry(
    MedicalContactType type,
    String name,
  ) {
    return _contactSuggestions.entryFor(type, name);
  }

  Future<void> recordMedicalContactSelection(
    MedicalContactType type,
    String value,
  ) async {
    await _storage.recordMedicalContactSelection(type, value);
    medicalContactHistory = _storage.getMedicalContactHistory();
  }

  DashboardSummary get dashboardSummary {
    final minuteKey = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    final cached = _dashboardSummaryCache;
    if (cached != null && _dashboardSummaryMinuteKey == minuteKey) {
      return cached;
    }
    final now = DateTime.now();
    final enabledMeds = medicines.where((m) => m.enabled).toList();
    final doseKeys = <String>{};
    String? nextName;
    String? nextTime;
    int? nextMinutes;

    for (final med in enabledMeds) {
      for (final time in medicineTimesForDate(med, now)) {
        final key = '${med.id}|$time';
        doseKeys.add(key);
      }
      final scheduled = nextMedicineOccurrence(med, now);
      if (scheduled != null) {
        final minutes = scheduled.difference(now).inMinutes;
        if (nextMinutes == null || minutes < nextMinutes) {
          nextMinutes = minutes;
          nextName = med.name;
          nextTime =
              '${scheduled.hour.toString().padLeft(2, '0')}:${scheduled.minute.toString().padLeft(2, '0')}';
        }
      }
    }

    final todayStatus = doseStatus.date == isoDate(now)
        ? doseStatus
        : DailyDoseStatus.emptyToday();
    final takenCount = todayStatus.takenSlots.intersection(doseKeys).length;
    final skippedCount = todayStatus.skippedSlots.intersection(doseKeys).length;
    final total = doseKeys.length;
    final pending = (total - takenCount - skippedCount).clamp(0, total);
    final last = transfusions.firstOrNull;
    final prediction = careIntelligence.cyclePrediction;
    final weekAgo = DateTime(now.year, now.month, now.day - 7);
    final activity =
        symptoms.where((e) => !e.date.isBefore(weekAgo)).length +
        hospitalVisits.where((e) => !e.date.isBefore(weekAgo)).length +
        labs.where((e) => !e.date.isBefore(weekAgo)).length +
        transfusions.where((e) => !e.date.isBefore(weekAgo)).length;

    final summary = DashboardSummary(
      totalDoses: total,
      takenDoses: takenCount,
      skippedDoses: skippedCount,
      pendingDoses: pending,
      completionPercent: total == 0 ? 0 : takenCount / total * 100,
      nextMedicineName: nextName,
      nextMedicineTime: nextTime,
      nextMedicineMinutes: nextMinutes,
      transfusionStatus: last == null
          ? 'No transfusion recorded'
          : _transfusionStatus(last, prediction),
      activityCount7d: activity,
    );
    _dashboardSummaryCache = summary;
    _dashboardSummaryMinuteKey = minuteKey;
    return summary;
  }

  String _transfusionStatus(Transfusion last, CyclePrediction? prediction) {
    final due =
        nextExpectedDate ??
        expectedTransfusionDate(last, settings.transfusionThreshold);
    final left = nextExpectedDaysLeft ?? daysUntil(due);
    if (left < 0) return 'Overdue by ${left.abs()} day${left == -1 ? '' : 's'}';
    if (left == 0) return 'Due today';
    if (left <= settings.alertDaysBefore) return 'Due in $left days';
    return 'Stable - $left days left';
  }

  Future<NotificationDiagnostics> refreshNotificationDiagnostics() async {
    final diagnostics = await _notifications.collectDiagnostics();
    notificationDiagnostics = diagnostics;
    notifyListeners();
    return diagnostics;
  }

  Future<RepairReminderResult> repairReminderSystem() async {
    if (isMutating) {
      final diagnostics =
          notificationDiagnostics ?? await _notifications.collectDiagnostics();
      return RepairReminderResult(
        repaired: false,
        message: 'Reminder repair is already running',
        diagnostics: diagnostics,
      );
    }
    isMutating = true;
    notifyListeners();
    try {
      final result = await _notifications
          .repairReminderSystem(medicines, transfusions, settings)
          .timeout(
            _notificationTimeout,
            onTimeout: () async {
              final diagnostics = await _notifications.collectDiagnostics();
              return RepairReminderResult(
                repaired: false,
                message:
                    'Reminder repair timed out. Check notification settings and try again',
                diagnostics: diagnostics,
              );
            },
          );
      notificationDiagnostics = result.diagnostics;
      await _syncPermissionStateInternal();
      return result;
    } catch (e) {
      final diagnostics = await _notifications.collectDiagnostics();
      notificationDiagnostics = diagnostics;
      return RepairReminderResult(
        repaired: false,
        message: safeNotificationFailureMessage(
          e,
          operation: 'Reminder repair',
        ),
        diagnostics: diagnostics,
      );
    } finally {
      isMutating = false;
      notifyListeners();
    }
  }

  // ==================== Medicine Operations ====================

  Future<bool> saveMedicine(Medicine medicine) async {
    final normalized = medicine.copyWith(
      name: _clean(medicine.name),
      dosage: _clean(medicine.dosage),
      frequency: _clean(medicine.frequency),
      times: medicine.times
          .map(canonicalTime)
          .where(_isCanonicalTime)
          .toSet()
          .toList(),
      weeklySchedule: _normalizeWeeklySchedule(medicine.weeklySchedule),
      notes: _clean(medicine.notes),
    );
    final isCustomWeekly = normalized.frequency == 'Custom Weekly';
    if (normalized.name.isEmpty ||
        (isCustomWeekly
            ? normalized.weeklySchedule.isEmpty
            : normalized.times.isEmpty)) {
      return false;
    }

    final exists = medicines.any((m) => m.id == normalized.id);
    medicines = exists
        ? medicines.map((m) => m.id == normalized.id ? normalized : m).toList()
        : [normalized, ...medicines];

    await _storage.saveMedicines(medicines);
    _queueRecoverySnapshot();
    notifyListeners();

    if (settings.notificationsEnabled) {
      return await _refreshMedicineSchedules();
    }
    return true;
  }

  Future<bool> deleteMedicine(String id) async {
    try {
      await _notifications.cancelMedicineReminders(id);
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
    }
    medicines = medicines.where((m) => m.id != id).toList();
    await _storage.saveMedicines(medicines);
    _queueRecoverySnapshot();
    notifyListeners();
    if (settings.notificationsEnabled) {
      await _refreshMedicineSchedules();
    }
    return true;
  }

  Future<bool> toggleMedicine(String id) async {
    final current = medicines.where((m) => m.id == id).firstOrNull;
    if (current?.enabled == true) {
      try {
        await _notifications.cancelMedicineReminders(id);
      } catch (e) {
        logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
      }
    }
    medicines = medicines
        .map((m) => m.id == id ? m.copyWith(enabled: !m.enabled) : m)
        .toList();
    await _storage.saveMedicines(medicines);
    _queueRecoverySnapshot();
    notifyListeners();
    if (settings.notificationsEnabled) {
      await _refreshMedicineSchedules();
    }
    return true;
  }

  Future<bool> _refreshMedicineSchedules() async {
    await _syncPermissionStateInternal();
    if (!(permissionStatus?.isNotificationGranted ?? false)) {
      debugPrint(
        '[MedicineProvider] Medicine saved, reminder refresh skipped: '
        'notification=${permissionStatus?.notification.name}, '
        'exact=${permissionStatus?.exactAlarm}',
      );
      return false;
    }
    final restored = await restoreNotifications();
    if (!restored) return false;
    return verifyNotifications();
  }

  // ==================== Transfusion Operations ====================

  Future<bool> saveTransfusion(Transfusion transfusion) async {
    var normalized = transfusion.copyWith(
      date: _clampPastDate(transfusion.date),
      nextDate: _normalizeNextDate(transfusion.date, transfusion.nextDate),
      hemoglobin: transfusion.hemoglobin.isFinite
          ? transfusion.hemoglobin.clamp(0, 30).toDouble()
          : 0,
      volume: transfusion.volume.clamp(0, 10000).toInt(),
      bloodType: _clean(transfusion.bloodType),
      hospital: _clean(transfusion.hospital),
      notes: _clean(transfusion.notes),
    );

    final exists = transfusions.any((t) => t.id == normalized.id);
    var nextTransfusions = exists
        ? transfusions
              .map((t) => t.id == normalized.id ? normalized : t)
              .toList()
        : [normalized, ...transfusions];
    nextTransfusions.sort((a, b) => b.date.compareTo(a.date));

    transfusions = nextTransfusions;

    await _storage.saveTransfusions(transfusions);
    _queueRecoverySnapshot();
    notifyListeners();

    if (settings.notificationsEnabled) {
      return await restoreNotifications();
    }
    return true;
  }

  Future<bool> deleteTransfusion(String id) async {
    transfusions = transfusions.where((t) => t.id != id).toList();
    await _storage.saveTransfusions(transfusions);
    _queueRecoverySnapshot();
    notifyListeners();
    if (settings.notificationsEnabled) {
      await restoreNotifications();
    }
    return true;
  }

  // ==================== Settings Operations ====================

  Future<bool> saveSettings(AppSettings next) async {
    final prevEnabled = settings.notificationsEnabled;
    settings = next.copyWith(
      patientName: _clean(next.patientName),
      dateOfBirth: _clean(next.dateOfBirth),
      gender: _clean(next.gender),
      bloodType: _clean(next.bloodType),
      condition: _clean(next.condition),
      patientPhotoPath: _clean(next.patientPhotoPath),
      doctorName: _clean(next.doctorName),
      hospitalName: _clean(next.hospitalName),
      contactPhone: _clean(next.contactPhone),
      transfusionThreshold: next.transfusionThreshold.clamp(1, 365).toInt(),
      alertDaysBefore: next.alertDaysBefore.clamp(0, 60).toInt(),
      caregiverMode: next.caregiverMode,
      doctorShareMode: next.doctorShareMode,
    );

    await _storage.saveSettings(settings);
    await Future.wait([
      _storage.recordMedicalContactSelection(
        MedicalContactType.doctor,
        settings.doctorName,
      ),
      _storage.recordMedicalContactSelection(
        MedicalContactType.hospital,
        settings.hospitalName,
      ),
    ]);
    medicalContactHistory = _storage.getMedicalContactHistory();
    _queueRecoverySnapshot();
    notifyListeners();

    if (settings.notificationsEnabled) {
      return await restoreNotifications();
    } else if (prevEnabled) {
      await _notifications.cancelAll();
    }
    return true;
  }

  // ==================== User-Defined Schedule Setters ====================

  /// Set the user-defined next expected date (standing schedule).
  ///
  /// When [date] is non-null it becomes the highest-priority source of truth
  /// for all clinical surfaces, reminders, ring color, and the PDF report.
  /// When [date] is null, both the user-defined date and cycle length are
  /// cleared in a single atomic write so AI prediction takes over.
  Future<bool> setUserNextExpectedDate(DateTime? date) async {
    final next = settings.copyWith(
      userNextExpectedDate: date,
      clearUserNextExpectedDate: date == null,
      clearUserCycleIntervalDays: date == null,
    );
    return saveSettings(next);
  }

  /// Set the user-defined cycle interval in days. The value is clamped to
  /// 7-365. Pass null to clear the override.
  Future<bool> setUserCycleIntervalDays(int? days) async {
    final clamped = (days != null) ? days.clamp(7, 365).toInt() : null;
    final next = settings.copyWith(
      userCycleIntervalDays: clamped,
      clearUserCycleIntervalDays: clamped == null,
    );
    return saveSettings(next);
  }

  /// Atomically clear both the user-defined next-expected date and the
  /// user-defined cycle interval. AI prediction resumes control of the
  /// standing schedule.
  Future<bool> clearUserSchedule() async {
    final next = settings.copyWith(
      clearUserNextExpectedDate: true,
      clearUserCycleIntervalDays: true,
    );
    return saveSettings(next);
  }

  // ==================== Other Operations ====================

  Future<TestNotificationResult> sendTestNotification() async {
    if (isMutating) {
      return TestNotificationResult.pluginError(
        'Another reminder operation is still running',
      );
    }
    isMutating = true;
    notifyListeners();
    try {
      final result = await _notifications.sendTestNotification(
        sound: settings.reminderSound,
      );
      await syncPermissionState();
      return result;
    } catch (e) {
      return TestNotificationResult.pluginError(
        safeNotificationFailureMessage(e, operation: 'Test notification'),
      );
    } finally {
      isMutating = false;
      notifyListeners();
    }
  }

  Future<void> clearAll() async {
    if (isMutating) return;
    isMutating = true;
    notifyListeners();
    try {
      await _storage.clearAllData();
      try {
        await _notifications.cancelAll();
      } catch (e) {
        logSafeFailure(SafeDiagnosticEvent.providerFailure, e);
      }
      await load();
    } finally {
      isMutating = false;
      notifyListeners();
    }
  }

  Medicine newMedicine({
    required String name,
    required String dosage,
    required String frequency,
    required List<String> times,
    required int color,
    required String notes,
    List<WeeklyReminderSlot> weeklySchedule = const [],
  }) {
    return Medicine(
      id: _uuid.v4(),
      name: _clean(name),
      dosage: _clean(dosage),
      frequency: _clean(frequency),
      times: times.map(canonicalTime).where((e) => e.isNotEmpty).toList(),
      color: color,
      notes: _clean(notes),
      enabled: true,
      createdAt: DateTime.now(),
      weeklySchedule: _normalizeWeeklySchedule(weeklySchedule),
    );
  }

  static List<WeeklyReminderSlot> _normalizeWeeklySchedule(
    Iterable<WeeklyReminderSlot> slots,
  ) {
    final unique = <String, WeeklyReminderSlot>{};
    for (final slot in slots) {
      final time = canonicalTime(slot.time);
      if (slot.weekday < DateTime.monday ||
          slot.weekday > DateTime.sunday ||
          !_isCanonicalTime(time)) {
        continue;
      }
      unique['${slot.weekday}|$time'] = WeeklyReminderSlot(
        weekday: slot.weekday,
        time: time,
      );
    }
    final normalized = unique.values.toList();
    normalized.sort((a, b) {
      final day = a.weekday.compareTo(b.weekday);
      return day != 0 ? day : a.time.compareTo(b.time);
    });
    return normalized;
  }

  LabReport newLab({
    required DateTime date,
    required double hemoglobin,
    double? ferritin,
    double? wbc,
    int? platelets,
    required String notes,
  }) {
    return LabReport(
      id: _uuid.v4(),
      date: date,
      hemoglobin: hemoglobin,
      ferritin: ferritin,
      wbc: wbc,
      platelets: platelets,
      notes: notes,
      createdAt: DateTime.now(),
    );
  }

  Transfusion newTransfusion({
    required DateTime date,
    DateTime? nextDate,
    required double hemoglobin,
    required String bloodType,
    required int volume,
    required String hospital,
    required String notes,
  }) {
    return Transfusion(
      id: _uuid.v4(),
      date: _clampPastDate(date),
      nextDate: _normalizeNextDate(date, nextDate),
      hemoglobin: hemoglobin,
      bloodType: _clean(bloodType),
      volume: volume,
      hospital: _clean(hospital),
      notes: _clean(notes),
      createdAt: DateTime.now(),
    );
  }

  Future<void> saveLab(LabReport lab) async {
    final normalized = lab.copyWith(
      date: _clampPastDate(lab.date),
      hemoglobin: lab.hemoglobin.isFinite
          ? lab.hemoglobin.clamp(0, 30).toDouble()
          : 0,
      ferritin: lab.ferritin?.isFinite == true ? lab.ferritin : null,
      wbc: lab.wbc?.isFinite == true ? lab.wbc : null,
      notes: _clean(lab.notes),
    );
    final exists = labs.any((l) => l.id == normalized.id);
    labs = exists
        ? labs.map((l) => l.id == normalized.id ? normalized : l).toList()
        : [normalized, ...labs];
    await _storage.saveLabs(labs);
    labs = _storage.getLabs();
    _queueRecoverySnapshot();
    notifyListeners();
  }

  Future<void> deleteLab(String id) async {
    labs = labs.where((l) => l.id != id).toList();
    await _storage.saveLabs(labs);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  Future<void> toggleTaken(String medicineId, String time) async {
    await _ensureDoseStatusToday();
    final slots = {...doseStatus.takenSlots};
    final skipped = {...doseStatus.skippedSlots};
    final key = '$medicineId|$time';
    if (slots.contains(key)) {
      slots.remove(key);
    } else {
      slots.add(key);
      skipped.remove(key);
      await _decrementStock(medicineId);
    }
    doseStatus = DailyDoseStatus(
      date: isoDate(DateTime.now()),
      takenSlots: slots,
      skippedSlots: skipped,
      snoozedSlots: Map.from(doseStatus.snoozedSlots)..remove(key),
    );
    taken = TakenToday(date: doseStatus.date, slots: doseStatus.takenSlots);
    await _storage.saveDoseStatusToday(doseStatus);
    _upsertDoseHistory(doseStatus);
    await _storage.saveDoseHistory(doseHistory);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  Future<void> markDoseSkipped(String medicineId, String time) async {
    await _ensureDoseStatusToday();
    final key = '$medicineId|$time';
    final takenSlots = {...doseStatus.takenSlots}..remove(key);
    final skippedSlots = {...doseStatus.skippedSlots, key};
    doseStatus = DailyDoseStatus(
      date: isoDate(DateTime.now()),
      takenSlots: takenSlots,
      skippedSlots: skippedSlots,
      snoozedSlots: Map.from(doseStatus.snoozedSlots)..remove(key),
    );
    taken = TakenToday(date: doseStatus.date, slots: doseStatus.takenSlots);
    await _storage.saveDoseStatusToday(doseStatus);
    _upsertDoseHistory(doseStatus);
    await _storage.saveDoseHistory(doseHistory);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  Future<void> markDoseTaken(String medicineId, String time) async {
    await _ensureDoseStatusToday();
    final key = '$medicineId|$time';
    if (doseStatus.takenSlots.contains(key)) return;
    final takenSlots = {...doseStatus.takenSlots, key};
    final skippedSlots = {...doseStatus.skippedSlots}..remove(key);
    final snoozedSlots = Map<String, String>.from(doseStatus.snoozedSlots)
      ..remove(key);
    await _decrementStock(medicineId);
    doseStatus = DailyDoseStatus(
      date: isoDate(DateTime.now()),
      takenSlots: takenSlots,
      skippedSlots: skippedSlots,
      snoozedSlots: snoozedSlots,
    );
    taken = TakenToday(date: doseStatus.date, slots: doseStatus.takenSlots);
    await _storage.saveDoseStatusToday(doseStatus);
    _upsertDoseHistory(doseStatus);
    await _storage.saveDoseHistory(doseHistory);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  Future<void> snoozeDose(
    String medicineId,
    String time, {
    Duration duration = const Duration(minutes: 15),
  }) async {
    await _ensureDoseStatusToday();
    final key = '$medicineId|$time';
    final snoozedUntil = DateTime.now().add(duration);
    final snoozedSlots = Map<String, String>.from(doseStatus.snoozedSlots)
      ..[key] = snoozedUntil.toIso8601String();
    doseStatus = DailyDoseStatus(
      date: isoDate(DateTime.now()),
      takenSlots: {...doseStatus.takenSlots}..remove(key),
      skippedSlots: {...doseStatus.skippedSlots}..remove(key),
      snoozedSlots: snoozedSlots,
    );
    taken = TakenToday(date: doseStatus.date, slots: doseStatus.takenSlots);
    await _storage.saveDoseStatusToday(doseStatus);
    _upsertDoseHistory(doseStatus);
    await _storage.saveDoseHistory(doseHistory);
    _queueRecoverySnapshot();
    notifyListeners();

    if (settings.notificationsEnabled) {
      final medicine = medicines.firstWhere(
        (m) => m.id == medicineId,
        orElse: () => Medicine(
          id: medicineId,
          name: 'Medicine',
          dosage: '',
          frequency: '',
          times: [time],
          color: 0xFF059669,
          notes: '',
          enabled: true,
          createdAt: DateTime.now(),
        ),
      );
      await _notifications.scheduleSnoozedMedicine(
        medicine,
        time,
        snoozedUntil,
        settings.reminderSound,
        doseDate: isoDate(DateTime.now()),
      );
    }
  }

  void _upsertDoseHistory(DailyDoseStatus status) {
    doseHistory = [
      DoseHistoryEntry.fromStatus(status),
      ...doseHistory.where((entry) => entry.date != status.date),
    ]..sort((a, b) => b.date.compareTo(a.date));
    if (doseHistory.length > 120) {
      doseHistory = doseHistory.take(120).toList();
    }
  }

  Future<void> _ensureDoseStatusToday() async {
    final today = isoDate(DateTime.now());
    if (doseStatus.date == today) return;
    // Archive the completed local calendar day before resetting state.
    _upsertDoseHistory(doseStatus);
    await _storage.saveDoseHistory(doseHistory);
    doseStatus = DailyDoseStatus(
      date: today,
      takenSlots: const {},
      skippedSlots: const {},
    );
    taken = TakenToday(date: today, slots: const {});
    await _storage.saveDoseStatusToday(doseStatus);
  }

  void _queueRecoverySnapshot() {
    unawaited(
      BackgroundTaskQueue.instance.enqueue(
        'storage.recoverySnapshot',
        _storage.createRecoverySnapshot,
        priority: AppTaskPriority.low,
      ),
    );
  }

  Future<void> _decrementStock(String medicineId) async {
    final index = medicineStocks.indexWhere((e) => e.medicineId == medicineId);
    if (index == -1) return;
    final current = medicineStocks[index];
    if (current.quantity <= 0) return;
    medicineStocks[index] = current.copyWith(
      quantity: current.quantity - 1,
      updatedAt: DateTime.now(),
    );
    _rebuildIndexes();
    await _storage.saveMedicineStocks(medicineStocks);
  }

  MedicineStock stockFor(String medicineId) {
    return _stockByMedicineId[medicineId] ??
        MedicineStock(medicineId: medicineId);
  }

  Future<void> saveMedicineStock(MedicineStock stock) async {
    final normalized = stock.copyWith(
      quantity: stock.quantity.clamp(0, 100000).toInt(),
      refillThreshold: stock.refillThreshold.clamp(0, 100000).toInt(),
      updatedAt: DateTime.now(),
    );
    final index = medicineStocks.indexWhere(
      (e) => e.medicineId == normalized.medicineId,
    );
    medicineStocks = index == -1
        ? [normalized, ...medicineStocks]
        : [
            for (var i = 0; i < medicineStocks.length; i++)
              i == index ? normalized : medicineStocks[i],
          ];
    _rebuildIndexes();
    await _storage.saveMedicineStocks(medicineStocks);
    notifyListeners();
  }

  Future<void> savePatientProfile(PatientProfile profile) async {
    final existing = patientProfiles
        .where((p) => p.id == profile.id)
        .firstOrNull;
    final requestedId = profile.patientId.trim();
    final normalized = profile.copyWith(
      name: _clean(profile.name).isEmpty ? 'Patient' : _clean(profile.name),
      relationship: _clean(profile.relationship).isEmpty
          ? 'Self'
          : _clean(profile.relationship),
      lastOpenedAt: DateTime.now(),
      patientId: existing?.patientId.isNotEmpty == true
          ? existing!.patientId
          : _uniquePatientId(requestedId),
    );
    final exists = patientProfiles.any((p) => p.id == normalized.id);
    patientProfiles = exists
        ? [
            for (final item in patientProfiles)
              item.id == normalized.id ? normalized : item,
          ]
        : [normalized, ...patientProfiles];
    await _storage.savePatientProfiles(patientProfiles);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  PatientProfile newPatientProfile({
    required String name,
    String relationship = 'Family',
  }) {
    return PatientProfile(
      id: _uuid.v4(),
      name: _clean(name),
      relationship: _clean(relationship).isEmpty ? 'Family' : relationship,
      createdAt: DateTime.now(),
      lastOpenedAt: DateTime.now(),
      patientId: _uniquePatientId(),
    );
  }

  Future<void> _ensurePatientIdsPersisted() async {
    final seen = <String>{};
    var changed = false;
    patientProfiles = patientProfiles.map((profile) {
      final current = profile.patientId.trim();
      if (current.isNotEmpty &&
          !isLegacyLongPatientId(current) &&
          seen.add(current)) {
        return profile;
      }
      changed = true;
      final id = isLegacyLongPatientId(current)
          ? _migratedLegacyPatientId(current, seen)
          : _uniquePatientId(null, seen);
      seen.add(id);
      return profile.copyWith(patientId: id);
    }).toList();
    if (changed) await _storage.savePatientProfiles(patientProfiles);
  }

  String _uniquePatientId([String? preferred, Set<String>? existing]) {
    final used = {
      ...patientProfiles.map((p) => p.patientId.trim()),
      ...?existing,
    };
    final candidate = preferred?.trim() ?? '';
    if (candidate.isNotEmpty && !used.contains(candidate)) {
      return isLegacyLongPatientId(candidate)
          ? _migratedLegacyPatientId(candidate, used)
          : candidate;
    }
    String id;
    do {
      id = generatePatientId();
    } while (used.contains(id));
    return id;
  }

  String _migratedLegacyPatientId(String legacyId, Set<String> used) {
    var attempt = 0;
    String id;
    do {
      id = migrateLegacyPatientId(legacyId, collisionAttempt: attempt++);
    } while (used.contains(id));
    return id;
  }

  Future<void> saveBloodDonor(BloodDonor donor) async {
    final normalized = donor.copyWith(
      name: _clean(donor.name),
      bloodType: _clean(donor.bloodType),
      phone: _clean(donor.phone),
      notes: _clean(donor.notes),
    );
    if (normalized.name.isEmpty || normalized.phone.isEmpty) return;
    final exists = bloodDonors.any((d) => d.id == normalized.id);
    bloodDonors = exists
        ? [
            for (final item in bloodDonors)
              item.id == normalized.id ? normalized : item,
          ]
        : [normalized, ...bloodDonors];
    bloodDonors.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    await _storage.saveBloodDonors(bloodDonors);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  Future<void> deleteBloodDonor(String id) async {
    bloodDonors = bloodDonors.where((donor) => donor.id != id).toList();
    await _storage.saveBloodDonors(bloodDonors);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  BloodDonor newBloodDonor({
    required String name,
    required String bloodType,
    required String phone,
    DateTime? lastDonationDate,
    String notes = '',
    bool available = true,
  }) {
    return BloodDonor(
      id: _uuid.v4(),
      name: _clean(name),
      bloodType: _clean(bloodType),
      phone: _clean(phone),
      lastDonationDate: lastDonationDate,
      notes: _clean(notes),
      available: available,
      createdAt: DateTime.now(),
    );
  }

  Future<void> saveGrowthRecord(GrowthRecord record) async {
    final normalized = record.copyWith(
      date: _clampPastDate(record.date),
      weightKg: record.weightKg?.isFinite == true
          ? record.weightKg!.clamp(0, 500).toDouble()
          : null,
      heightCm: record.heightCm?.isFinite == true
          ? record.heightCm!.clamp(0, 260).toDouble()
          : null,
      notes: _clean(record.notes),
    );
    if (normalized.weightKg == null && normalized.heightCm == null) return;
    final exists = growthRecords.any((g) => g.id == normalized.id);
    growthRecords = exists
        ? [
            for (final item in growthRecords)
              item.id == normalized.id ? normalized : item,
          ]
        : [normalized, ...growthRecords];
    growthRecords.sort((a, b) => b.date.compareTo(a.date));
    await _storage.saveGrowthRecords(growthRecords);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  Future<void> deleteGrowthRecord(String id) async {
    growthRecords = growthRecords.where((record) => record.id != id).toList();
    await _storage.saveGrowthRecords(growthRecords);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  GrowthRecord newGrowthRecord({
    required DateTime date,
    double? weightKg,
    double? heightCm,
    String notes = '',
  }) {
    return GrowthRecord(
      id: _uuid.v4(),
      date: date,
      weightKg: weightKg,
      heightCm: heightCm,
      notes: notes,
      createdAt: DateTime.now(),
    );
  }

  Future<void> saveSymptomEntry(SymptomEntry entry) async {
    final normalized = SymptomEntry(
      id: entry.id,
      date: _clampPastDate(entry.date),
      symptoms: entry.symptoms
          .map(_clean)
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList(),
      severity: entry.severity.clamp(0, 3).toInt(),
      notes: _clean(entry.notes),
      createdAt: entry.createdAt,
    );
    final exists = symptoms.any((e) => e.id == normalized.id);
    symptoms = exists
        ? symptoms.map((e) => e.id == normalized.id ? normalized : e).toList()
        : [normalized, ...symptoms];
    symptoms.sort((a, b) => b.date.compareTo(a.date));
    await _storage.saveSymptoms(symptoms);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  Future<void> deleteSymptomEntry(String id) async {
    symptoms = symptoms.where((e) => e.id != id).toList();
    await _storage.saveSymptoms(symptoms);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  SymptomEntry newSymptomEntry({
    required DateTime date,
    required List<String> symptoms,
    required int severity,
    required String notes,
  }) {
    return SymptomEntry(
      id: _uuid.v4(),
      date: date,
      symptoms: symptoms,
      severity: severity,
      notes: notes,
      createdAt: DateTime.now(),
    );
  }

  Future<void> saveHospitalVisit(HospitalVisit visit) async {
    final normalized = visit.copyWith(
      date: _clampPastDate(visit.date),
      hospital: _clean(visit.hospital),
      doctor: _clean(visit.doctor),
      reason: _clean(visit.reason),
      notes: _clean(visit.notes),
    );
    final exists = hospitalVisits.any((e) => e.id == normalized.id);
    hospitalVisits = exists
        ? hospitalVisits
              .map((e) => e.id == normalized.id ? normalized : e)
              .toList()
        : [normalized, ...hospitalVisits];
    hospitalVisits.sort((a, b) => b.date.compareTo(a.date));
    await _storage.saveHospitalVisits(hospitalVisits);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  Future<void> deleteHospitalVisit(String id) async {
    hospitalVisits = hospitalVisits.where((e) => e.id != id).toList();
    await _storage.saveHospitalVisits(hospitalVisits);
    _queueRecoverySnapshot();
    notifyListeners();
  }

  HospitalVisit newHospitalVisit({
    required DateTime date,
    DateTime? nextFollowUp,
    required String hospital,
    required String doctor,
    required String reason,
    required String notes,
  }) {
    return HospitalVisit(
      id: _uuid.v4(),
      date: date,
      nextFollowUp: nextFollowUp,
      hospital: hospital,
      doctor: doctor,
      reason: reason,
      notes: notes,
      createdAt: DateTime.now(),
    );
  }

  Future<ReportExportResult> exportPdfReport() {
    return BackgroundTaskQueue.instance.enqueue('reports.exportPdf', () async {
      // A PDF job can wait behind another background task. Re-read the
      // persisted snapshot only when that job starts so it never renders
      // an older captured medicine list or schedule from this session.
      final fresh = await loadFreshReportSnapshot();
      final freshPatientId = _reportPatientIdFor(fresh.patientProfiles);
      final freshIntelligence = _intelligenceEngine.analyze(
        patientId: freshPatientId.isEmpty ? 'default' : freshPatientId,
        transfusions: fresh.transfusions,
        labs: fresh.labs,
        symptoms: fresh.symptoms,
        medicines: fresh.medicines,
        doseHistory: fresh.doseHistory,
        settings: fresh.settings,
        now: DateTime.now(),
      );
      return PdfReportService.export(
        settings: fresh.settings,
        medicines: fresh.medicines,
        transfusions: fresh.transfusions,
        labs: fresh.labs,
        symptoms: fresh.symptoms,
        hospitalVisits: fresh.hospitalVisits,
        stocks: fresh.medicineStocks,
        donors: fresh.bloodDonors,
        growthRecords: fresh.growthRecords,
        intelligence: freshIntelligence,
        patientId: freshPatientId,
      );
    }, priority: AppTaskPriority.high);
  }

  /// Reads the local persisted state at report-generation time. This must not
  /// be replaced with provider fields because queued report work can otherwise
  /// render a stale in-memory medicine schedule.
  @visibleForTesting
  Future<StorageSnapshot> loadFreshReportSnapshot() => _storage.loadSnapshot();

  static String _reportPatientIdFor(List<PatientProfile> profiles) {
    final profile = profiles.firstOrNull;
    return profile?.patientId.trim() ?? '';
  }

  Future<void> saveBaby(BabyAgeProfile profile) async {
    baby = profile;
    await _storage.saveBaby(profile);
    notifyListeners();
  }

  Future<void> clearBaby() async {
    baby = null;
    await _storage.clearBaby();
    notifyListeners();
  }

  String exportBackupString() =>
      const JsonEncoder.withIndent('  ').convert(_storage.exportBackup());

  Future<bool> importBackupString(String raw) async {
    if (isMutating) return false;
    isMutating = true;
    backupImportError = null;
    notifyListeners();
    try {
      final dynamic decoded;
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        backupImportError = 'The backup file is not valid JSON.';
        return false;
      }
      if (decoded is! Map) {
        backupImportError = 'The backup file has an invalid format.';
        return false;
      }
      await _storage.importBackup(Map<String, dynamic>.from(decoded));
      await load();
      return true;
    } catch (error) {
      backupImportError = safeBackupImportFailureMessage(error);
      return false;
    } finally {
      isMutating = false;
      notifyListeners();
    }
  }
}

// ==================== Helper Functions ====================

DateTime? _normalizeNextDate(DateTime transfusionDate, DateTime? nextDate) {
  if (nextDate == null) return null;
  final base = DateTime(
    transfusionDate.year,
    transfusionDate.month,
    transfusionDate.day,
  );
  final next = DateTime(nextDate.year, nextDate.month, nextDate.day);
  if (next.isBefore(base)) return null;
  if (next.isAfter(DateTime(base.year + 2, base.month, base.day))) {
    return null;
  }
  return next;
}

double averageHb(List<Transfusion> transfusions) {
  final vals = transfusions
      .map((e) => e.hemoglobin)
      .where((e) => e > 0)
      .toList();
  if (vals.isEmpty) return 0;
  return vals.reduce((a, b) => a + b) / vals.length;
}

String _clean(String value) => value.trim().replaceAll(RegExp(r'\s+'), ' ');

bool _isCanonicalTime(String value) {
  final parts = value.split(':');
  if (parts.length != 2) return false;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  return hour != null &&
      minute != null &&
      hour >= 0 &&
      hour <= 23 &&
      minute >= 0 &&
      minute <= 59;
}

DateTime _clampPastDate(DateTime value) {
  final today = DateTime.now();
  final date = DateTime(value.year, value.month, value.day);
  final latest = DateTime(today.year, today.month, today.day);
  if (date.isAfter(latest)) return latest;
  if (date.isBefore(DateTime(1900))) return latest;
  return date;
}
