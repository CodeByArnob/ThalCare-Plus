import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/app_models.dart';
import 'safe_diagnostics.dart';

enum StorageInitializationFailure {
  missingKey,
  corruptedData,
  secureStorageError,
}

class StorageInitializationException implements Exception {
  const StorageInitializationException(
    this.failure,
    this.userMessage, {
    this.cause,
  });

  final StorageInitializationFailure failure;
  final String userMessage;
  final Object? cause;

  @override
  String toString() => 'StorageInitializationException($failure)';
}

class StorageService {
  StorageService(this._prefs, {FlutterSecureStorage? secureStorage})
    : _secureStorage =
          secureStorage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: false),
          );

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secureStorage;
  final Map<String, String> _pendingWrites = {};
  final Map<String, Completer<void>> _pendingWriteCompleters = {};
  final Map<String, String> _plaintextCache = {};
  final Map<String, String> _storedValueCache = {};
  bool _flushScheduled = false;
  Future<void>? _initialization;
  SecretKey? _encryptionKey;

  static const _medicinesKey = 'thalcare_medicines';
  static const localDataChangedAtKey = 'thalcare_local_data_changed_at';
  static const _transfusionsKey = 'thalcare_transfusions';
  static const _labsKey = 'thalcare_labs';
  static const _settingsKey = 'thalcare_settings';
  static const _babyKey = 'thalcare_baby';
  static const _takenKey = 'thalcare_taken_today';
  static const _doseStatusKey = 'thalcare_dose_status_today';
  static const _doseHistoryKey = 'thalcare_dose_history';
  static const _symptomsKey = 'thalcare_symptoms';
  static const _hospitalVisitsKey = 'thalcare_hospital_visits';
  static const _medicineStocksKey = 'thalcare_medicine_stocks';
  static const _patientProfilesKey = 'thalcare_patient_profiles';
  static const _bloodDonorsKey = 'thalcare_blood_donors';
  static const _growthRecordsKey = 'thalcare_growth_records';
  static const _medicalContactHistoryKey = 'thalcare_medical_contact_history';
  static const _notificationLogsKey = 'thalcare_notification_logs';
  static const _lastNotificationTimeKey = 'thalcare_last_notification_time';
  static const _notificationCountKey = 'thalcare_notification_count';
  static const _permissionOnboardingKey = 'thalcare_permission_onboarding';
  static const _lastPermissionCheckKey = 'thalcare_last_permission_check';
  static const _notificationPermissionGrantedKey =
      'thalcare_notification_permission';
  static const _exactAlarmPermissionGrantedKey =
      'thalcare_exact_alarm_permission';
  static const _intelligenceCachePrefix = 'thalcare_intelligence_cache';
  static const _analyticsCacheSeedKey = 'thalcare_analytics_cache_seed';
  static const _recoverySnapshotKey = 'thalcare_recovery_snapshot';
  static const _corruptSuffix = '.corrupt';
  static const _backupSuffix = '.bak';
  static const _isolateJsonThresholdBytes = 48 * 1024;
  static const _isolateCollectionThreshold = 500;
  static const _maintenanceLastRunKey = 'thalcare_storage_maintenance_last_run';
  static const _maintenanceInterval = Duration(hours: 24);
  static const _encryptionKeyName = 'thalcare_storage_aes_key_v1';
  static const _encryptionPrefix = 'tcenc:v1:';
  static String? _desktopTestKey;
  static bool _allowInMemoryKeyForTests = false;

  /// Enables the in-memory key used only by unit/widget tests where no
  /// platform keystore plugin is registered. Production builds remain
  /// fail-closed if Android/iOS secure storage cannot be reached.
  static void useInMemoryKeyForTesting() {
    _allowInMemoryKeyForTests = true;
  }

  /// Initializes the device-keystore-backed encryption key and migrates any
  /// existing plaintext clinical data in place. Data is read before its source
  /// preference is replaced, so migration does not discard legacy records.
  Future<void> initialize() async {
    _initialization ??= _initialize();
    await _initialization;
  }

  Future<void> _initialize() async {
    final keys = _prefs
        .getKeys()
        .where(_isSensitiveKey)
        .whereType<String>()
        .toList(growable: false);
    final hasEncryptedClinicalData = keys.any(
      (key) => _prefs.getString(key)?.startsWith(_encryptionPrefix) ?? false,
    );
    _encryptionKey = await _loadEncryptionKey(
      hasEncryptedClinicalData: hasEncryptedClinicalData,
    );

    // Validate/decrypt the full set before migrating legacy plaintext. A bad
    // value must not leave earlier records partially rewritten.
    final decoded = <String, ({String stored, String plain})>{};
    for (final key in keys) {
      final stored = _prefs.getString(key);
      if (stored == null) continue;
      try {
        final plain = stored.startsWith(_encryptionPrefix)
            ? await _decryptStoredValue(stored)
            : _decodeLegacySensitiveValue(key, stored);
        decoded[key] = (stored: stored, plain: plain);
      } on FormatException catch (error) {
        throw StorageInitializationException(
          StorageInitializationFailure.corruptedData,
          'Some saved records could not be read. Your encrypted data has been preserved. Try again after restoring this device’s secure storage, or contact ThalCare+ support.',
          cause: error,
        );
      } catch (error) {
        if (stored.startsWith(_encryptionPrefix)) {
          throw StorageInitializationException(
            StorageInitializationFailure.corruptedData,
            'Some saved records failed an encryption integrity check. Your encrypted data has been preserved. Try again after restoring this device’s secure storage, or contact ThalCare+ support.',
            cause: error,
          );
        }
        rethrow;
      }
    }

    for (final entry in decoded.entries) {
      _plaintextCache[entry.key] = entry.value.plain;
      _storedValueCache[entry.key] = entry.value.stored;
    }
    for (final entry in decoded.entries) {
      if (!entry.value.stored.startsWith(_encryptionPrefix)) {
        await _writeEncryptedValue(entry.key, entry.value.plain);
      }
    }
  }

  Future<SecretKey> _loadEncryptionKey({
    required bool hasEncryptedClinicalData,
  }) async {
    try {
      final encoded = await _secureStorage.read(key: _encryptionKeyName);
      if (encoded == null) {
        if (hasEncryptedClinicalData) {
          throw const StorageInitializationException(
            StorageInitializationFailure.missingKey,
            'This device is missing the secure key needed to read saved medical records. The records have not been changed. Do not uninstall the app or clear its data. If you have an existing encrypted ThalCare+ backup, use its recovery flow; otherwise contact ThalCare+ support before retrying.',
          );
        }
        final generated = await AesGcm.with256bits().newSecretKey();
        final newEncoded = base64UrlEncode(await generated.extractBytes());
        await _secureStorage.write(key: _encryptionKeyName, value: newEncoded);
        return SecretKey(base64Url.decode(newEncoded));
      }
      return SecretKey(base64Url.decode(encoded));
    } on StorageInitializationException {
      rethrow;
    } catch (error) {
      if (!_allowInMemoryKeyForTests) {
        throw StorageInitializationException(
          StorageInitializationFailure.secureStorageError,
          'ThalCare+ could not access this device’s secure storage. Your records have not been changed. Check the device lock and storage availability, then retry.',
          cause: error,
        );
      }
      _desktopTestKey ??= base64UrlEncode(
        await AesGcm.with256bits().newSecretKey().then(
          (key) => key.extractBytes(),
        ),
      );
      return SecretKey(base64Url.decode(_desktopTestKey!));
    }
  }

  /// Retries initialization after a recoverable key or storage problem.
  Future<void> retryInitialization() async {
    _initialization = null;
    _encryptionKey = null;
    _plaintextCache.clear();
    _storedValueCache.clear();
    await initialize();
  }

  bool _isSensitiveKey(String key) =>
      key.startsWith('thalcare_') &&
      (key.contains('medicines') ||
          key.contains('transfusions') ||
          key.contains('labs') ||
          key.contains('settings') ||
          key.contains('baby') ||
          key.contains('taken') ||
          key.contains('dose_') ||
          key.contains('symptoms') ||
          key.contains('hospital_visits') ||
          key.contains('medicine_stocks') ||
          key.contains('patient_profiles') ||
          key.contains('blood_donors') ||
          key.contains('growth_records') ||
          key.contains('medical_contact_history') ||
          key.contains('recovery_snapshot') ||
          key.contains('intelligence_cache'));

  Future<String> _decryptStoredValue(String stored) async {
    if (!stored.startsWith(_encryptionPrefix)) return stored;
    final parts = stored.split(':');
    if (parts.length != 5 || _encryptionKey == null) {
      throw const FormatException('Invalid encrypted storage value');
    }
    final algorithm = AesGcm.with256bits();
    final clear = await algorithm.decrypt(
      SecretBox(
        base64Url.decode(parts[4]),
        nonce: base64Url.decode(parts[2]),
        mac: Mac(base64Url.decode(parts[3])),
      ),
      secretKey: _encryptionKey!,
    );
    return utf8.decode(clear);
  }

  Future<String> _encryptValue(String plain) async {
    final algorithm = AesGcm.with256bits();
    final box = await algorithm.encrypt(
      utf8.encode(plain),
      secretKey: _encryptionKey!,
    );
    return '$_encryptionPrefix${base64UrlEncode(box.nonce)}:${base64UrlEncode(box.mac.bytes)}:${base64UrlEncode(box.cipherText)}';
  }

  Future<void> _writeEncryptedValue(String key, String plain) async {
    _plaintextCache[key] = plain;
    final encrypted = await _encryptValue(plain);
    await _prefs.setString(key, encrypted);
    _storedValueCache[key] = encrypted;
  }

  String _decodeLegacySensitiveValue(String key, String stored) {
    if (key.contains('intelligence_cache')) {
      final patientId = key.substring(_intelligenceCachePrefix.length + 1);
      try {
        return _decodePrivateCache(patientId, stored);
      } catch (_) {}
    }
    if (key.startsWith(_recoverySnapshotKey)) {
      try {
        return _decodePrivateCache('recovery', stored);
      } catch (_) {}
    }
    return stored;
  }

  Future<void> saveJson(String key, Object? value) async {
    await initialize();
    final shouldOffload =
        value is Iterable && value.length >= _isolateCollectionThreshold;
    final encoded = shouldOffload
        ? await compute(_encodeJsonIsolate, value)
        : jsonEncode(value);
    if (_pendingWrites[key] == encoded &&
        _pendingWriteCompleters[key] != null) {
      return _pendingWriteCompleters[key]!.future;
    }
    final completer = _pendingWriteCompleters.putIfAbsent(
      key,
      Completer<void>.new,
    );
    _pendingWrites[key] = encoded;
    if (!_flushScheduled) {
      _flushScheduled = true;
      scheduleMicrotask(() {
        unawaited(_flushPendingWrites());
      });
    }
    return completer.future;
  }

  Future<void> flushPendingWrites() async {
    await _flushPendingWrites();
  }

  Future<void> _flushPendingWrites() async {
    _flushScheduled = false;
    if (_pendingWrites.isEmpty) return;
    final writes = Map<String, String>.from(_pendingWrites);
    final completers = Map<String, Completer<void>>.from(
      _pendingWriteCompleters,
    );
    _pendingWrites.clear();
    _pendingWriteCompleters.clear();
    try {
      await Future.wait(writes.entries.map((entry) => _writeJsonNow(entry)));
      for (final completer in completers.values) {
        if (!completer.isCompleted) completer.complete();
      }
    } catch (e, stack) {
      for (final completer in completers.values) {
        if (!completer.isCompleted) completer.completeError(e, stack);
      }
    }
  }

  Future<void> _writeJsonNow(MapEntry<String, String> entry) async {
    final key = entry.key;
    final encoded = entry.value;
    final previous = _plaintextCache[key];
    if (previous != null) {
      await _writeEncryptedValue('$key$_backupSuffix', previous);
    }
    await _writeEncryptedValue(key, encoded);
    await _prefs.setString(
      localDataChangedAtKey,
      DateTime.now().toIso8601String(),
    );
  }

  T? loadJson<T>(String key, T Function(dynamic json) decode) {
    final stored = _prefs.getString(key);
    final raw = stored != null && stored == _storedValueCache[key]
        ? _plaintextCache[key]
        : stored;
    if (raw == null) return null;
    try {
      return decode(jsonDecode(raw));
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.localDataDecodeFailure, e);
      _quarantineCorruptValue(key, raw);
      return _loadBackupJson(key, decode);
    }
  }

  T? _loadBackupJson<T>(String key, T Function(dynamic json) decode) {
    final backupKey = '$key$_backupSuffix';
    final stored = _prefs.getString(backupKey);
    final raw = stored != null && stored == _storedValueCache[backupKey]
        ? _plaintextCache[backupKey]
        : stored;
    if (raw == null) return null;
    try {
      return decode(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<StorageSnapshot> loadSnapshot() async {
    await initialize();
    final raw = <String, String?>{
      _settingsKey: _plaintextCache[_settingsKey],
      _medicinesKey: _plaintextCache[_medicinesKey],
      _transfusionsKey: _plaintextCache[_transfusionsKey],
      _labsKey: _plaintextCache[_labsKey],
      _symptomsKey: _plaintextCache[_symptomsKey],
      _hospitalVisitsKey: _plaintextCache[_hospitalVisitsKey],
      _medicineStocksKey: _plaintextCache[_medicineStocksKey],
      _patientProfilesKey: _plaintextCache[_patientProfilesKey],
      _bloodDonorsKey: _plaintextCache[_bloodDonorsKey],
      _growthRecordsKey: _plaintextCache[_growthRecordsKey],
      _medicalContactHistoryKey: _plaintextCache[_medicalContactHistoryKey],
      _babyKey: _plaintextCache[_babyKey],
      _doseStatusKey: _plaintextCache[_doseStatusKey],
      _takenKey: _plaintextCache[_takenKey],
      _doseHistoryKey: _plaintextCache[_doseHistoryKey],
    };
    final hasLargePayload = raw.values.whereType<String>().any(
      (value) => value.length >= _isolateJsonThresholdBytes,
    );
    final decoded = hasLargePayload
        ? await compute(_decodeJsonMapIsolate, raw)
        : _decodeJsonMapIsolate(raw);
    for (final entry in decoded.entries) {
      if (_isDecodeFailure(entry.value)) {
        final bad = raw[entry.key];
        if (bad != null) _quarantineCorruptValue(entry.key, bad);
      }
    }

    final settings = _decodeOrDefault(
      decoded[_settingsKey],
      () => const AppSettings(),
      (json) => AppSettings.fromJson(_map(json) ?? const {}),
    );
    final medicines = _decodeList(decoded[_medicinesKey], Medicine.fromJson)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final transfusions = _decodeList(
      decoded[_transfusionsKey],
      Transfusion.fromJson,
    )..sort((a, b) => b.date.compareTo(a.date));
    final labs = _decodeList(decoded[_labsKey], LabReport.fromJson)
      ..sort((a, b) => b.date.compareTo(a.date));
    final symptoms = _decodeList(decoded[_symptomsKey], SymptomEntry.fromJson)
      ..sort((a, b) => b.date.compareTo(a.date));
    final visits = _decodeList(
      decoded[_hospitalVisitsKey],
      HospitalVisit.fromJson,
    )..sort((a, b) => b.date.compareTo(a.date));
    final stocks = _decodeList(
      decoded[_medicineStocksKey],
      MedicineStock.fromJson,
    );
    final profiles = _decodeList(
      decoded[_patientProfilesKey],
      PatientProfile.fromJson,
    );
    final bloodDonors = _decodeList(
      decoded[_bloodDonorsKey],
      BloodDonor.fromJson,
    )..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final growthRecords = _decodeList(
      decoded[_growthRecordsKey],
      GrowthRecord.fromJson,
    )..sort((a, b) => b.date.compareTo(a.date));
    final medicalContactHistory = _decodeList(
      decoded[_medicalContactHistoryKey],
      MedicalContactHistory.fromJson,
    )..sort((a, b) => b.lastSelectedAt.compareTo(a.lastSelectedAt));
    final baby = _decodeNullable(
      decoded[_babyKey],
      (json) => BabyAgeProfile.fromJson(_map(json) ?? const {}),
    );
    final today = isoDate(DateTime.now());
    final savedDose = _decodeNullable(
      decoded[_doseStatusKey],
      (json) => DailyDoseStatus.fromJson(_map(json) ?? const {}),
    );
    final savedTaken = _decodeNullable(
      decoded[_takenKey],
      (json) => TakenToday.fromJson(_map(json) ?? const {}),
    );
    final doseStatus = savedDose == null || savedDose.date != today
        ? DailyDoseStatus(
            date: today,
            takenSlots: savedTaken?.date == today
                ? savedTaken!.slots
                : <String>{},
            skippedSlots: <String>{},
          )
        : savedDose;
    final doseHistory = _decodeList(
      decoded[_doseHistoryKey],
      DoseHistoryEntry.fromJson,
    )..sort((a, b) => b.date.compareTo(a.date));

    return StorageSnapshot(
      settings: settings,
      medicines: medicines,
      transfusions: transfusions,
      labs: labs,
      symptoms: symptoms,
      hospitalVisits: visits,
      medicineStocks: stocks,
      patientProfiles: profiles.isEmpty
          ? [PatientProfile.defaultProfile()]
          : profiles,
      bloodDonors: bloodDonors,
      growthRecords: growthRecords,
      medicalContactHistory: medicalContactHistory,
      baby: baby,
      doseStatus: doseStatus,
      doseHistory: doseHistory,
    );
  }

  void _quarantineCorruptValue(String key, String raw) {
    _plaintextCache.remove(key);
    _storedValueCache.remove(key);
    unawaited(
      Future.wait([
        _prefs.setString(
          '$key$_corruptSuffix.${DateTime.now().millisecondsSinceEpoch}',
          raw,
        ),
        _prefs.remove(key),
      ]),
    );
  }

  Future<void> runMaintenance({bool force = false}) async {
    final now = DateTime.now();
    final lastRun = DateTime.tryParse(
      _prefs.getString(_maintenanceLastRunKey) ?? '',
    );
    if (!force &&
        lastRun != null &&
        now.difference(lastRun) < _maintenanceInterval) {
      return;
    }
    await flushPendingWrites();
    await Future.wait([
      _trimNotificationLogs(),
      _pruneExpiredDoseCache(now),
      createRecoverySnapshot(),
      _pruneRecoveryKeys(now),
      _prefs.setString(_maintenanceLastRunKey, now.toIso8601String()),
    ]);
    _perfLog('maintenance complete');
  }

  Future<void> _trimNotificationLogs() async {
    final logs = getNotificationLogs();
    if (logs.length <= 100) return;
    await saveNotificationLogs(logs.take(100).toList());
  }

  Future<void> _pruneExpiredDoseCache(DateTime now) async {
    final status = getDoseStatusToday();
    final activeSnoozes = Map<String, String>.from(status.snoozedSlots)
      ..removeWhere((_, value) {
        final until = DateTime.tryParse(value);
        return until == null || until.isBefore(now);
      });
    if (activeSnoozes.length == status.snoozedSlots.length) return;
    await saveDoseStatusToday(
      DailyDoseStatus(
        date: status.date,
        takenSlots: status.takenSlots,
        skippedSlots: status.skippedSlots,
        snoozedSlots: activeSnoozes,
      ),
    );
  }

  Future<void> _pruneRecoveryKeys(DateTime now) async {
    final deletes = <Future<void>>[];
    for (final key in _prefs.getKeys()) {
      if (key.endsWith(_backupSuffix)) {
        deletes.add(remove(key));
        continue;
      }
      final marker = '$_corruptSuffix.';
      final markerIndex = key.indexOf(marker);
      if (markerIndex == -1) continue;
      final timestamp = int.tryParse(
        key.substring(markerIndex + marker.length),
      );
      if (timestamp == null) continue;
      final age = now.difference(
        DateTime.fromMillisecondsSinceEpoch(timestamp),
      );
      if (age > const Duration(days: 14)) deletes.add(remove(key));
    }
    await Future.wait(deletes);
  }

  Future<void> remove(String key) async {
    _plaintextCache.remove(key);
    _storedValueCache.remove(key);
    await _prefs.remove(key);
  }

  List<Medicine> getMedicines() {
    final data =
        loadJson<List<Medicine>>(
          _medicinesKey,
          (json) =>
              _list(json).map(_map).nonNulls.map(Medicine.fromJson).toList(),
        ) ??
        <Medicine>[];
    data.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return data;
  }

  Future<void> saveMedicines(List<Medicine> medicines) =>
      saveJson(_medicinesKey, medicines.map((e) => e.toJson()).toList());

  List<Transfusion> getTransfusions() {
    final data =
        loadJson<List<Transfusion>>(
          _transfusionsKey,
          (json) =>
              _list(json).map(_map).nonNulls.map(Transfusion.fromJson).toList(),
        ) ??
        <Transfusion>[];
    data.sort((a, b) => b.date.compareTo(a.date));
    return data;
  }

  Future<void> saveTransfusions(List<Transfusion> transfusions) =>
      saveJson(_transfusionsKey, transfusions.map((e) => e.toJson()).toList());

  List<LabReport> getLabs() {
    final data =
        loadJson<List<LabReport>>(
          _labsKey,
          (json) =>
              _list(json).map(_map).nonNulls.map(LabReport.fromJson).toList(),
        ) ??
        <LabReport>[];
    data.sort((a, b) => b.date.compareTo(a.date));
    return data;
  }

  Future<void> saveLabs(List<LabReport> labs) =>
      saveJson(_labsKey, labs.map((e) => e.toJson()).toList());

  AppSettings getSettings() =>
      loadJson<AppSettings>(
        _settingsKey,
        (json) => AppSettings.fromJson(_map(json) ?? const {}),
      ) ??
      const AppSettings();

  Future<void> saveSettings(AppSettings settings) =>
      saveJson(_settingsKey, settings.toJson());

  BabyAgeProfile? getBaby() => loadJson<BabyAgeProfile>(
    _babyKey,
    (json) => BabyAgeProfile.fromJson(_map(json) ?? const {}),
  );

  Future<void> saveBaby(BabyAgeProfile baby) =>
      saveJson(_babyKey, baby.toJson());

  Future<void> clearBaby() => remove(_babyKey);

  TakenToday getTakenToday() {
    final saved = loadJson<TakenToday>(
      _takenKey,
      (json) => TakenToday.fromJson(_map(json) ?? const {}),
    );
    final today = isoDate(DateTime.now());
    if (saved == null || saved.date != today) return TakenToday.emptyToday();
    return saved;
  }

  Future<void> saveTakenToday(TakenToday taken) =>
      saveJson(_takenKey, taken.toJson());

  DailyDoseStatus getDoseStatusToday() {
    final saved = loadJson<DailyDoseStatus>(
      _doseStatusKey,
      (json) => DailyDoseStatus.fromJson(_map(json) ?? const {}),
    );
    final today = isoDate(DateTime.now());
    if (saved == null || saved.date != today) {
      final legacy = getTakenToday();
      return DailyDoseStatus(
        date: today,
        takenSlots: legacy.date == today ? legacy.slots : <String>{},
        skippedSlots: <String>{},
      );
    }
    return saved;
  }

  Future<void> saveDoseStatusToday(DailyDoseStatus status) async {
    final history = getDoseHistory();
    final withoutToday = history.where((entry) => entry.date != status.date);
    final updated = [DoseHistoryEntry.fromStatus(status), ...withoutToday]
      ..sort((a, b) => b.date.compareTo(a.date));
    final trimmed = updated.take(120).toList();
    await Future.wait([
      saveJson(_doseStatusKey, status.toJson()),
      saveTakenToday(TakenToday(date: status.date, slots: status.takenSlots)),
      saveDoseHistory(trimmed),
    ]);
  }

  /// Returns the dose status for the requested calendar day.
  ///
  /// For "today" this delegates to [getDoseStatusToday] so the live in-memory
  /// status (and legacy [TakenToday] migration) is honoured. For any other day
  /// the value is reconstructed from [getDoseHistory]; if no entry exists an
  /// empty status for that day is returned. This lets notification actions
  /// merge against the correct historical day (e.g. a dose snoozed across
  /// midnight) instead of starting from an empty "today".
  DailyDoseStatus getDoseStatusForDate(String date) {
    if (date == isoDate(DateTime.now())) return getDoseStatusToday();
    final entry = getDoseHistory()
        .where((entry) => entry.date == date)
        .firstOrNull;
    if (entry != null) {
      return DailyDoseStatus(
        date: entry.date,
        takenSlots: entry.takenSlots,
        skippedSlots: entry.skippedSlots,
        snoozedSlots: entry.snoozedSlots,
      );
    }
    return DailyDoseStatus(
      date: date,
      takenSlots: const <String>{},
      skippedSlots: const <String>{},
    );
  }

  /// Persists dose status for an arbitrary calendar day without disturbing the
  /// "today" pointer when [status.date] is not the current day.
  ///
  /// [saveDoseStatusToday] always writes the live [_doseStatusKey] and
  /// [_takenKey]; doing that for a past day would clobber today's status and
  /// make [getDoseStatusToday] return an empty day. This method updates only
  /// the matching history entry (or inserts one) and leaves today's live
  /// status untouched unless [status.date] is today.
  Future<void> saveDoseStatusForDate(DailyDoseStatus status) async {
    final today = isoDate(DateTime.now());
    final history = getDoseHistory();
    final withoutDate = history.where((entry) => entry.date != status.date);
    final updated = [DoseHistoryEntry.fromStatus(status), ...withoutDate]
      ..sort((a, b) => b.date.compareTo(a.date));
    final trimmed = updated.take(120).toList();

    final futures = <Future<void>>[saveDoseHistory(trimmed)];
    if (status.date == today) {
      futures.add(saveJson(_doseStatusKey, status.toJson()));
      futures.add(
        saveTakenToday(TakenToday(date: status.date, slots: status.takenSlots)),
      );
    }
    await Future.wait(futures);
  }

  List<DoseHistoryEntry> getDoseHistory() {
    final data =
        loadJson<List<DoseHistoryEntry>>(
          _doseHistoryKey,
          (json) => _list(
            json,
          ).map(_map).nonNulls.map(DoseHistoryEntry.fromJson).toList(),
        ) ??
        <DoseHistoryEntry>[];
    data.sort((a, b) => b.date.compareTo(a.date));
    return data;
  }

  Future<void> saveDoseHistory(List<DoseHistoryEntry> history) =>
      saveJson(_doseHistoryKey, history.map((e) => e.toJson()).toList());

  List<SymptomEntry> getSymptoms() {
    final data =
        loadJson<List<SymptomEntry>>(
          _symptomsKey,
          (json) => _list(
            json,
          ).map(_map).nonNulls.map(SymptomEntry.fromJson).toList(),
        ) ??
        <SymptomEntry>[];
    data.sort((a, b) => b.date.compareTo(a.date));
    return data;
  }

  Future<void> saveSymptoms(List<SymptomEntry> symptoms) =>
      saveJson(_symptomsKey, symptoms.map((e) => e.toJson()).toList());

  List<HospitalVisit> getHospitalVisits() {
    final data =
        loadJson<List<HospitalVisit>>(
          _hospitalVisitsKey,
          (json) => _list(
            json,
          ).map(_map).nonNulls.map(HospitalVisit.fromJson).toList(),
        ) ??
        <HospitalVisit>[];
    data.sort((a, b) => b.date.compareTo(a.date));
    return data;
  }

  Future<void> saveHospitalVisits(List<HospitalVisit> visits) =>
      saveJson(_hospitalVisitsKey, visits.map((e) => e.toJson()).toList());

  List<MedicineStock> getMedicineStocks() {
    return loadJson<List<MedicineStock>>(
          _medicineStocksKey,
          (json) => _list(
            json,
          ).map(_map).nonNulls.map(MedicineStock.fromJson).toList(),
        ) ??
        <MedicineStock>[];
  }

  Future<void> saveMedicineStocks(List<MedicineStock> stocks) =>
      saveJson(_medicineStocksKey, stocks.map((e) => e.toJson()).toList());

  List<PatientProfile> getPatientProfiles() {
    final data =
        loadJson<List<PatientProfile>>(
          _patientProfilesKey,
          (json) => _list(
            json,
          ).map(_map).nonNulls.map(PatientProfile.fromJson).toList(),
        ) ??
        <PatientProfile>[];
    return data.isEmpty ? [PatientProfile.defaultProfile()] : data;
  }

  Future<void> savePatientProfiles(List<PatientProfile> profiles) =>
      saveJson(_patientProfilesKey, profiles.map((e) => e.toJson()).toList());

  List<BloodDonor> getBloodDonors() {
    final data =
        loadJson<List<BloodDonor>>(
          _bloodDonorsKey,
          (json) =>
              _list(json).map(_map).nonNulls.map(BloodDonor.fromJson).toList(),
        ) ??
        <BloodDonor>[];
    data.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return data;
  }

  Future<void> saveBloodDonors(List<BloodDonor> donors) =>
      saveJson(_bloodDonorsKey, donors.map((e) => e.toJson()).toList());

  List<GrowthRecord> getGrowthRecords() {
    final data =
        loadJson<List<GrowthRecord>>(
          _growthRecordsKey,
          (json) => _list(
            json,
          ).map(_map).nonNulls.map(GrowthRecord.fromJson).toList(),
        ) ??
        <GrowthRecord>[];
    data.sort((a, b) => b.date.compareTo(a.date));
    return data;
  }

  Future<void> saveGrowthRecords(List<GrowthRecord> records) =>
      saveJson(_growthRecordsKey, records.map((e) => e.toJson()).toList());

  List<MedicalContactHistory> getMedicalContactHistory() {
    final data =
        loadJson<List<MedicalContactHistory>>(
          _medicalContactHistoryKey,
          (json) => _list(
            json,
          ).map(_map).nonNulls.map(MedicalContactHistory.fromJson).toList(),
        ) ??
        <MedicalContactHistory>[];
    data.sort((a, b) => b.lastSelectedAt.compareTo(a.lastSelectedAt));
    return data;
  }

  Future<void> saveMedicalContactHistory(List<MedicalContactHistory> history) =>
      saveJson(
        _medicalContactHistoryKey,
        history.map((entry) => entry.toJson()).toList(),
      );

  Future<void> recordMedicalContactSelection(
    MedicalContactType type,
    String rawValue,
  ) async {
    final value = rawValue.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (value.isEmpty) return;
    final history = getMedicalContactHistory();
    final key = value.toLowerCase();
    final index = history.indexWhere(
      (entry) => entry.type == type && entry.value.toLowerCase() == key,
    );
    if (index == -1) {
      history.insert(
        0,
        MedicalContactHistory(
          type: type,
          value: value,
          count: 1,
          lastSelectedAt: DateTime.now(),
        ),
      );
    } else {
      final current = history[index];
      history[index] = current.copyWith(
        value: value,
        count: current.count + 1,
        lastSelectedAt: DateTime.now(),
      );
    }
    history.sort((a, b) => b.lastSelectedAt.compareTo(a.lastSelectedAt));
    await saveMedicalContactHistory(history.take(120).toList());
  }

  Future<void> saveIntelligenceCache(
    String patientId,
    CareIntelligenceSnapshot snapshot,
  ) async {
    await initialize();
    await _writeEncryptedValue(
      _scopedCacheKey(patientId),
      jsonEncode(snapshot.toCacheJson()),
    );
  }

  CareIntelligenceSnapshot? getIntelligenceCache(String patientId) {
    final raw = _plaintextCache[_scopedCacheKey(patientId)];
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final snapshot = CareIntelligenceSnapshot.fromCacheJson(
        Map<String, dynamic>.from(json),
      );
      return snapshot.patientId == patientId ? snapshot : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> createRecoverySnapshot() async {
    await initialize();
    final compact = {
      'createdAt': DateTime.now().toIso8601String(),
      'version': 2,
      'settings': getSettings().toJson(),
      'medicines': getMedicines().take(80).map((e) => e.toJson()).toList(),
      'transfusions': getTransfusions()
          .take(80)
          .map((e) => e.toJson())
          .toList(),
      'labs': getLabs().take(80).map((e) => e.toJson()).toList(),
      'doseHistory': getDoseHistory().take(60).map((e) => e.toJson()).toList(),
      'symptoms': getSymptoms().take(80).map((e) => e.toJson()).toList(),
      'patientProfiles': getPatientProfiles().map((e) => e.toJson()).toList(),
      'bloodDonors': getBloodDonors().take(80).map((e) => e.toJson()).toList(),
      'growthRecords': getGrowthRecords()
          .take(80)
          .map((e) => e.toJson())
          .toList(),
    };
    await _writeEncryptedValue(_recoverySnapshotKey, jsonEncode(compact));
  }

  Map<String, dynamic>? getRecoverySnapshot() {
    final raw = _plaintextCache[_recoverySnapshotKey];
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      return json is Map ? Map<String, dynamic>.from(json) : null;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> exportBackup() => {
    'exportedAt': DateTime.now().toIso8601String(),
    'version': 1,
    'settings': getSettings().toJson(),
    'medicines': getMedicines().map((e) => e.toJson()).toList(),
    'transfusions': getTransfusions().map((e) => e.toJson()).toList(),
    'labs': getLabs().map((e) => e.toJson()).toList(),
    'baby': getBaby()?.toJson(),
    'doseStatus': getDoseStatusToday().toJson(),
    'doseHistory': getDoseHistory().map((e) => e.toJson()).toList(),
    'medicalContactHistory': getMedicalContactHistory()
        .map((e) => e.toJson())
        .toList(),
    'symptoms': getSymptoms().map((e) => e.toJson()).toList(),
    'hospitalVisits': getHospitalVisits().map((e) => e.toJson()).toList(),
    'medicineStocks': getMedicineStocks().map((e) => e.toJson()).toList(),
    'patientProfiles': getPatientProfiles().map((e) => e.toJson()).toList(),
    'bloodDonors': getBloodDonors().map((e) => e.toJson()).toList(),
    'growthRecords': getGrowthRecords().map((e) => e.toJson()).toList(),
  };

  Future<void> importBackup(Map<String, dynamic> backup) async {
    // Capture current state for rollback on failure
    final rollbackSnapshot = exportBackup();
    var writesStarted = false;
    try {
      // Validate all incoming data first (parse without writing)
      final settings = _map(backup['settings']);
      if (settings != null) AppSettings.fromJson(settings); // validate

      List<Medicine>? medicines;
      if (backup['medicines'] is List) {
        medicines = _list(
          backup['medicines'],
        ).map(_map).nonNulls.map(Medicine.fromJson).toList();
      }

      List<Transfusion>? transfusions;
      if (backup.containsKey('transfusions')) {
        transfusions = _decodeMedicalImportRecords(
          backup['transfusions'],
          recordType: 'Transfusion',
          fromJson: Transfusion.fromJson,
          recordId: (record) => record.id,
        );
      }

      List<LabReport>? labs;
      if (backup.containsKey('labs')) {
        labs = _decodeMedicalImportRecords(
          backup['labs'],
          recordType: 'Lab report',
          fromJson: LabReport.fromJson,
          recordId: (record) => record.id,
        );
      }

      BabyAgeProfile? baby;
      final babyMap = _map(backup['baby']);
      if (babyMap != null) baby = BabyAgeProfile.fromJson(babyMap);

      DailyDoseStatus? doseStatus;
      final doseMap = _map(backup['doseStatus']);
      if (doseMap != null) doseStatus = DailyDoseStatus.fromJson(doseMap);

      List<DoseHistoryEntry>? doseHistory;
      if (backup['doseHistory'] is List) {
        doseHistory = _list(
          backup['doseHistory'],
        ).map(_map).nonNulls.map(DoseHistoryEntry.fromJson).toList();
      }

      List<MedicalContactHistory>? medicalContacts;
      if (backup['medicalContactHistory'] is List) {
        medicalContacts = _list(
          backup['medicalContactHistory'],
        ).map(_map).nonNulls.map(MedicalContactHistory.fromJson).toList();
      }

      List<SymptomEntry>? symptoms;
      if (backup['symptoms'] is List) {
        symptoms = _list(
          backup['symptoms'],
        ).map(_map).nonNulls.map(SymptomEntry.fromJson).toList();
      }

      List<HospitalVisit>? visits;
      if (backup['hospitalVisits'] is List) {
        visits = _list(
          backup['hospitalVisits'],
        ).map(_map).nonNulls.map(HospitalVisit.fromJson).toList();
      }

      List<MedicineStock>? stocks;
      if (backup['medicineStocks'] is List) {
        stocks = _list(
          backup['medicineStocks'],
        ).map(_map).nonNulls.map(MedicineStock.fromJson).toList();
      }

      List<PatientProfile>? profiles;
      if (backup['patientProfiles'] is List) {
        final seenPatientIds = <String>{};
        profiles = _list(backup['patientProfiles'])
            .map(_map)
            .nonNulls
            .map(PatientProfile.fromJson)
            .map((profile) {
              final existing = profile.patientId.trim();
              if (existing.isNotEmpty &&
                  !isLegacyLongPatientId(existing) &&
                  seenPatientIds.add(existing)) {
                return profile;
              }
              var attempt = 0;
              String id;
              do {
                id = isLegacyLongPatientId(existing)
                    ? migrateLegacyPatientId(
                        existing,
                        collisionAttempt: attempt++,
                      )
                    : generatePatientId();
              } while (!seenPatientIds.add(id));
              return profile.copyWith(patientId: id);
            })
            .toList();
      }

      List<BloodDonor>? donors;
      if (backup['bloodDonors'] is List) {
        donors = _list(
          backup['bloodDonors'],
        ).map(_map).nonNulls.map(BloodDonor.fromJson).toList();
      }

      List<GrowthRecord>? growth;
      if (backup['growthRecords'] is List) {
        growth = _list(
          backup['growthRecords'],
        ).map(_map).nonNulls.map(GrowthRecord.fromJson).toList();
      }

      // All validation passed — now write everything
      writesStarted = true;
      if (settings != null) await saveSettings(AppSettings.fromJson(settings));
      if (medicines != null) await saveMedicines(medicines);
      if (transfusions != null) await saveTransfusions(transfusions);
      if (labs != null) await saveLabs(labs);
      if (baby != null) await saveBaby(baby);
      if (doseStatus != null) await saveDoseStatusToday(doseStatus);
      if (doseHistory != null) await saveDoseHistory(doseHistory);
      if (medicalContacts != null) {
        await saveMedicalContactHistory(medicalContacts);
      }
      if (symptoms != null) await saveSymptoms(symptoms);
      if (visits != null) await saveHospitalVisits(visits);
      if (stocks != null) await saveMedicineStocks(stocks);
      if (profiles != null) await savePatientProfiles(profiles);
      if (donors != null) await saveBloodDonors(donors);
      if (growth != null) await saveGrowthRecords(growth);
    } catch (e) {
      // Parsing and validation happen before writes. Only restore the snapshot
      // if a persistence operation started and may have partially committed.
      if (writesStarted) await importBackup(rollbackSnapshot);
      rethrow;
    }
  }

  List<NotificationLog> getNotificationLogs() {
    final data =
        loadJson<List<NotificationLog>>(
          _notificationLogsKey,
          (json) => _list(
            json,
          ).map(_map).nonNulls.map(NotificationLog.fromJson).toList(),
        ) ??
        <NotificationLog>[];
    data.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return data;
  }

  Future<void> saveNotificationLogs(List<NotificationLog> logs) =>
      saveJson(_notificationLogsKey, logs.map((e) => e.toJson()).toList());

  Future<void> addNotificationLog(NotificationLog log) async {
    final logs = getNotificationLogs();
    logs.add(log);
    final trimmed = logs.take(100).toList();
    await saveNotificationLogs(trimmed);
  }

  Future<void> updateNotificationLog(NotificationLog log) async {
    final logs = getNotificationLogs();
    final index = logs.indexWhere((l) => l.id == log.id);
    if (index != -1) {
      logs[index] = log;
      await saveNotificationLogs(logs);
    }
  }

  DateTime? getLastNotificationTime() {
    final raw = _prefs.getString(_lastNotificationTimeKey);
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  Future<void> setLastNotificationTime(DateTime time) =>
      _prefs.setString(_lastNotificationTimeKey, time.toIso8601String());

  int getNotificationCount() => _prefs.getInt(_notificationCountKey) ?? 0;

  Future<void> incrementNotificationCount() =>
      _prefs.setInt(_notificationCountKey, getNotificationCount() + 1);

  Future<void> resetNotificationCount() =>
      _prefs.setInt(_notificationCountKey, 0);

  bool getPermissionOnboardingCompleted() =>
      _prefs.getBool(_permissionOnboardingKey) ?? false;

  Future<void> setPermissionOnboardingCompleted(bool value) =>
      _prefs.setBool(_permissionOnboardingKey, value);

  DateTime? getLastPermissionCheckTime() {
    final raw = _prefs.getString(_lastPermissionCheckKey);
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  Future<void> setLastPermissionCheckTime(DateTime time) =>
      _prefs.setString(_lastPermissionCheckKey, time.toIso8601String());

  bool? getCachedNotificationPermission() =>
      _prefs.getBool(_notificationPermissionGrantedKey);

  Future<void> setCachedNotificationPermission(bool granted) =>
      _prefs.setBool(_notificationPermissionGrantedKey, granted);

  bool? getCachedExactAlarmPermission() =>
      _prefs.getBool(_exactAlarmPermissionGrantedKey);

  Future<void> setCachedExactAlarmPermission(bool granted) =>
      _prefs.setBool(_exactAlarmPermissionGrantedKey, granted);

  Future<void> clearPermissionCache() async {
    await Future.wait([
      remove(_notificationPermissionGrantedKey),
      remove(_exactAlarmPermissionGrantedKey),
    ]);
  }

  Future<void> clearAllData() async {
    await flushPendingWrites();
    // Clear every ThalCare-owned key, including primary values, rolling backup
    // copies, corrupt-value quarantine entries, recovery data, profiles,
    // notification state, and cloud-backup metadata.
    final ownedKeys = _prefs
        .getKeys()
        .where((key) => key.startsWith('thalcare_'))
        .toList(growable: false);
    await Future.wait(ownedKeys.map(_prefs.remove));
    _plaintextCache.clear();
    _storedValueCache.clear();
  }

  String _scopedCacheKey(String patientId) =>
      '$_intelligenceCachePrefix.${_safeKey(patientId)}';

  String _safeKey(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');

  String _cacheSeed() {
    var seed = _prefs.getString(_analyticsCacheSeedKey);
    if (seed == null) {
      seed = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      unawaited(_prefs.setString(_analyticsCacheSeedKey, seed));
    }
    return seed;
  }

  String _decodePrivateCache(String scope, String value) {
    final bytes = base64Url.decode(value);
    final key = utf8.encode('${_cacheSeed()}|$scope');
    final out = List<int>.generate(
      bytes.length,
      (i) => bytes[i] ^ key[i % key.length],
      growable: false,
    );
    return utf8.decode(out);
  }
}

void _perfLog(String message) {
  if (kDebugMode) debugPrint('[StorageService][perf] $message');
}

class StorageSnapshot {
  const StorageSnapshot({
    required this.settings,
    required this.medicines,
    required this.transfusions,
    required this.labs,
    required this.symptoms,
    required this.hospitalVisits,
    required this.medicineStocks,
    required this.patientProfiles,
    required this.bloodDonors,
    required this.growthRecords,
    required this.medicalContactHistory,
    required this.doseStatus,
    required this.doseHistory,
    this.baby,
  });

  final AppSettings settings;
  final List<Medicine> medicines;
  final List<Transfusion> transfusions;
  final List<LabReport> labs;
  final List<SymptomEntry> symptoms;
  final List<HospitalVisit> hospitalVisits;
  final List<MedicineStock> medicineStocks;
  final List<PatientProfile> patientProfiles;
  final List<BloodDonor> bloodDonors;
  final List<GrowthRecord> growthRecords;
  final List<MedicalContactHistory> medicalContactHistory;
  final BabyAgeProfile? baby;
  final DailyDoseStatus doseStatus;
  final List<DoseHistoryEntry> doseHistory;
}

T _decodeOrDefault<T>(
  Object? json,
  T Function() fallback,
  T Function(Object? json) decode,
) {
  try {
    if (json == null || _isDecodeFailure(json)) return fallback();
    return decode(json);
  } catch (_) {
    return fallback();
  }
}

T? _decodeNullable<T>(Object? json, T Function(Object? json) decode) {
  try {
    if (json == null || _isDecodeFailure(json)) return null;
    return decode(json);
  } catch (_) {
    return null;
  }
}

List<T> _decodeList<T>(
  Object? json,
  T Function(Map<String, dynamic> json) decode,
) {
  try {
    if (json is! List) return <T>[];
    return json.map(_map).nonNulls.map(decode).toList();
  } catch (_) {
    return <T>[];
  }
}

List<T> _decodeMedicalImportRecords<T>(
  Object? value, {
  required String recordType,
  required T Function(Map<String, dynamic>) fromJson,
  required String Function(T) recordId,
}) {
  if (value is! List) {
    throw FormatException('$recordType records must be a list.');
  }
  final records = <T>[];
  final identifiers = <String>{};
  for (var index = 0; index < value.length; index++) {
    final entry = value[index];
    if (entry is! Map) {
      throw FormatException('$recordType record ${index + 1} is invalid.');
    }
    final Map<String, dynamic> json;
    try {
      json = Map<String, dynamic>.from(entry);
    } catch (_) {
      throw FormatException('$recordType record ${index + 1} is invalid.');
    }
    final record = fromJson(json);
    final identifier = recordId(record).trim();
    if (!identifiers.add(identifier)) {
      throw FormatException(
        '$recordType records contain a duplicate record ID.',
      );
    }
    records.add(record);
  }
  return records;
}

String _encodeJsonIsolate(Object? value) => jsonEncode(value);

Map<String, Object?> _decodeJsonMapIsolate(Map<String, String?> values) {
  final result = <String, Object?>{};
  for (final entry in values.entries) {
    final raw = entry.value;
    if (raw == null) {
      result[entry.key] = null;
      continue;
    }
    try {
      result[entry.key] = jsonDecode(raw);
    } catch (e) {
      result[entry.key] = {'__decodeFailure': e.toString()};
    }
  }
  return result;
}

bool _isDecodeFailure(Object? value) =>
    value is Map && value.containsKey('__decodeFailure');

List<dynamic> _list(dynamic value) => value is List ? value : const [];

Map<String, dynamic>? _map(dynamic value) {
  if (value is! Map) return null;
  final result = <String, dynamic>{};
  for (final entry in value.entries) {
    result[entry.key.toString()] = entry.value;
  }
  return result;
}
