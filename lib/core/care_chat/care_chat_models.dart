import '../../shared/models/app_models.dart';

enum CareChatIntentKind {
  unknown,
  outOfScopeMedicalAdvice,
  clarify,
  quickAction,
  queryLastTransfusion,
  queryNextTransfusion,
  queryTodayMedicineCount,
  queryTodayMedicines,
  queryLatestHb,
  queryLatestFerritin,
  queryPendingDoses,
  queryBloodGroup,
  queryWeeklyMedicineSchedule,
  queryAdherence,
  queryReferenceInfo,
  queryReportDates,
  queryLastReportByType,
  addMedicine,
  updateMedicineTime,
  removeMedicineWeekday,
  removeMedicine,
  disableMedicine,
  enableMedicine,
  markDoseTaken,
  markDoseSkipped,
  snoozeDose,
  addLabFromText,
  addLabFromOcr,
  addTransfusionFromText,
}

enum CareChatMessageRole { user, assistant, system }

enum CareChatInteractionMode { read, actionPending }

class CareChatMessage {
  const CareChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
    this.sourceLabel,
    this.sourceDate,
    this.cardType,
    this.metadata = const {},
  });

  final String id;
  final CareChatMessageRole role;
  final String text;
  final DateTime createdAt;
  final String? sourceLabel;
  final String? sourceDate;
  final String? cardType;
  final Map<String, String> metadata;

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role.name,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
    if (sourceLabel != null) 'sourceLabel': sourceLabel,
    if (sourceDate != null) 'sourceDate': sourceDate,
    if (cardType != null) 'cardType': cardType,
    'metadata': metadata,
  };

  factory CareChatMessage.fromJson(Map<String, dynamic> json) =>
      CareChatMessage(
        id: json['id'] as String? ?? '',
        role: CareChatMessageRole.values.byName(
          json['role'] as String? ?? CareChatMessageRole.assistant.name,
        ),
        text: json['text'] as String? ?? '',
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
        sourceLabel: json['sourceLabel'] as String?,
        sourceDate: json['sourceDate'] as String?,
        cardType: json['cardType'] as String?,
        metadata: (json['metadata'] as Map?)?.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            ) ??
            const {},
      );

  CareChatMessage copyWith({
    String? text,
    String? sourceLabel,
    String? sourceDate,
  }) => CareChatMessage(
    id: id,
    role: role,
    text: text ?? this.text,
    createdAt: createdAt,
    sourceLabel: sourceLabel ?? this.sourceLabel,
    sourceDate: sourceDate ?? this.sourceDate,
    cardType: cardType,
    metadata: metadata,
  );
}

class CareChatParsedIntent {
  const CareChatParsedIntent({
    required this.kind,
    this.missingFields = const [],
    this.medicineName,
    this.medicineId,
    this.dosage,
    this.times = const [],
    this.weekdays = const [],
    this.frequency = 'Once daily',
    this.notes,
    this.instructions,
    this.labDraft,
    this.transfusionDraft,
    this.hbCount = 3,
    this.reportType,
    this.timeFrom,
    this.timeTo,
    this.weekdayToRemove,
    this.doseTime,
    this.quickActionId,
    this.referenceTopic,
    this.rawText = '',
  });

  final CareChatIntentKind kind;
  final List<String> missingFields;
  final String? medicineName;
  final String? medicineId;
  final String? dosage;
  final List<String> times;
  final List<int> weekdays;
  final String frequency;
  final String? notes;
  final String? instructions;
  final CareChatLabDraft? labDraft;
  final CareChatTransfusionDraft? transfusionDraft;
  final int hbCount;
  final String? reportType;
  final String? timeFrom;
  final String? timeTo;
  final int? weekdayToRemove;
  final String? doseTime;
  final String? quickActionId;
  final String? referenceTopic;
  final String rawText;

  bool get needsClarification =>
      kind == CareChatIntentKind.clarify || missingFields.isNotEmpty;

  CareChatParsedIntent copyWith({
    CareChatIntentKind? kind,
    List<String>? missingFields,
    String? medicineName,
    String? medicineId,
    String? dosage,
    List<String>? times,
    List<int>? weekdays,
    String? frequency,
    String? notes,
    String? instructions,
    CareChatLabDraft? labDraft,
    CareChatTransfusionDraft? transfusionDraft,
    int? hbCount,
    String? reportType,
    String? timeFrom,
    String? timeTo,
    int? weekdayToRemove,
    String? doseTime,
    String? quickActionId,
    String? referenceTopic,
    String? rawText,
  }) => CareChatParsedIntent(
    kind: kind ?? this.kind,
    missingFields: missingFields ?? this.missingFields,
    medicineName: medicineName ?? this.medicineName,
    medicineId: medicineId ?? this.medicineId,
    dosage: dosage ?? this.dosage,
    times: times ?? this.times,
    weekdays: weekdays ?? this.weekdays,
    frequency: frequency ?? this.frequency,
    notes: notes ?? this.notes,
    instructions: instructions ?? this.instructions,
    labDraft: labDraft ?? this.labDraft,
    transfusionDraft: transfusionDraft ?? this.transfusionDraft,
    hbCount: hbCount ?? this.hbCount,
    reportType: reportType ?? this.reportType,
    timeFrom: timeFrom ?? this.timeFrom,
    timeTo: timeTo ?? this.timeTo,
    weekdayToRemove: weekdayToRemove ?? this.weekdayToRemove,
    doseTime: doseTime ?? this.doseTime,
    quickActionId: quickActionId ?? this.quickActionId,
    referenceTopic: referenceTopic ?? this.referenceTopic,
    rawText: rawText ?? this.rawText,
  );
}

class CareChatLabDraft {
  const CareChatLabDraft({
    required this.date,
    this.hemoglobin,
    this.ferritin,
    this.wbc,
    this.platelets,
    this.reportType,
    this.patientName,
    this.patientId,
    this.notes = '',
    this.uncertainFields = const {},
    this.source = 'typed',
    this.candidateDates = const [],
  });

  final DateTime date;
  final double? hemoglobin;
  final double? ferritin;
  final double? wbc;
  final int? platelets;
  final String? reportType;
  final String? patientName;
  final String? patientId;
  final String notes;
  final Set<String> uncertainFields;
  final String source;
  final List<DateTime> candidateDates;

  CareChatLabDraft copyWith({
    DateTime? date,
    double? hemoglobin,
    double? ferritin,
    double? wbc,
    int? platelets,
    String? reportType,
    String? patientName,
    String? patientId,
    String? notes,
    Set<String>? uncertainFields,
    List<DateTime>? candidateDates,
  }) => CareChatLabDraft(
    date: date ?? this.date,
    hemoglobin: hemoglobin ?? this.hemoglobin,
    ferritin: ferritin ?? this.ferritin,
    wbc: wbc ?? this.wbc,
    platelets: platelets ?? this.platelets,
    reportType: reportType ?? this.reportType,
    patientName: patientName ?? this.patientName,
    patientId: patientId ?? this.patientId,
    notes: notes ?? this.notes,
    uncertainFields: uncertainFields ?? this.uncertainFields,
    source: source,
    candidateDates: candidateDates ?? this.candidateDates,
  );

  List<String> missingRequired() {
    final missing = <String>[];
    if (hemoglobin == null || hemoglobin! <= 0) missing.add('Hb');
    if (date.year < 2000) missing.add('date');
    return missing;
  }
}

class CareChatTransfusionDraft {
  const CareChatTransfusionDraft({
    required this.date,
    this.hemoglobin,
    this.volume,
    this.hospital,
    this.notes = '',
  });

  final DateTime date;
  final double? hemoglobin;
  final int? volume;
  final String? hospital;
  final String notes;
}

class CareChatMedicineDraft {
  const CareChatMedicineDraft({
    required this.name,
    required this.dosage,
    required this.frequency,
    required this.times,
    required this.weeklySchedule,
    this.notes = '',
    this.instructions = '',
    this.existingId,
    this.enabled = true,
  });

  final String name;
  final String dosage;
  final String frequency;
  final List<String> times;
  final List<WeeklyReminderSlot> weeklySchedule;
  final String notes;
  final String instructions;
  final String? existingId;
  final bool enabled;

  bool get isCustomWeekly => frequency == 'Custom Weekly';
}

class CareChatPendingAction {
  const CareChatPendingAction({
    required this.id,
    required this.title,
    required this.summaryLines,
    required this.intent,
    this.medicineDraft,
    this.labDraft,
    this.transfusionDraft,
    this.targetMedicineId,
    this.metadata = const {},
  });

  final String id;
  final String title;
  final List<String> summaryLines;
  final CareChatParsedIntent intent;
  final CareChatMedicineDraft? medicineDraft;
  final CareChatLabDraft? labDraft;
  final CareChatTransfusionDraft? transfusionDraft;
  final String? targetMedicineId;
  final Map<String, String> metadata;
}

class CareChatTurnResult {
  const CareChatTurnResult({
    required this.assistantMessages,
    this.pending,
    this.mode = CareChatInteractionMode.read,
  });

  final List<CareChatMessage> assistantMessages;
  final CareChatPendingAction? pending;
  final CareChatInteractionMode mode;
}

class CareChatDataSnapshot {
  const CareChatDataSnapshot({
    required this.medicines,
    required this.labs,
    required this.transfusions,
    required this.settings,
    required this.doseStatus,
    required this.dashboard,
    required this.now,
    this.cyclePrediction,
  });

  final List<Medicine> medicines;
  final List<LabReport> labs;
  final List<Transfusion> transfusions;
  final AppSettings settings;
  final DailyDoseStatus doseStatus;
  final DashboardSummary dashboard;
  final DateTime now;
  final CyclePrediction? cyclePrediction;
}
