import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;

const _patientIdAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
final _legacyPatientIdPattern = RegExp(
  r'^TC-P-(?:[A-F0-9]{8}-){3}[A-F0-9]{8}$',
  caseSensitive: false,
);

/// Non-identifying, 50-bit secure random patient ID. It never derives from
/// personal or medical data and is safe to retain across devices/backups.
String generatePatientId() {
  final random = Random.secure();
  return 'TC-P-${List.generate(10, (_) => _patientIdAlphabet[random.nextInt(_patientIdAlphabet.length)]).join()}';
}

bool isLegacyLongPatientId(String patientId) =>
    _legacyPatientIdPattern.hasMatch(patientId.trim());

/// Deterministically migrates an old non-identifying random ID. This keeps the
/// same result when an older encrypted backup is restored on another device.
String migrateLegacyPatientId(String legacyId, {int collisionAttempt = 0}) {
  final source = collisionAttempt == 0
      ? legacyId.trim().toUpperCase()
      : '${legacyId.trim().toUpperCase()}#$collisionAttempt';
  final digest = crypto.sha256.convert(utf8.encode(source)).bytes;
  var bits = 0;
  var value = 0;
  var index = 0;
  final code = StringBuffer();
  while (code.length < 10) {
    while (bits < 5) {
      value = (value << 8) | digest[index++];
      bits += 8;
    }
    bits -= 5;
    code.write(_patientIdAlphabet[(value >> bits) & 31]);
  }
  return 'TC-P-$code';
}

class Medicine {
  const Medicine({
    required this.id,
    required this.name,
    required this.dosage,
    required this.frequency,
    required this.times,
    required this.color,
    required this.notes,
    required this.enabled,
    required this.createdAt,
    this.weeklySchedule = const [],
  });

  final String id;
  final String name;
  final String dosage;
  final String frequency;
  final List<String> times;
  final int color;
  final String notes;
  final bool enabled;
  final DateTime createdAt;

  /// Selected weekday/time pairs used only by the Custom Weekly frequency.
  /// DateTime weekday values are used (Monday = 1, Sunday = 7).
  final List<WeeklyReminderSlot> weeklySchedule;

  Medicine copyWith({
    String? id,
    String? name,
    String? dosage,
    String? frequency,
    List<String>? times,
    int? color,
    String? notes,
    bool? enabled,
    DateTime? createdAt,
    List<WeeklyReminderSlot>? weeklySchedule,
  }) {
    return Medicine(
      id: id ?? this.id,
      name: name ?? this.name,
      dosage: dosage ?? this.dosage,
      frequency: frequency ?? this.frequency,
      times: times ?? this.times,
      color: color ?? this.color,
      notes: notes ?? this.notes,
      enabled: enabled ?? this.enabled,
      createdAt: createdAt ?? this.createdAt,
      weeklySchedule: weeklySchedule ?? this.weeklySchedule,
    );
  }

  factory Medicine.fromJson(Map<String, dynamic> json) => Medicine(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    dosage: json['dosage'] as String? ?? '',
    frequency: json['frequency'] as String? ?? 'Once daily',
    times: (json['times'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(),
    color: _parseColor(json['color'], 0xFF059669),
    notes: json['notes'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    weeklySchedule: (json['weeklySchedule'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => WeeklyReminderSlot.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'dosage': dosage,
    'frequency': frequency,
    'times': times,
    'color': color,
    'notes': notes,
    'enabled': enabled,
    'createdAt': createdAt.toIso8601String(),
    'weeklySchedule': weeklySchedule.map((e) => e.toJson()).toList(),
  };
}

/// One weekly medicine reminder. Kept separate from [Medicine.times] so old
/// daily schedules remain fully backwards compatible.
class WeeklyReminderSlot {
  const WeeklyReminderSlot({required this.weekday, required this.time});

  final int weekday;
  final String time;

  WeeklyReminderSlot copyWith({int? weekday, String? time}) =>
      WeeklyReminderSlot(
        weekday: weekday ?? this.weekday,
        time: time ?? this.time,
      );

  factory WeeklyReminderSlot.fromJson(Map<String, dynamic> json) =>
      WeeklyReminderSlot(
        weekday: (json['weekday'] as num?)?.toInt() ?? 0,
        time: json['time'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {'weekday': weekday, 'time': time};
}

class Transfusion {
  const Transfusion({
    required this.id,
    required this.date,
    this.nextDate,
    required this.hemoglobin,
    required this.bloodType,
    required this.volume,
    required this.hospital,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final DateTime date;
  final DateTime? nextDate;
  final double hemoglobin;
  final String bloodType;
  final int volume;
  final String hospital;
  final String notes;
  final DateTime createdAt;

  Transfusion copyWith({
    String? id,
    DateTime? date,
    DateTime? nextDate,
    bool clearNextDate = false,
    double? hemoglobin,
    String? bloodType,
    int? volume,
    String? hospital,
    String? notes,
    DateTime? createdAt,
  }) {
    return Transfusion(
      id: id ?? this.id,
      date: date ?? this.date,
      nextDate: clearNextDate ? null : nextDate ?? this.nextDate,
      hemoglobin: hemoglobin ?? this.hemoglobin,
      bloodType: bloodType ?? this.bloodType,
      volume: volume ?? this.volume,
      hospital: hospital ?? this.hospital,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory Transfusion.fromJson(Map<String, dynamic> json) {
    final nextDateValue = json['nextDate'];
    final createdAtValue = json['createdAt'];
    return Transfusion(
      id: _requiredMedicalRecordId(json, 'Transfusion'),
      date: _requiredMedicalDate(json['date'], 'Transfusion date'),
      nextDate: nextDateValue == null || nextDateValue == ''
          ? null
          : _requiredMedicalDate(nextDateValue, 'Next transfusion date'),
      hemoglobin: _requiredMedicalNumber(
        json['hemoglobin'],
        'Transfusion hemoglobin',
      ).toDouble(),
      bloodType: json['bloodType'] as String? ?? '',
      volume: _requiredMedicalNumber(
        json['volume'],
        'Transfusion volume',
      ).round(),
      hospital: json['hospital'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      // Older valid backups may omit this metadata field.
      createdAt: createdAtValue == null || createdAtValue == ''
          ? DateTime.now()
          : _requiredMedicalDate(
              createdAtValue,
              'Transfusion record timestamp',
            ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': isoDate(date),
    'nextDate': nextDate == null ? null : isoDate(nextDate!),
    'hemoglobin': hemoglobin,
    'bloodType': bloodType,
    'volume': volume,
    'hospital': hospital,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
  };
}

class LabReport {
  const LabReport({
    required this.id,
    required this.date,
    required this.hemoglobin,
    this.ferritin,
    this.wbc,
    this.platelets,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final DateTime date;
  final double hemoglobin;
  final double? ferritin;
  final double? wbc;
  final int? platelets;
  final String notes;
  final DateTime createdAt;

  LabReport copyWith({
    String? id,
    DateTime? date,
    double? hemoglobin,
    double? ferritin,
    double? wbc,
    int? platelets,
    String? notes,
    DateTime? createdAt,
  }) {
    return LabReport(
      id: id ?? this.id,
      date: date ?? this.date,
      hemoglobin: hemoglobin ?? this.hemoglobin,
      ferritin: ferritin ?? this.ferritin,
      wbc: wbc ?? this.wbc,
      platelets: platelets ?? this.platelets,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory LabReport.fromJson(Map<String, dynamic> json) {
    final createdAtValue = json['createdAt'];
    return LabReport(
      id: _requiredMedicalRecordId(json, 'Lab report'),
      date: _requiredMedicalDate(json['date'], 'Lab report date'),
      hemoglobin: _requiredMedicalNumber(
        json['hemoglobin'],
        'Lab report hemoglobin',
      ).toDouble(),
      ferritin: _optionalMedicalNumber(
        json['ferritin'],
        'Ferritin',
      )?.toDouble(),
      wbc: _optionalMedicalNumber(json['wbc'], 'WBC')?.toDouble(),
      platelets: _optionalMedicalNumber(
        json['platelets'],
        'Platelets',
      )?.round(),
      notes: json['notes'] as String? ?? '',
      // Older valid backups may omit this metadata field.
      createdAt: createdAtValue == null || createdAtValue == ''
          ? DateTime.now()
          : _requiredMedicalDate(createdAtValue, 'Lab report timestamp'),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': isoDate(date),
    'hemoglobin': hemoglobin,
    'ferritin': ferritin,
    'wbc': wbc,
    'platelets': platelets,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
  };
}

class AppSettings {
  const AppSettings({
    this.patientName = '',
    this.dateOfBirth = '',
    this.gender = '',
    this.bloodType = '',
    this.condition = '',
    this.patientPhotoPath = '',
    this.doctorName = '',
    this.hospitalName = '',
    this.contactPhone = '',
    this.transfusionThreshold = 28,
    this.alertDaysBefore = 3,
    this.notificationsEnabled = false,
    this.reminderSound = true,
    this.caregiverMode = false,
    this.doctorShareMode = false,
    this.userNextExpectedDate,
    this.userCycleIntervalDays,
  });

  final String patientName;
  final String dateOfBirth;
  final String gender;
  final String bloodType;
  final String condition;
  final String patientPhotoPath;
  final String doctorName;
  final String hospitalName;
  final String contactPhone;
  final int transfusionThreshold;
  final int alertDaysBefore;
  final bool notificationsEnabled;
  final bool reminderSound;
  final bool caregiverMode;
  final bool doctorShareMode;
  final DateTime? userNextExpectedDate;
  final int? userCycleIntervalDays;

  AppSettings copyWith({
    String? patientName,
    String? dateOfBirth,
    String? gender,
    String? bloodType,
    String? condition,
    String? patientPhotoPath,
    String? doctorName,
    String? hospitalName,
    String? contactPhone,
    int? transfusionThreshold,
    int? alertDaysBefore,
    bool? notificationsEnabled,
    bool? reminderSound,
    bool? caregiverMode,
    bool? doctorShareMode,
    DateTime? userNextExpectedDate,
    bool clearUserNextExpectedDate = false,
    int? userCycleIntervalDays,
    bool clearUserCycleIntervalDays = false,
  }) {
    return AppSettings(
      patientName: patientName ?? this.patientName,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      gender: gender ?? this.gender,
      bloodType: bloodType ?? this.bloodType,
      condition: condition ?? this.condition,
      patientPhotoPath: patientPhotoPath ?? this.patientPhotoPath,
      doctorName: doctorName ?? this.doctorName,
      hospitalName: hospitalName ?? this.hospitalName,
      contactPhone: contactPhone ?? this.contactPhone,
      transfusionThreshold: transfusionThreshold ?? this.transfusionThreshold,
      alertDaysBefore: alertDaysBefore ?? this.alertDaysBefore,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      reminderSound: reminderSound ?? this.reminderSound,
      caregiverMode: caregiverMode ?? this.caregiverMode,
      doctorShareMode: doctorShareMode ?? this.doctorShareMode,
      userNextExpectedDate: clearUserNextExpectedDate
          ? null
          : userNextExpectedDate ?? this.userNextExpectedDate,
      userCycleIntervalDays: clearUserCycleIntervalDays
          ? null
          : userCycleIntervalDays ?? this.userCycleIntervalDays,
    );
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    patientName: json['patientName'] as String? ?? '',
    dateOfBirth: json['dateOfBirth'] as String? ?? '',
    gender: json['gender'] as String? ?? '',
    bloodType: json['bloodType'] as String? ?? '',
    condition: json['condition'] as String? ?? '',
    patientPhotoPath: json['patientPhotoPath'] as String? ?? '',
    doctorName: json['doctorName'] as String? ?? '',
    hospitalName: json['hospitalName'] as String? ?? '',
    contactPhone: json['contactPhone'] as String? ?? '',
    transfusionThreshold: _num(
      json['transfusionThreshold'],
      fallback: 28,
    ).round(),
    alertDaysBefore: _num(json['alertDaysBefore'], fallback: 3).round(),
    notificationsEnabled: json['notificationsEnabled'] as bool? ?? false,
    reminderSound: json['reminderSound'] as bool? ?? true,
    caregiverMode: json['caregiverMode'] as bool? ?? false,
    doctorShareMode: json['doctorShareMode'] as bool? ?? false,
    userNextExpectedDate: json['userNextExpectedDate'] == null
        ? null
        : DateTime.tryParse(json['userNextExpectedDate'] as String? ?? ''),
    userCycleIntervalDays: json['userCycleIntervalDays'] == null
        ? null
        : _num(json['userCycleIntervalDays']).round(),
  );

  Map<String, dynamic> toJson() => {
    'patientName': patientName,
    'dateOfBirth': dateOfBirth,
    'gender': gender,
    'bloodType': bloodType,
    'condition': condition,
    'patientPhotoPath': patientPhotoPath,
    'doctorName': doctorName,
    'hospitalName': hospitalName,
    'contactPhone': contactPhone,
    'transfusionThreshold': transfusionThreshold,
    'alertDaysBefore': alertDaysBefore,
    'notificationsEnabled': notificationsEnabled,
    'reminderSound': reminderSound,
    'caregiverMode': caregiverMode,
    'doctorShareMode': doctorShareMode,
    'userNextExpectedDate': userNextExpectedDate == null
        ? null
        : isoDate(userNextExpectedDate!),
    'userCycleIntervalDays': userCycleIntervalDays,
  };
}

class BabyAgeProfile {
  const BabyAgeProfile({
    required this.name,
    required this.birthDate,
    required this.savedAt,
  });

  final String name;
  final DateTime birthDate;
  final DateTime savedAt;

  factory BabyAgeProfile.fromJson(Map<String, dynamic> json) => BabyAgeProfile(
    name: json['name'] as String? ?? 'Baby',
    birthDate:
        DateTime.tryParse(json['birthDate'] as String? ?? '') ?? DateTime.now(),
    savedAt:
        DateTime.tryParse(json['savedAt'] as String? ?? '') ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'birthDate': isoDate(birthDate),
    'savedAt': savedAt.toIso8601String(),
  };
}

class PatientProfile {
  const PatientProfile({
    required this.id,
    required this.name,
    required this.createdAt,
    this.isDefault = false,
    this.relationship = 'Self',
    this.lastOpenedAt,
    this.patientId = '',
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final bool isDefault;
  final String relationship;
  final DateTime? lastOpenedAt;

  /// Stable public identifier for reports and sharing; distinct from [id].
  final String patientId;

  factory PatientProfile.defaultProfile() => PatientProfile(
    id: 'default',
    name: 'Primary Patient',
    createdAt: DateTime(2026),
    isDefault: true,
    lastOpenedAt: DateTime(2026),
    // Migration assigns and persists a secure public ID on first load.
    patientId: '',
  );

  PatientProfile copyWith({
    String? id,
    String? name,
    DateTime? createdAt,
    bool? isDefault,
    String? relationship,
    DateTime? lastOpenedAt,
    String? patientId,
  }) {
    return PatientProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      isDefault: isDefault ?? this.isDefault,
      relationship: relationship ?? this.relationship,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      patientId: patientId ?? this.patientId,
    );
  }

  factory PatientProfile.fromJson(Map<String, dynamic> json) => PatientProfile(
    id: json['id'] as String? ?? 'default',
    name: json['name'] as String? ?? 'Primary Patient',
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime(2026),
    isDefault: json['isDefault'] as bool? ?? false,
    relationship: json['relationship'] as String? ?? 'Self',
    lastOpenedAt: DateTime.tryParse(json['lastOpenedAt'] as String? ?? ''),
    patientId: json['patientId'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toIso8601String(),
    'isDefault': isDefault,
    'relationship': relationship,
    'lastOpenedAt': lastOpenedAt?.toIso8601String(),
    'patientId': patientId,
  };
}

class BloodDonor {
  const BloodDonor({
    required this.id,
    required this.name,
    required this.bloodType,
    required this.phone,
    required this.createdAt,
    this.lastDonationDate,
    this.notes = '',
    this.available = true,
  });

  final String id;
  final String name;
  final String bloodType;
  final String phone;
  final DateTime createdAt;
  final DateTime? lastDonationDate;
  final String notes;
  final bool available;

  BloodDonor copyWith({
    String? id,
    String? name,
    String? bloodType,
    String? phone,
    DateTime? createdAt,
    DateTime? lastDonationDate,
    bool clearLastDonationDate = false,
    String? notes,
    bool? available,
  }) {
    return BloodDonor(
      id: id ?? this.id,
      name: name ?? this.name,
      bloodType: bloodType ?? this.bloodType,
      phone: phone ?? this.phone,
      createdAt: createdAt ?? this.createdAt,
      lastDonationDate: clearLastDonationDate
          ? null
          : lastDonationDate ?? this.lastDonationDate,
      notes: notes ?? this.notes,
      available: available ?? this.available,
    );
  }

  int daysSinceDonation({DateTime? now}) =>
      lastDonationDate == null ? 9999 : daysSince(lastDonationDate!, now: now);

  bool isLikelyEligible({DateTime? now}) =>
      available && daysSinceDonation(now: now) >= 90;

  factory BloodDonor.fromJson(Map<String, dynamic> json) => BloodDonor(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    bloodType: json['bloodType'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    lastDonationDate: DateTime.tryParse(
      json['lastDonationDate'] as String? ?? '',
    ),
    notes: json['notes'] as String? ?? '',
    available: json['available'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'bloodType': bloodType,
    'phone': phone,
    'createdAt': createdAt.toIso8601String(),
    'lastDonationDate': lastDonationDate == null
        ? null
        : isoDate(lastDonationDate!),
    'notes': notes,
    'available': available,
  };
}

class GrowthRecord {
  const GrowthRecord({
    required this.id,
    required this.date,
    this.weightKg,
    this.heightCm,
    this.notes = '',
    required this.createdAt,
  });

  final String id;
  final DateTime date;
  final double? weightKg;
  final double? heightCm;
  final String notes;
  final DateTime createdAt;

  GrowthRecord copyWith({
    String? id,
    DateTime? date,
    double? weightKg,
    double? heightCm,
    String? notes,
    DateTime? createdAt,
  }) {
    return GrowthRecord(
      id: id ?? this.id,
      date: date ?? this.date,
      weightKg: weightKg ?? this.weightKg,
      heightCm: heightCm ?? this.heightCm,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory GrowthRecord.fromJson(Map<String, dynamic> json) => GrowthRecord(
    id: json['id'] as String? ?? '',
    date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
    weightKg: json['weightKg'] == null
        ? null
        : _num(json['weightKg']).toDouble(),
    heightCm: json['heightCm'] == null
        ? null
        : _num(json['heightCm']).toDouble(),
    notes: json['notes'] as String? ?? '',
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': isoDate(date),
    'weightKg': weightKg,
    'heightCm': heightCm,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
  };
}

class MedicineStock {
  const MedicineStock({
    required this.medicineId,
    this.quantity = 0,
    this.refillThreshold = 5,
    this.updatedAt,
  });

  final String medicineId;
  final int quantity;
  final int refillThreshold;
  final DateTime? updatedAt;

  bool get isLow => quantity > 0 && quantity <= refillThreshold;

  MedicineStock copyWith({
    String? medicineId,
    int? quantity,
    int? refillThreshold,
    DateTime? updatedAt,
  }) {
    return MedicineStock(
      medicineId: medicineId ?? this.medicineId,
      quantity: quantity ?? this.quantity,
      refillThreshold: refillThreshold ?? this.refillThreshold,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory MedicineStock.fromJson(Map<String, dynamic> json) => MedicineStock(
    medicineId: json['medicineId'] as String? ?? '',
    quantity: _num(json['quantity']).round(),
    refillThreshold: _num(json['refillThreshold'], fallback: 5).round(),
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
  );

  Map<String, dynamic> toJson() => {
    'medicineId': medicineId,
    'quantity': quantity,
    'refillThreshold': refillThreshold,
    'updatedAt': updatedAt?.toIso8601String(),
  };
}

class SymptomEntry {
  const SymptomEntry({
    required this.id,
    required this.date,
    required this.symptoms,
    required this.severity,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final DateTime date;
  final List<String> symptoms;
  final int severity;
  final String notes;
  final DateTime createdAt;

  factory SymptomEntry.fromJson(Map<String, dynamic> json) => SymptomEntry(
    id: json['id'] as String? ?? '',
    date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
    symptoms: (json['symptoms'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(),
    severity: _num(json['severity']).round().clamp(0, 3),
    notes: json['notes'] as String? ?? '',
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': isoDate(date),
    'symptoms': symptoms,
    'severity': severity,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
  };
}

class HospitalVisit {
  const HospitalVisit({
    required this.id,
    required this.date,
    required this.hospital,
    required this.doctor,
    required this.reason,
    required this.notes,
    required this.createdAt,
    this.nextFollowUp,
  });

  final String id;
  final DateTime date;
  final String hospital;
  final String doctor;
  final String reason;
  final String notes;
  final DateTime createdAt;
  final DateTime? nextFollowUp;

  HospitalVisit copyWith({
    String? id,
    DateTime? date,
    String? hospital,
    String? doctor,
    String? reason,
    String? notes,
    DateTime? createdAt,
    DateTime? nextFollowUp,
    bool clearFollowUp = false,
  }) {
    return HospitalVisit(
      id: id ?? this.id,
      date: date ?? this.date,
      hospital: hospital ?? this.hospital,
      doctor: doctor ?? this.doctor,
      reason: reason ?? this.reason,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      nextFollowUp: clearFollowUp ? null : nextFollowUp ?? this.nextFollowUp,
    );
  }

  factory HospitalVisit.fromJson(Map<String, dynamic> json) => HospitalVisit(
    id: json['id'] as String? ?? '',
    date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
    hospital: json['hospital'] as String? ?? '',
    doctor: json['doctor'] as String? ?? '',
    reason: json['reason'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    nextFollowUp: DateTime.tryParse(json['nextFollowUp'] as String? ?? ''),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': isoDate(date),
    'hospital': hospital,
    'doctor': doctor,
    'reason': reason,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
    'nextFollowUp': nextFollowUp == null ? null : isoDate(nextFollowUp!),
  };
}

enum MedicalContactType { doctor, hospital }

class MedicalContactDirectoryEntry {
  const MedicalContactDirectoryEntry({
    required this.type,
    required this.name,
    required this.subtitle,
    required this.city,
    required this.keywords,
  });

  final MedicalContactType type;
  final String name;
  final String subtitle;
  final String city;
  final List<String> keywords;
}

class MedicalContactHistory {
  const MedicalContactHistory({
    required this.type,
    required this.value,
    required this.count,
    required this.lastSelectedAt,
  });

  final MedicalContactType type;
  final String value;
  final int count;
  final DateTime lastSelectedAt;

  MedicalContactHistory copyWith({
    MedicalContactType? type,
    String? value,
    int? count,
    DateTime? lastSelectedAt,
  }) {
    return MedicalContactHistory(
      type: type ?? this.type,
      value: value ?? this.value,
      count: count ?? this.count,
      lastSelectedAt: lastSelectedAt ?? this.lastSelectedAt,
    );
  }

  factory MedicalContactHistory.fromJson(Map<String, dynamic> json) =>
      MedicalContactHistory(
        type: MedicalContactType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => MedicalContactType.doctor,
        ),
        value: json['value'] as String? ?? '',
        count: _num(json['count']).round(),
        lastSelectedAt:
            DateTime.tryParse(json['lastSelectedAt'] as String? ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'value': value,
    'count': count,
    'lastSelectedAt': lastSelectedAt.toIso8601String(),
  };
}

class DailyDoseStatus {
  const DailyDoseStatus({
    required this.date,
    required this.takenSlots,
    required this.skippedSlots,
    this.snoozedSlots = const {},
  });

  final String date;
  final Set<String> takenSlots;
  final Set<String> skippedSlots;
  final Map<String, String> snoozedSlots;

  factory DailyDoseStatus.emptyToday() => DailyDoseStatus(
    date: isoDate(DateTime.now()),
    takenSlots: <String>{},
    skippedSlots: <String>{},
    snoozedSlots: const {},
  );

  factory DailyDoseStatus.fromJson(Map<String, dynamic> json) =>
      DailyDoseStatus(
        date: json['date'] as String? ?? isoDate(DateTime.now()),
        takenSlots: (json['takenSlots'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toSet(),
        skippedSlots: (json['skippedSlots'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toSet(),
        snoozedSlots:
            (json['snoozedSlots'] as Map<dynamic, dynamic>? ?? const {}).map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            ),
      );

  Map<String, dynamic> toJson() => {
    'date': date,
    'takenSlots': takenSlots.toList(),
    'skippedSlots': skippedSlots.toList(),
    'snoozedSlots': snoozedSlots,
  };
}

class DoseHistoryEntry {
  const DoseHistoryEntry({
    required this.date,
    required this.takenSlots,
    required this.skippedSlots,
    this.snoozedSlots = const {},
    required this.updatedAt,
  });

  final String date;
  final Set<String> takenSlots;
  final Set<String> skippedSlots;
  final Map<String, String> snoozedSlots;
  final DateTime updatedAt;

  factory DoseHistoryEntry.fromStatus(DailyDoseStatus status) =>
      DoseHistoryEntry(
        date: status.date,
        takenSlots: status.takenSlots,
        skippedSlots: status.skippedSlots,
        snoozedSlots: status.snoozedSlots,
        updatedAt: DateTime.now(),
      );

  factory DoseHistoryEntry.fromJson(
    Map<String, dynamic> json,
  ) => DoseHistoryEntry(
    date: json['date'] as String? ?? isoDate(DateTime.now()),
    takenSlots: (json['takenSlots'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toSet(),
    skippedSlots: (json['skippedSlots'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toSet(),
    snoozedSlots: (json['snoozedSlots'] as Map<dynamic, dynamic>? ?? const {})
        .map((key, value) => MapEntry(key.toString(), value.toString())),
    updatedAt:
        DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'date': date,
    'takenSlots': takenSlots.toList(),
    'skippedSlots': skippedSlots.toList(),
    'snoozedSlots': snoozedSlots,
    'updatedAt': updatedAt.toIso8601String(),
  };
}

enum CareUrgency { stable, approaching, dueSoon, delayed, criticalAttention }

enum IntelligenceConfidence { low, medium, high }

enum CycleTrend { unknown, stable, becomingMoreFrequent, becomingLessFrequent }

enum FerritinTrend { unknown, stable, rising, falling, elevatedRecently }

enum LowHbRiskLevel { unknown, low, moderate, elevated }

class CyclePrediction {
  const CyclePrediction({
    required this.expectedDate,
    required this.learnedIntervalDays,
    required this.averageIntervalDays,
    required this.confidence,
    required this.urgency,
    required this.progressPercent,
    required this.daysLeft,
    required this.trend,
    required this.irregular,
    this.anomalyDetected = false,
    this.confidenceDecayed = false,
    this.trackingGapDays = 0,
    required this.supportingRecords,
  });

  final DateTime expectedDate;
  final int learnedIntervalDays;
  final double averageIntervalDays;
  final IntelligenceConfidence confidence;
  final CareUrgency urgency;
  final double progressPercent;
  final int daysLeft;
  final CycleTrend trend;
  final bool irregular;
  final bool anomalyDetected;
  final bool confidenceDecayed;
  final int trackingGapDays;
  final int supportingRecords;
}

class AdherenceInsight {
  const AdherenceInsight({
    required this.totalDoses,
    required this.takenDoses,
    required this.skippedDoses,
    required this.adherencePercent,
    required this.frequentlySkippedMedicineIds,
    required this.inactiveMedicineIds,
    required this.improvedThisWeek,
    this.ignoredReminderWindows = const {},
    this.adaptiveReminderOffsetsMinutes = const {},
  });

  final int totalDoses;
  final int takenDoses;
  final int skippedDoses;
  final double adherencePercent;
  final List<String> frequentlySkippedMedicineIds;
  final List<String> inactiveMedicineIds;
  final bool improvedThisWeek;
  final Map<String, int> ignoredReminderWindows;
  final Map<String, int> adaptiveReminderOffsetsMinutes;
}

class HealthPatternInsight {
  const HealthPatternInsight({
    required this.repeatedLowHbBeforeTransfusion,
    required this.stableCycleMonths,
    required this.irregularCareCycle,
    this.lowHbRisk = LowHbRiskLevel.unknown,
    this.ferritinTrend = FerritinTrend.unknown,
    this.symptomsCorrelatedWithLowHb = false,
    this.symptomsCorrelatedWithDelayedTransfusion = false,
    this.symptomsCorrelatedWithMissedMedicine = false,
  });

  final bool repeatedLowHbBeforeTransfusion;
  final int stableCycleMonths;
  final bool irregularCareCycle;
  final LowHbRiskLevel lowHbRisk;
  final FerritinTrend ferritinTrend;
  final bool symptomsCorrelatedWithLowHb;
  final bool symptomsCorrelatedWithDelayedTransfusion;
  final bool symptomsCorrelatedWithMissedMedicine;
}

class CareIntelligenceSnapshot {
  const CareIntelligenceSnapshot({
    required this.patientId,
    this.cyclePrediction,
    required this.adherence,
    required this.patterns,
    required this.insights,
    required this.caregiverSummaries,
    required this.emergencyEscalation,
    required this.generatedAt,
  });

  final String patientId;
  final CyclePrediction? cyclePrediction;
  final AdherenceInsight adherence;
  final HealthPatternInsight patterns;
  final List<String> insights;
  final List<String> caregiverSummaries;
  final CareUrgency emergencyEscalation;
  final DateTime generatedAt;

  static CareIntelligenceSnapshot empty() => CareIntelligenceSnapshot(
    patientId: 'default',
    adherence: const AdherenceInsight(
      totalDoses: 0,
      takenDoses: 0,
      skippedDoses: 0,
      adherencePercent: 0,
      frequentlySkippedMedicineIds: [],
      inactiveMedicineIds: [],
      improvedThisWeek: false,
    ),
    patterns: const HealthPatternInsight(
      repeatedLowHbBeforeTransfusion: false,
      stableCycleMonths: 0,
      irregularCareCycle: false,
    ),
    insights: const [],
    caregiverSummaries: const [],
    emergencyEscalation: CareUrgency.stable,
    generatedAt: DateTime(2026),
  );

  Map<String, dynamic> toCacheJson() => {
    'patientId': patientId,
    'generatedAt': generatedAt.toIso8601String(),
    'insights': insights,
    'caregiverSummaries': caregiverSummaries,
    'emergencyEscalation': emergencyEscalation.name,
    'cyclePrediction': cyclePrediction == null
        ? null
        : {
            'expectedDate': isoDate(cyclePrediction!.expectedDate),
            'learnedIntervalDays': cyclePrediction!.learnedIntervalDays,
            'averageIntervalDays': cyclePrediction!.averageIntervalDays,
            'confidence': cyclePrediction!.confidence.name,
            'urgency': cyclePrediction!.urgency.name,
            'progressPercent': cyclePrediction!.progressPercent,
            'daysLeft': cyclePrediction!.daysLeft,
            'trend': cyclePrediction!.trend.name,
            'irregular': cyclePrediction!.irregular,
            'anomalyDetected': cyclePrediction!.anomalyDetected,
            'confidenceDecayed': cyclePrediction!.confidenceDecayed,
            'trackingGapDays': cyclePrediction!.trackingGapDays,
            'supportingRecords': cyclePrediction!.supportingRecords,
          },
    'adherence': {
      'totalDoses': adherence.totalDoses,
      'takenDoses': adherence.takenDoses,
      'skippedDoses': adherence.skippedDoses,
      'adherencePercent': adherence.adherencePercent,
      'frequentlySkippedMedicineIds': adherence.frequentlySkippedMedicineIds,
      'inactiveMedicineIds': adherence.inactiveMedicineIds,
      'improvedThisWeek': adherence.improvedThisWeek,
      'ignoredReminderWindows': adherence.ignoredReminderWindows,
      'adaptiveReminderOffsetsMinutes':
          adherence.adaptiveReminderOffsetsMinutes,
    },
    'patterns': {
      'repeatedLowHbBeforeTransfusion': patterns.repeatedLowHbBeforeTransfusion,
      'stableCycleMonths': patterns.stableCycleMonths,
      'irregularCareCycle': patterns.irregularCareCycle,
      'lowHbRisk': patterns.lowHbRisk.name,
      'ferritinTrend': patterns.ferritinTrend.name,
      'symptomsCorrelatedWithLowHb': patterns.symptomsCorrelatedWithLowHb,
      'symptomsCorrelatedWithDelayedTransfusion':
          patterns.symptomsCorrelatedWithDelayedTransfusion,
      'symptomsCorrelatedWithMissedMedicine':
          patterns.symptomsCorrelatedWithMissedMedicine,
    },
  };

  factory CareIntelligenceSnapshot.fromCacheJson(Map<String, dynamic> json) {
    final cycle = json['cyclePrediction'] is Map
        ? Map<String, dynamic>.from(json['cyclePrediction'] as Map)
        : null;
    final adherenceJson = json['adherence'] is Map
        ? Map<String, dynamic>.from(json['adherence'] as Map)
        : const <String, dynamic>{};
    final patternsJson = json['patterns'] is Map
        ? Map<String, dynamic>.from(json['patterns'] as Map)
        : const <String, dynamic>{};
    return CareIntelligenceSnapshot(
      patientId: json['patientId'] as String? ?? 'default',
      cyclePrediction: cycle == null
          ? null
          : CyclePrediction(
              expectedDate:
                  DateTime.tryParse(cycle['expectedDate'] as String? ?? '') ??
                  DateTime.now(),
              learnedIntervalDays: _num(
                cycle['learnedIntervalDays'],
                fallback: 28,
              ).round(),
              averageIntervalDays: _num(
                cycle['averageIntervalDays'],
                fallback: 28,
              ).toDouble(),
              confidence: IntelligenceConfidence.values.firstWhere(
                (e) => e.name == cycle['confidence'],
                orElse: () => IntelligenceConfidence.low,
              ),
              urgency: CareUrgency.values.firstWhere(
                (e) => e.name == cycle['urgency'],
                orElse: () => CareUrgency.stable,
              ),
              progressPercent: _num(cycle['progressPercent']).toDouble(),
              daysLeft: _num(cycle['daysLeft']).round(),
              trend: CycleTrend.values.firstWhere(
                (e) => e.name == cycle['trend'],
                orElse: () => CycleTrend.unknown,
              ),
              irregular: cycle['irregular'] as bool? ?? false,
              anomalyDetected: cycle['anomalyDetected'] as bool? ?? false,
              confidenceDecayed: cycle['confidenceDecayed'] as bool? ?? false,
              trackingGapDays: _num(cycle['trackingGapDays']).round(),
              supportingRecords: _num(cycle['supportingRecords']).round(),
            ),
      adherence: AdherenceInsight(
        totalDoses: _num(adherenceJson['totalDoses']).round(),
        takenDoses: _num(adherenceJson['takenDoses']).round(),
        skippedDoses: _num(adherenceJson['skippedDoses']).round(),
        adherencePercent: _num(adherenceJson['adherencePercent']).toDouble(),
        frequentlySkippedMedicineIds:
            (adherenceJson['frequentlySkippedMedicineIds'] as List<dynamic>? ??
                    const [])
                .map((e) => e.toString())
                .toList(),
        inactiveMedicineIds:
            (adherenceJson['inactiveMedicineIds'] as List<dynamic>? ?? const [])
                .map((e) => e.toString())
                .toList(),
        improvedThisWeek: adherenceJson['improvedThisWeek'] as bool? ?? false,
        ignoredReminderWindows:
            (adherenceJson['ignoredReminderWindows']
                        as Map<dynamic, dynamic>? ??
                    const {})
                .map(
                  (key, value) => MapEntry(key.toString(), _num(value).round()),
                ),
        adaptiveReminderOffsetsMinutes:
            (adherenceJson['adaptiveReminderOffsetsMinutes']
                        as Map<dynamic, dynamic>? ??
                    const {})
                .map(
                  (key, value) => MapEntry(key.toString(), _num(value).round()),
                ),
      ),
      patterns: HealthPatternInsight(
        repeatedLowHbBeforeTransfusion:
            patternsJson['repeatedLowHbBeforeTransfusion'] as bool? ?? false,
        stableCycleMonths: _num(patternsJson['stableCycleMonths']).round(),
        irregularCareCycle:
            patternsJson['irregularCareCycle'] as bool? ?? false,
        lowHbRisk: LowHbRiskLevel.values.firstWhere(
          (e) => e.name == patternsJson['lowHbRisk'],
          orElse: () => LowHbRiskLevel.unknown,
        ),
        ferritinTrend: FerritinTrend.values.firstWhere(
          (e) => e.name == patternsJson['ferritinTrend'],
          orElse: () => FerritinTrend.unknown,
        ),
        symptomsCorrelatedWithLowHb:
            patternsJson['symptomsCorrelatedWithLowHb'] as bool? ?? false,
        symptomsCorrelatedWithDelayedTransfusion:
            patternsJson['symptomsCorrelatedWithDelayedTransfusion'] as bool? ??
            false,
        symptomsCorrelatedWithMissedMedicine:
            patternsJson['symptomsCorrelatedWithMissedMedicine'] as bool? ??
            false,
      ),
      insights: (json['insights'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      caregiverSummaries:
          (json['caregiverSummaries'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
      emergencyEscalation: CareUrgency.values.firstWhere(
        (e) => e.name == json['emergencyEscalation'],
        orElse: () => CareUrgency.stable,
      ),
      generatedAt:
          DateTime.tryParse(json['generatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class DashboardSummary {
  const DashboardSummary({
    required this.totalDoses,
    required this.takenDoses,
    required this.skippedDoses,
    required this.pendingDoses,
    required this.completionPercent,
    this.nextMedicineName,
    this.nextMedicineTime,
    this.nextMedicineMinutes,
    required this.transfusionStatus,
    required this.activityCount7d,
  });

  final int totalDoses;
  final int takenDoses;
  final int skippedDoses;
  final int pendingDoses;
  final double completionPercent;
  final String? nextMedicineName;
  final String? nextMedicineTime;
  final int? nextMedicineMinutes;
  final String transfusionStatus;
  final int activityCount7d;
}

enum NotificationType {
  medicineReminder,
  transfusionAlert,
  transfusionDue,
  testNotification,
}

enum NotificationStatus {
  pending,
  scheduled,
  sent,
  delivered,
  read,
  failed,
  cancelled,
}

class NotificationLog {
  const NotificationLog({
    required this.id,
    required this.type,
    required this.status,
    required this.createdAt,
    this.title,
    this.body,
    this.scheduledFor,
    this.errorMessage,
    this.retryCount = 0,
    this.metadata = const {},
  });

  final int id;
  final NotificationType type;
  final NotificationStatus status;
  final DateTime createdAt;
  final String? title;
  final String? body;
  final DateTime? scheduledFor;
  final String? errorMessage;
  final int retryCount;
  final Map<String, dynamic> metadata;

  NotificationLog copyWith({
    int? id,
    NotificationType? type,
    NotificationStatus? status,
    DateTime? createdAt,
    String? title,
    String? body,
    DateTime? scheduledFor,
    String? errorMessage,
    int? retryCount,
    Map<String, dynamic>? metadata,
  }) {
    return NotificationLog(
      id: id ?? this.id,
      type: type ?? this.type,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      title: title ?? this.title,
      body: body ?? this.body,
      scheduledFor: scheduledFor ?? this.scheduledFor,
      errorMessage: errorMessage ?? this.errorMessage,
      retryCount: retryCount ?? this.retryCount,
      metadata: metadata ?? this.metadata,
    );
  }

  factory NotificationLog.fromJson(Map<String, dynamic> json) =>
      NotificationLog(
        id: json['id'] as int? ?? 0,
        type: NotificationType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => NotificationType.medicineReminder,
        ),
        status: NotificationStatus.values.firstWhere(
          (e) => e.name == json['status'],
          orElse: () => NotificationStatus.pending,
        ),
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
        title: json['title'] as String?,
        body: json['body'] as String?,
        scheduledFor: json['scheduledFor'] != null
            ? DateTime.tryParse(json['scheduledFor'] as String)
            : null,
        errorMessage: json['errorMessage'] as String?,
        retryCount: json['retryCount'] as int? ?? 0,
        metadata: json['metadata'] != null
            ? Map<String, dynamic>.from(json['metadata'] as Map)
            : const {},
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'status': status.name,
    'createdAt': createdAt.toIso8601String(),
    'title': title,
    'body': body,
    'scheduledFor': scheduledFor?.toIso8601String(),
    'errorMessage': errorMessage,
    'retryCount': retryCount,
    'metadata': metadata,
  };
}

class NotificationTemplate {
  const NotificationTemplate({
    required this.type,
    required this.title,
    required this.body,
  });

  final NotificationType type;
  final String title;
  final String body;

  String fillTitle(Map<String, String> variables) {
    var result = title;
    variables.forEach((key, value) {
      result = result.replaceAll('{$key}', value);
    });
    return result;
  }

  String fillBody(Map<String, String> variables) {
    var result = body;
    variables.forEach((key, value) {
      result = result.replaceAll('{$key}', value);
    });
    return result;
  }
}

class TakenToday {
  const TakenToday({required this.date, required this.slots});

  final String date;
  final Set<String> slots;

  factory TakenToday.emptyToday() =>
      TakenToday(date: isoDate(DateTime.now()), slots: <String>{});

  factory TakenToday.fromJson(Map<String, dynamic> json) => TakenToday(
    date: json['date'] as String? ?? isoDate(DateTime.now()),
    slots: (json['slots'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toSet(),
  );

  Map<String, dynamic> toJson() => {'date': date, 'slots': slots.toList()};
}

class AgeBreakdown {
  const AgeBreakdown({
    required this.years,
    required this.months,
    required this.days,
    required this.totalDays,
    required this.valid,
  });

  final int years;
  final int months;
  final int days;
  final int totalDays;
  final bool valid;
}

String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

int daysSince(DateTime date, {DateTime? now}) {
  final a = DateTime(date.year, date.month, date.day);
  final b = now ?? DateTime.now();
  final c = DateTime(b.year, b.month, b.day);
  return c.difference(a).inDays;
}

DateTime expectedTransfusionDate(Transfusion transfusion, int thresholdDays) {
  return transfusion.nextDate ??
      DateTime(
        transfusion.date.year,
        transfusion.date.month,
        transfusion.date.day + thresholdDays,
      );
}

/// Source of the resolved next expected date.
enum NextExpectedSource {
  userSchedule,
  aiPredicted,
  thresholdFallback,
  noData;

  String get label {
    switch (this) {
      case NextExpectedSource.userSchedule:
        return 'Your schedule';
      case NextExpectedSource.aiPredicted:
        return 'AI predicted';
      case NextExpectedSource.thresholdFallback:
        return 'Threshold';
      case NextExpectedSource.noData:
        return 'No data';
    }
  }
}

/// Resolved next expected transfusion date plus its source.
///
/// Resolution chain (highest priority first):
///   1. [AppSettings.userNextExpectedDate] — user-defined standing schedule.
///   2. [CyclePrediction.expectedDate] — AI prediction (only if no user override).
///   3. Threshold fallback from the latest transfusion record.
///
/// The user-defined schedule is the permanent primary source of truth and
/// must never be overwritten by the AI engine.
({DateTime? date, NextExpectedSource source}) resolveNextExpected({
  required AppSettings settings,
  required List<Transfusion> transfusions,
  required CyclePrediction? prediction,
}) {
  final last = transfusions.firstOrNull;
  if (last == null) return (date: null, source: NextExpectedSource.noData);
  if (settings.userNextExpectedDate != null) {
    return (
      date: settings.userNextExpectedDate,
      source: NextExpectedSource.userSchedule,
    );
  }
  if (prediction != null) {
    return (
      date: prediction.expectedDate,
      source: NextExpectedSource.aiPredicted,
    );
  }
  return (
    date: expectedTransfusionDate(last, settings.transfusionThreshold),
    source: NextExpectedSource.thresholdFallback,
  );
}

int daysUntil(DateTime date, {DateTime? now}) {
  final target = DateTime(date.year, date.month, date.day);
  final raw = now ?? DateTime.now();
  final today = DateTime(raw.year, raw.month, raw.day);
  return target.difference(today).inDays;
}

AgeBreakdown calcAge(DateTime birthDate, {DateTime? now}) {
  final todayRaw = now ?? DateTime.now();
  final today = DateTime(todayRaw.year, todayRaw.month, todayRaw.day);
  final birth = DateTime(birthDate.year, birthDate.month, birthDate.day);
  if (birth.isAfter(today)) {
    return const AgeBreakdown(
      years: 0,
      months: 0,
      days: 0,
      totalDays: 0,
      valid: false,
    );
  }
  var years = today.year - birth.year;
  var months = today.month - birth.month;
  var days = today.day - birth.day;
  if (days < 0) {
    months -= 1;
    days += DateTime(today.year, today.month, 0).day;
  }
  if (months < 0) {
    years -= 1;
    months += 12;
  }
  return AgeBreakdown(
    years: years,
    months: months,
    days: days,
    totalDays: today.difference(birth).inDays,
    valid: true,
  );
}

num _num(Object? value, {num fallback = 0}) {
  if (value is num) return value;
  if (value is String) return num.tryParse(value) ?? fallback;
  return fallback;
}

String _requiredMedicalRecordId(Map<String, dynamic> json, String recordType) {
  final id = json['id'];
  if (id is! String || id.trim().isEmpty) {
    throw FormatException('$recordType is missing its record ID.');
  }
  return id;
}

DateTime _requiredMedicalDate(Object? value, String fieldName) {
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$fieldName is missing or invalid.');
  }
  final raw = value.trim();
  final parsed = DateTime.tryParse(raw);
  final parts = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[Tt ].*)?$',
  ).firstMatch(raw);
  if (parsed == null || parts == null) {
    throw FormatException('$fieldName is missing or invalid.');
  }
  final year = int.parse(parts.group(1)!);
  final month = int.parse(parts.group(2)!);
  final day = int.parse(parts.group(3)!);
  final calendarDate = DateTime(year, month, day);
  if (calendarDate.year != year ||
      calendarDate.month != month ||
      calendarDate.day != day) {
    throw FormatException('$fieldName is not a valid calendar date.');
  }
  return parsed;
}

num _requiredMedicalNumber(Object? value, String fieldName) {
  final parsed = value is num
      ? value
      : value is String
      ? num.tryParse(value)
      : null;
  if (parsed == null || !parsed.toDouble().isFinite || parsed < 0) {
    throw FormatException('$fieldName must be a valid non-negative number.');
  }
  return parsed;
}

num? _optionalMedicalNumber(Object? value, String fieldName) {
  if (value == null) return null;
  return _requiredMedicalNumber(value, fieldName);
}

int _parseColor(Object? value, int fallback) {
  if (value is int) return value;
  if (value is String) {
    final normalized = value.replaceFirst('#', '').replaceFirst('0x', '');
    return int.tryParse(
          normalized.length == 6 ? 'FF$normalized' : normalized,
          radix: 16,
        ) ??
        fallback;
  }
  return fallback;
}
