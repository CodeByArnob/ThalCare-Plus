import 'package:uuid/uuid.dart';

import '../../shared/models/app_models.dart';
import '../services/safe_diagnostics.dart';
import '../utils/medicine_schedule.dart';
import '../utils/time_format.dart';
import 'care_chat_gateway.dart';
import 'care_chat_lab_text_parser.dart';
import 'care_chat_models.dart';
import 'care_chat_parser.dart';
import 'care_chat_read_handler.dart';
import 'care_chat_text_utils.dart';

const _defaultMedicineColor = 0xFF059669;
const _uuid = Uuid();

class CareChatEngine {
  CareChatEngine({CareChatParser? parser, CareChatGateway? gateway})
    : _parser = parser ?? CareChatParser(),
      _gateway = gateway;

  final CareChatParser _parser;
  CareChatGateway? _gateway;

  CareChatPendingAction? pendingAction;

  void bindGateway(CareChatGateway gateway) => _gateway = gateway;

  CareChatGateway get gateway {
    final g = _gateway;
    if (g == null) {
      throw StateError('CareChatGateway not bound');
    }
    return g;
  }

  CareChatTurnResult ingestUserText(String text, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final snapshot = gateway.snapshot(clock);
    final intent = _parser.parse(text, medicines: snapshot.medicines);

    if (intent.kind == CareChatIntentKind.clarify) {
      final needsExample = intent.missingFields.any(
        (f) =>
            f.startsWith('time') ||
            f.contains('days') ||
            f.contains('strength') ||
            f.contains('frequency'),
      );
      return CareChatTurnResult(
        assistantMessages: [
          _assistant(
            clock,
            'Please provide: ${intent.missingFields.join(', ')}.'
            '${needsExample ? ' Example: “Hydrea 500 mg daily 8 PM reminder” or “Deferoxamine 500 mg সকাল ৮টা, রাত ১০টায়”.' : ''}',
          ),
        ],
      );
    }

    if (_isReadKind(intent.kind)) {
      final id = _uuid.v4();
      return CareChatTurnResult(
        assistantMessages: CareChatReadHandler.answer(intent, snapshot, id),
        mode: CareChatInteractionMode.read,
      );
    }

    final built = _buildPendingAction(intent, snapshot, clock);
    if (built == null) {
      return CareChatTurnResult(
        assistantMessages: [
          _assistant(
            clock,
            'I could not prepare that action safely. Try rephrasing or use a quick action.',
          ),
        ],
      );
    }

    pendingAction = built;
    return CareChatTurnResult(
      assistantMessages: [
        _assistant(
          clock,
          'Review the proposed change below. Nothing is saved until you tap Confirm & Save.',
          cardType: 'confirmation',
        ),
      ],
      pending: built,
      mode: CareChatInteractionMode.actionPending,
    );
  }

  CareChatTurnResult ingestLabOcrText(String ocrText, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final draft = CareChatLabTextParser.parse(ocrText, defaultDate: clock);
    if (draft == null) {
      return CareChatTurnResult(
        assistantMessages: [
          _assistant(
            clock,
            'Could not read a reliable Hb value from that text. Please enter '
            'values manually (for example: Hb 9.2 Ferritin 450 date 2026-09-27).',
          ),
        ],
      );
    }
    final intent = CareChatParsedIntent(
      kind: CareChatIntentKind.addLabFromOcr,
      labDraft: draft,
      rawText: ocrText,
    );
    final pending = _buildPendingAction(intent, gateway.snapshot(clock), clock);
    if (pending == null) {
      return CareChatTurnResult(
        assistantMessages: [
          _assistant(clock, 'Lab preview could not be built.'),
        ],
      );
    }
    pendingAction = pending;
    return CareChatTurnResult(
      assistantMessages: [
        _assistant(
          clock,
          'OCR / pasted text preview. Confirm or edit the date and values before saving.',
          cardType: 'lab_ocr',
        ),
      ],
      pending: pending,
      mode: CareChatInteractionMode.actionPending,
    );
  }

  Future<CareChatTurnResult> confirmPending({DateTime? now}) async {
    final action = pendingAction;
    if (action == null) {
      throw StateError('No pending action');
    }
    final clock = now ?? DateTime.now();
    try {
      await _persist(action, clock);
      pendingAction = null;
      final snapshot = gateway.snapshot(clock);
      return CareChatTurnResult(
        assistantMessages: [
          _assistant(
            clock,
            'Saved successfully. Your records and reminders are updated.',
            sourceLabel: 'CareChat Action',
          ),
          _assistant(
            clock,
            'Live check: ${snapshot.medicines.where((m) => m.enabled).length} active medicine(s) in ThalCare+.',
            sourceLabel: 'From Medicines',
          ),
        ],
        mode: CareChatInteractionMode.read,
      );
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.careChatSaveFailure, e);
      return CareChatTurnResult(
        assistantMessages: [
          _assistant(
            clock,
            'I could not save that change. Your draft is still available. Please review it and try again.',
          ),
        ],
        pending: action,
        mode: CareChatInteractionMode.actionPending,
      );
    }
  }

  void cancelPending() => pendingAction = null;

  CareChatPendingAction? updatePendingLabDraft(CareChatLabDraft draft) {
    final current = pendingAction;
    if (current == null || current.labDraft == null) return current;
    pendingAction = CareChatPendingAction(
      id: current.id,
      title: current.title,
      summaryLines: _labSummaryLines(draft),
      intent: current.intent.copyWithLabDraft(draft),
      labDraft: draft,
      metadata: current.metadata,
    );
    return pendingAction;
  }

  CareChatPendingAction? updatePendingMedicineDraft(
    CareChatMedicineDraft draft,
  ) {
    final current = pendingAction;
    if (current == null || current.medicineDraft == null) return current;
    pendingAction = CareChatPendingAction(
      id: current.id,
      title: current.title,
      summaryLines: _medicineSummaryLines(draft),
      intent: CareChatParsedIntent(
        kind: current.intent.kind,
        medicineName: draft.name,
        medicineId: draft.existingId,
        dosage: draft.dosage,
        times: draft.times,
        weekdays: draft.weeklySchedule.map((s) => s.weekday).toSet().toList()
          ..sort(),
        frequency: draft.frequency,
        notes: draft.notes,
        instructions: draft.instructions,
        rawText: current.intent.rawText,
      ),
      medicineDraft: draft,
      targetMedicineId: draft.existingId,
      metadata: current.metadata,
    );
    return pendingAction;
  }

  bool _isReadKind(CareChatIntentKind kind) {
    switch (kind) {
      case CareChatIntentKind.queryLastTransfusion:
      case CareChatIntentKind.queryNextTransfusion:
      case CareChatIntentKind.queryTodayMedicineCount:
      case CareChatIntentKind.queryTodayMedicines:
      case CareChatIntentKind.queryLatestHb:
      case CareChatIntentKind.queryLatestFerritin:
      case CareChatIntentKind.queryPendingDoses:
      case CareChatIntentKind.queryBloodGroup:
      case CareChatIntentKind.queryWeeklyMedicineSchedule:
      case CareChatIntentKind.queryAdherence:
      case CareChatIntentKind.queryReferenceInfo:
      case CareChatIntentKind.outOfScopeMedicalAdvice:
      case CareChatIntentKind.unknown:
      case CareChatIntentKind.quickAction:
      case CareChatIntentKind.queryReportDates:
      case CareChatIntentKind.queryLastReportByType:
        return true;
      default:
        return false;
    }
  }

  static String? _parseFingerprintFromNotes(String notes) {
    final m = RegExp(r'\[fingerprint:([0-9a-f]{8})\]').firstMatch(notes);
    return m?.group(1);
  }

  static String? _parseNewerVersionOfFromNotes(String notes) {
    final m = RegExp(r'\[newer-version-of:([^\]]+)\]').firstMatch(notes);
    return m?.group(1);
  }

  String isoDate(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  List<WeeklyReminderSlot> _mergeWeeklySlotsDedup(
    List<WeeklyReminderSlot> existing,
    List<WeeklyReminderSlot> newSlots,
  ) {
    final seen = <String>{};
    final result = <WeeklyReminderSlot>[];
    void addSlot(WeeklyReminderSlot s) {
      final key = '${s.weekday}|${s.time}';
      if (seen.add(key)) result.add(s);
    }

    for (final s in existing) {
      addSlot(s);
    }
    for (final s in newSlots) {
      addSlot(s);
    }
    return result;
  }

  List<String> _medicineBeforeAfterLines(
    Medicine existing,
    CareChatMedicineDraft draft,
  ) {
    final lines = <String>[];
    final beforeTimes = existing.times.map(formatReminderTime).toList()..sort();
    final afterTimes = draft.times.map(formatReminderTime).toList()..sort();
    final beforeFreq = existing.frequency;
    final afterFreq = draft.frequency;
    final existingIsCustom = existing.frequency == 'Custom Weekly';
    final draftIsCustom = draft.isCustomWeekly;

    if (beforeFreq != afterFreq) {
      lines.add('Frequency: $beforeFreq → $afterFreq');
    }

    if (!existingIsCustom && !draftIsCustom) {
      if (beforeTimes.join(',') != afterTimes.join(',')) {
        final bStr = beforeTimes.isEmpty ? '(none)' : beforeTimes.join(', ');
        final aStr = afterTimes.isEmpty ? '(none)' : afterTimes.join(', ');
        lines.add('Times: $bStr → $aStr');
      }
    }

    if (existingIsCustom || draftIsCustom) {
      final beforeByDay = <int, List<String>>{};
      for (final s in existing.weeklySchedule) {
        beforeByDay.putIfAbsent(s.weekday, () => <String>[]).add(s.time);
      }
      final afterByDay = <int, List<String>>{};
      for (final s in draft.weeklySchedule) {
        afterByDay.putIfAbsent(s.weekday, () => <String>[]).add(s.time);
      }
      final allDays = <int>{...beforeByDay.keys, ...afterByDay.keys}.toList()
        ..sort();
      for (final day in allDays) {
        final b =
            (beforeByDay[day] ?? <String>[]).map(formatReminderTime).toList()
              ..sort();
        final a =
            (afterByDay[day] ?? <String>[]).map(formatReminderTime).toList()
              ..sort();
        if (b.join(',') != a.join(',')) {
          lines.add(
            '${careChatWeekdayLabel(day)}: '
            '${b.isEmpty ? '(none)' : b.join(', ')} → '
            '${a.isEmpty ? '(removed)' : a.join(', ')}',
          );
        }
      }
    }

    if (lines.isEmpty) {
      lines.add('No schedule changes detected (metadata only).');
    }
    return lines;
  }

  CareChatPendingAction? _buildPendingAction(
    CareChatParsedIntent intent,
    CareChatDataSnapshot snapshot,
    DateTime clock,
  ) {
    switch (intent.kind) {
      case CareChatIntentKind.addMedicine:
        final draftNullable = _medicineDraftFromIntent(intent);
        if (draftNullable == null) return null;
        var draft = draftNullable;
        var title = 'Add medicine';
        var summaryLines = _medicineSummaryLines(draft);
        Medicine? existing;

        if (draft.existingId != null) {
          existing = gateway.medicineById(draft.existingId!);
          if (existing != null) {
            title = 'Update existing medicine reminder';
          }
        } else {
          for (final m in snapshot.medicines) {
            if (m.name.toLowerCase() == draft.name.toLowerCase() &&
                m.dosage.toLowerCase() == draft.dosage.toLowerCase()) {
              existing = m;
              draft = CareChatMedicineDraft(
                name: draft.name,
                dosage: draft.dosage,
                frequency: draft.frequency,
                times: draft.times,
                weeklySchedule: draft.weeklySchedule,
                notes: draft.notes,
                instructions: draft.instructions,
                existingId: m.id,
                enabled: draft.enabled,
              );
              title = 'Update existing medicine reminder';
              break;
            }
          }
        }

        if (existing != null) {
          final diff = _medicineBeforeAfterLines(existing, draft);
          final beforeLines = <String>[
            'Medicine: ${draft.name}',
            'Strength: ${draft.dosage}',
            ...diff,
          ];
          summaryLines = beforeLines;
        }

        return CareChatPendingAction(
          id: _uuid.v4(),
          title: title,
          summaryLines: summaryLines,
          intent: intent,
          medicineDraft: draft,
        );
      case CareChatIntentKind.disableMedicine:
      case CareChatIntentKind.enableMedicine:
        return CareChatPendingAction(
          id: _uuid.v4(),
          title: intent.kind == CareChatIntentKind.disableMedicine
              ? 'Disable medicine'
              : 'Enable medicine',
          summaryLines: [
            'Medicine: ${intent.medicineName}',
            intent.kind == CareChatIntentKind.disableMedicine
                ? 'Reminders will be cancelled for this medicine.'
                : 'Reminders will follow your notification settings.',
          ],
          intent: intent,
          targetMedicineId: intent.medicineId,
        );
      case CareChatIntentKind.updateMedicineTime:
        final med = gateway.medicineById(intent.medicineId ?? '');
        if (med == null || intent.timeTo == null) return null;
        return CareChatPendingAction(
          id: _uuid.v4(),
          title: 'Update reminder time',
          summaryLines: [
            'Medicine: ${med.name}',
            'New time: ${formatReminderTime(intent.timeTo!)}',
          ],
          intent: intent,
          targetMedicineId: med.id,
        );
      case CareChatIntentKind.removeMedicineWeekday:
        final med = gateway.medicineById(intent.medicineId ?? '');
        if (med == null || intent.weekdayToRemove == null) return null;
        return CareChatPendingAction(
          id: _uuid.v4(),
          title: 'Remove weekday reminder',
          summaryLines: [
            'Medicine: ${med.name}',
            'Remove: ${careChatWeekdayLabel(intent.weekdayToRemove!)}',
          ],
          intent: intent,
          targetMedicineId: med.id,
        );
      case CareChatIntentKind.markDoseTaken:
        final med = gateway.medicineById(intent.medicineId ?? '');
        if (med == null) return null;
        final time =
            intent.doseTime ??
            medicineTimesForDate(med, clock).firstOrNull ??
            med.times.firstOrNull;
        if (time == null) return null;
        return CareChatPendingAction(
          id: _uuid.v4(),
          title: 'Mark dose taken',
          summaryLines: [
            'Medicine: ${med.name}',
            'Time slot: ${formatReminderTime(time)}',
            'Date: ${isoDate(clock)}',
          ],
          intent: intent.copyWithDoseTime(time),
          targetMedicineId: med.id,
        );
      case CareChatIntentKind.markDoseSkipped:
        final med = gateway.medicineById(intent.medicineId ?? '');
        if (med == null) return null;
        final time =
            intent.doseTime ??
            medicineTimesForDate(med, clock).firstOrNull ??
            med.times.firstOrNull;
        if (time == null) return null;
        return CareChatPendingAction(
          id: _uuid.v4(),
          title: 'Mark dose skipped',
          summaryLines: [
            'Medicine: ${med.name}',
            'Time slot: ${formatReminderTime(time)}',
            'Date: ${isoDate(clock)}',
          ],
          intent: intent.copyWithDoseTime(time),
          targetMedicineId: med.id,
        );
      case CareChatIntentKind.removeMedicine:
        final med = gateway.medicineById(intent.medicineId ?? '');
        if (med == null) return null;
        return CareChatPendingAction(
          id: _uuid.v4(),
          title: 'Remove medicine',
          summaryLines: [
            'Medicine: ${med.name}',
            'Strength: ${med.dosage}',
            'Reminders and saved schedule will be deleted.',
          ],
          intent: intent,
          targetMedicineId: med.id,
        );
      case CareChatIntentKind.snoozeDose:
        final med = gateway.medicineById(intent.medicineId ?? '');
        if (med == null) return null;
        final time =
            intent.doseTime ??
            medicineTimesForDate(med, clock).firstOrNull ??
            med.times.firstOrNull;
        if (time == null) return null;
        final minutes = int.tryParse(intent.notes ?? '') ?? 15;
        return CareChatPendingAction(
          id: _uuid.v4(),
          title: 'Snooze dose reminder',
          summaryLines: [
            'Medicine: ${med.name}',
            'Time slot: ${formatReminderTime(time)}',
            'Snooze for $minutes minutes using the existing reminder engine.',
          ],
          intent: intent.copyWithDoseTime(time),
          targetMedicineId: med.id,
          metadata: {'snoozeMinutes': '$minutes'},
        );
      case CareChatIntentKind.addLabFromText:
      case CareChatIntentKind.addLabFromOcr:
        final draft = intent.labDraft;
        if (draft == null) return null;
        final draftFp = _parseFingerprintFromNotes(draft.notes);
        LabReport? exactFingerprintMatch;
        LabReport? hbDateMatch;
        final draftHb = draft.hemoglobin;
        for (final lab in snapshot.labs) {
          final labFp = _parseFingerprintFromNotes(lab.notes);
          if (exactFingerprintMatch == null &&
              draftFp != null &&
              labFp != null &&
              labFp == draftFp) {
            exactFingerprintMatch = lab;
          }
          if (hbDateMatch == null && draftHb != null) {
            final dateDiff =
                DateTime(lab.date.year, lab.date.month, lab.date.day)
                    .difference(
                      DateTime(
                        draft.date.year,
                        draft.date.month,
                        draft.date.day,
                      ),
                    )
                    .inDays
                    .abs();
            final hbClose = (lab.hemoglobin - draftHb).abs() <= 0.1;
            final ferClose =
                draft.ferritin == null ||
                lab.ferritin == null ||
                (lab.ferritin! - draft.ferritin!).abs() <= 50;
            if (dateDiff <= 1 && hbClose && ferClose) {
              hbDateMatch = lab;
            }
          }
        }
        if (draft.missingRequired().isNotEmpty) return null;
        var title = 'Add lab report';
        final metadata = <String, String>{};
        final baseSummary = _labSummaryLines(draft);
        var summaryLines = baseSummary;
        if (exactFingerprintMatch != null) {
          title = 'Report already saved';
          metadata['versionMode'] = 'newerVersion';
          metadata['duplicateOfLabId'] = exactFingerprintMatch.id;
          summaryLines = [
            'Similar report exists. Add as a new corrected version? Existing is kept.',
            ...baseSummary,
          ];
        } else if (hbDateMatch != null) {
          title = 'Likely corrected version';
          metadata['versionMode'] = 'newerVersion';
          metadata['duplicateOfLabId'] = hbDateMatch.id;
          summaryLines = [
            'Similar report exists. Add as a new corrected version? Existing is kept.',
            ...baseSummary,
          ];
        } else {
          metadata['versionMode'] = 'new';
        }
        return CareChatPendingAction(
          id: _uuid.v4(),
          title: title,
          summaryLines: summaryLines,
          intent: intent,
          labDraft: draft,
          metadata: metadata,
        );
      default:
        return null;
    }
  }

  Future<void> _persist(CareChatPendingAction action, DateTime clock) async {
    switch (action.intent.kind) {
      case CareChatIntentKind.addMedicine:
        final draft = action.medicineDraft!;
        Medicine med;
        if (draft.existingId != null) {
          final existing = gateway.medicineById(draft.existingId!);
          if (existing == null) {
            med = _medicineFromDraft(draft);
          } else {
            final mergedWeekly = _mergeWeeklySlotsDedup(
              existing.weeklySchedule,
              draft.weeklySchedule,
            );
            final newNotes = draft.instructions.isNotEmpty
                ? draft.instructions
                : (draft.notes.isNotEmpty ? draft.notes : existing.notes);
            med = existing.copyWith(
              frequency: draft.frequency,
              times: draft.frequency == 'Custom Weekly'
                  ? const <String>[]
                  : draft.times,
              weeklySchedule: mergedWeekly,
              notes: newNotes,
            );
          }
        } else {
          med = _medicineFromDraft(draft);
        }
        final ok = await gateway.saveMedicine(med);
        if (!ok) throw StateError('Medicine validation failed');
        break;
      case CareChatIntentKind.disableMedicine:
      case CareChatIntentKind.enableMedicine:
        final id = action.targetMedicineId!;
        final med = gateway.medicineById(id);
        if (med == null) throw StateError('Medicine not found');
        final shouldEnable =
            action.intent.kind == CareChatIntentKind.enableMedicine;
        if (med.enabled != shouldEnable) {
          await gateway.toggleMedicine(id);
        }
        break;
      case CareChatIntentKind.updateMedicineTime:
        await _applyTimeUpdate(action);
        break;
      case CareChatIntentKind.removeMedicineWeekday:
        await _applyWeekdayRemoval(action);
        break;
      case CareChatIntentKind.markDoseTaken:
        final time = action.intent.doseTime!;
        await gateway.markDoseTaken(action.targetMedicineId!, time);
        break;
      case CareChatIntentKind.markDoseSkipped:
        final time = action.intent.doseTime!;
        await gateway.markDoseSkipped(action.targetMedicineId!, time);
        break;
      case CareChatIntentKind.removeMedicine:
        final id = action.targetMedicineId!;
        final ok = await gateway.deleteMedicine(id);
        if (!ok) throw StateError('Failed to remove medicine');
        break;
      case CareChatIntentKind.snoozeDose:
        final time = action.intent.doseTime!;
        final minutes =
            int.tryParse(action.metadata['snoozeMinutes'] ?? '') ?? 15;
        await gateway.snoozeDose(
          action.targetMedicineId!,
          time,
          duration: Duration(minutes: minutes),
        );
        break;
      case CareChatIntentKind.addLabFromText:
      case CareChatIntentKind.addLabFromOcr:
        final draft = action.labDraft!;
        final versionMode = action.metadata['versionMode'];
        final duplicateOfLabId = action.metadata['duplicateOfLabId'];
        var notesToSave = draft.notes;
        if (versionMode == 'newerVersion' && duplicateOfLabId != null) {
          final existingChain = _parseNewerVersionOfFromNotes(notesToSave);
          if (existingChain == null) {
            notesToSave = '[newer-version-of:$duplicateOfLabId]\n$notesToSave';
          }
        }
        final lab = gateway.newLab(
          date: draft.date,
          hemoglobin: draft.hemoglobin!,
          ferritin: draft.ferritin,
          wbc: draft.wbc,
          platelets: draft.platelets,
          notes: notesToSave,
        );
        await gateway.saveLab(lab);
        break;
      default:
        throw StateError('Unsupported persist kind');
    }
  }

  Future<void> _applyTimeUpdate(CareChatPendingAction action) async {
    final med = gateway.medicineById(action.targetMedicineId!);
    final newTime = action.intent.timeTo;
    if (med == null || newTime == null) return;
    Medicine updated;
    if (med.frequency == 'Custom Weekly') {
      updated = med.copyWith(
        weeklySchedule: med.weeklySchedule
            .map((s) => s.copyWith(time: newTime))
            .toList(),
      );
    } else {
      updated = med.copyWith(times: [newTime]);
    }
    await gateway.saveMedicine(updated);
  }

  Future<void> _applyWeekdayRemoval(CareChatPendingAction action) async {
    final med = gateway.medicineById(action.targetMedicineId!);
    final weekday = action.intent.weekdayToRemove;
    if (med == null || weekday == null) return;
    final schedule = med.weeklySchedule
        .where((s) => s.weekday != weekday)
        .toList();
    await gateway.saveMedicine(
      med.copyWith(weeklySchedule: schedule, frequency: 'Custom Weekly'),
    );
  }

  CareChatMedicineDraft? _medicineDraftFromIntent(CareChatParsedIntent intent) {
    if (intent.medicineName == null || intent.dosage == null) return null;
    if (intent.times.isEmpty) return null;
    final weekly = <WeeklyReminderSlot>[];
    if (intent.frequency == 'Custom Weekly') {
      for (final day in intent.weekdays) {
        for (final time in intent.times) {
          weekly.add(WeeklyReminderSlot(weekday: day, time: time));
        }
      }
      if (weekly.isEmpty) return null;
    }
    return CareChatMedicineDraft(
      name: intent.medicineName!,
      dosage: intent.dosage!,
      frequency: intent.frequency,
      times: intent.frequency == 'Custom Weekly' ? const [] : intent.times,
      weeklySchedule: weekly,
      notes: intent.notes ?? '',
      instructions: intent.instructions ?? '',
      existingId: intent.medicineId,
    );
  }

  Medicine _medicineFromDraft(CareChatMedicineDraft draft) {
    final base = Medicine(
      id: _uuid.v4(),
      name: draft.name,
      dosage: draft.dosage,
      frequency: draft.frequency,
      times: draft.times,
      color: _defaultMedicineColor,
      notes: draft.instructions.isNotEmpty ? draft.instructions : draft.notes,
      enabled: true,
      createdAt: DateTime.now(),
      weeklySchedule: draft.weeklySchedule,
    );
    return base;
  }

  List<String> _medicineSummaryLines(CareChatMedicineDraft draft) {
    final lines = <String>[
      'Medicine: ${draft.name}',
      'Strength: ${draft.dosage}',
      'Frequency: ${draft.frequency}',
    ];
    if (draft.isCustomWeekly) {
      // One line per day so each weekday keeps its own time(s).
      final byDay = <int, List<String>>{};
      for (final slot in draft.weeklySchedule) {
        byDay.putIfAbsent(slot.weekday, () => <String>[]).add(slot.time);
      }
      final days = byDay.keys.toList()..sort();
      for (final day in days) {
        lines.add(
          '${careChatWeekdayLabel(day)}: '
          '${byDay[day]!.map(formatReminderTime).join(', ')}',
        );
      }
    } else {
      if (draft.frequency == 'Weekly') {
        lines.add('Days: Weekly');
      } else if (draft.frequency != 'As needed') {
        lines.add('Days: Daily');
      }
      lines.add('Time: ${draft.times.map(formatReminderTime).join(', ')}');
    }
    if (draft.instructions.isNotEmpty) {
      lines.add('Instructions: ${draft.instructions}');
    }
    return lines;
  }

  List<String> _labSummaryLines(CareChatLabDraft draft) {
    return [
      'Date: ${isoDate(draft.date)}',
      if (draft.hemoglobin != null)
        'Hb: ${draft.hemoglobin!.toStringAsFixed(1)}',
      if (draft.ferritin != null)
        'Ferritin: ${draft.ferritin!.toStringAsFixed(0)}',
      if (draft.wbc != null) 'WBC: ${draft.wbc!.toStringAsFixed(1)}',
      if (draft.platelets != null) 'Platelets: ${draft.platelets}',
      if (draft.uncertainFields.isNotEmpty)
        'Review: ${draft.uncertainFields.join(', ')}',
      'Source: ${draft.source}',
    ];
  }

  CareChatMessage _assistant(
    DateTime clock,
    String text, {
    String? sourceLabel,
    String? cardType,
  }) => CareChatMessage(
    id: _uuid.v4(),
    role: CareChatMessageRole.assistant,
    text: text,
    createdAt: clock,
    sourceLabel: sourceLabel,
    cardType: cardType,
  );
}

extension on CareChatParsedIntent {
  CareChatParsedIntent copyWithLabDraft(CareChatLabDraft draft) =>
      CareChatParsedIntent(kind: kind, labDraft: draft, rawText: rawText);

  CareChatParsedIntent copyWithDoseTime(String time) => CareChatParsedIntent(
    kind: kind,
    medicineId: medicineId,
    medicineName: medicineName,
    doseTime: time,
    notes: notes,
    rawText: rawText,
  );
}
