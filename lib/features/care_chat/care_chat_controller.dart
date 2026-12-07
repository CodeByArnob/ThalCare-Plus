import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../core/care_chat/care_chat_attachment_handler.dart';
import '../../core/care_chat/care_chat_engine.dart';
import '../../core/services/safe_diagnostics.dart';
import '../../core/care_chat/care_chat_history_store.dart';
import '../../core/care_chat/care_chat_models.dart';
import '../../core/care_chat/care_chat_text_utils.dart';
import '../../core/providers/medicine_provider.dart';
import '../../core/services/storage_service.dart';
import '../../shared/models/app_models.dart';
import 'medicine_provider_care_chat_gateway.dart';

const _uuid = Uuid();

/// Labels for the UI-only status indicator shown while [CareChatController.isBusy]
/// is true. They describe local work only — no AI/ML model and no external API
/// is involved.
const _labelChecking = 'Checking your local records…';
const _labelReadingLab = 'Reading lab values…';
const _labelDuplicateCheck = 'Looking for duplicate reports…';
const _labelPreparingPreview = 'Preparing preview…';
const _labelSaving = 'Saving to your local records…';
const _labelVerifyReminder = 'Verifying reminder ownership…';
const _labelExtractingPdf = 'Extracting PDF text…';
const _labelVerifyingDate = 'Verifying report date…';

/// Short, UI-only pause so the thinking/typing indicator is actually painted
/// while the deterministic local engine prepares its answer.
const _uiThinkingPause = Duration(milliseconds: 650);

@visibleForTesting
Map<String, String> computeCareChatSuccessMetadata(
  CareChatPendingAction? action,
) {
  final info = <String, String>{};
  if (action == null) return info;
  final kind = action.intent.kind;
  final isMedicineIntent =
      kind == CareChatIntentKind.addMedicine ||
      kind == CareChatIntentKind.updateMedicineTime ||
      kind == CareChatIntentKind.enableMedicine ||
      kind == CareChatIntentKind.disableMedicine ||
      kind == CareChatIntentKind.removeMedicineWeekday ||
      kind == CareChatIntentKind.markDoseTaken ||
      kind == CareChatIntentKind.markDoseSkipped ||
      kind == CareChatIntentKind.snoozeDose ||
      kind == CareChatIntentKind.removeMedicine;
  final isLabIntent =
      kind == CareChatIntentKind.addLabFromText ||
      kind == CareChatIntentKind.addLabFromOcr;
  if (isMedicineIntent) {
    info['category'] = 'medicine';
    if (action.medicineDraft?.existingId != null) {
      info['existingId'] = action.medicineDraft!.existingId!;
      info['isUpdate'] = 'true';
    } else if (action.targetMedicineId != null) {
      info['existingId'] = action.targetMedicineId!;
      info['isUpdate'] = 'true';
    } else if (kind != CareChatIntentKind.addMedicine) {
      info['isUpdate'] = 'true';
    }
  } else if (isLabIntent) {
    info['category'] = 'lab';
    if (action.metadata['duplicateOfLabId'] != null) {
      info['isUpdate'] = 'true';
    }
  }
  return info;
}

class CareChatController extends ChangeNotifier {
  CareChatController({
    required MedicineProvider provider,
    required StorageService storage,
    CareChatEngine? engine,
    CareChatAttachmentHandler? attachments,
  }) : _engine = engine ?? CareChatEngine(),
       _history = CareChatHistoryStore(storage),
       _attachments = attachments ?? CareChatAttachmentHandler() {
    _engine.bindGateway(MedicineProviderCareChatGateway(provider));
    _provider = provider;
  }

  final CareChatEngine _engine;
  final CareChatHistoryStore _history;
  final CareChatAttachmentHandler _attachments;
  late final MedicineProvider _provider;

  List<CareChatMessage> messages = [];
  CareChatPendingAction? pendingAction;
  CareChatInteractionMode mode = CareChatInteractionMode.read;
  bool isBusy = false;
  bool loaded = false;

  /// Status text rendered by the typing indicator while [isBusy] is true.
  String busyLabel = _labelChecking;

  /// Metadata about the last successful saved action so the UI can render
  /// quick-action chips (Open Medicines / Open Reports / View Reminder).
  /// Reset on any user action or on cancel.
  Map<String, String> lastSavedAction = const {};

  /// True when the last Confirm & Save failed and the pending action is still open.
  bool saveFailed = false;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  Future<void> _pauseForIndicator() => Future<void>.delayed(_uiThinkingPause);

  Future<void> initialize() async {
    if (loaded) return;
    messages = await _history.load();
    loaded = true;
    _notify();
  }

  Future<void> sendUserMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || isBusy) return;
    isBusy = true;
    busyLabel = _labelChecking;
    lastSavedAction = const {};
    saveFailed = false;
    final now = DateTime.now();
    messages = [
      ...messages,
      CareChatMessage(
        id: _uuid.v4(),
        role: CareChatMessageRole.user,
        text: trimmed,
        createdAt: now,
      ),
    ];
    _notify();

    await _pauseForIndicator();
    if (_disposed) return;
    busyLabel = _labelPreparingPreview;
    _notify();
    final result = _engine.ingestUserText(trimmed, now: now);
    _applyTurn(result);
    isBusy = false;
    await _persistHistory();
    _notify();
  }

  Future<void> sendQuickAction(String phrase) => sendUserMessage(phrase);

  Future<void> importPdfAttachment(List<int> bytes) async {
    if (bytes.isEmpty || isBusy) return;
    await _runAttachmentExtract(
      busy: _labelExtractingPdf,
      emptyMessage:
          'This PDF is scanned or not readable offline. Please paste the report text.',
      extract: () => _attachments.extractPdfText(Uint8List.fromList(bytes)),
    );
  }

  Future<void> submitUnreadableAttachment(String message) async {
    if (isBusy) return;
    messages = [
      ...messages,
      CareChatMessage(
        id: _uuid.v4(),
        role: CareChatMessageRole.assistant,
        text: message,
        createdAt: DateTime.now(),
        cardType: 'action_error',
      ),
    ];
    _notify();
    await _persistHistory();
  }

  Future<void> _runAttachmentExtract({
    required String busy,
    required String emptyMessage,
    required Future<String?> Function() extract,
  }) async {
    isBusy = true;
    busyLabel = busy;
    lastSavedAction = const {};
    saveFailed = false;
    _notify();
    await _pauseForIndicator();
    if (_disposed) return;
    String? text;
    try {
      text = await extract();
    } catch (e) {
      logSafeFailure(SafeDiagnosticEvent.careChatAttachmentFailure, e);
      text = null;
    }
    if (_disposed) return;
    isBusy = false;
    _notify();
    if (text == null || text.trim().isEmpty) {
      await submitUnreadableAttachment(emptyMessage);
      return;
    }
    await submitOcrOrPastedLabText(text);
  }

  Future<void> submitOcrOrPastedLabText(String text) async {
    if (text.trim().isEmpty || isBusy) return;
    isBusy = true;
    busyLabel = _labelReadingLab;
    lastSavedAction = const {};
    saveFailed = false;
    final now = DateTime.now();
    messages = [
      ...messages,
      CareChatMessage(
        id: _uuid.v4(),
        role: CareChatMessageRole.user,
        text: '[Lab document text]\n$text',
        createdAt: now,
        cardType: 'attachment',
      ),
    ];
    _notify();
    await _pauseForIndicator();
    if (_disposed) return;
    busyLabel = _labelDuplicateCheck;
    _notify();
    await _pauseForIndicator();
    if (_disposed) return;
    busyLabel = _labelVerifyingDate;
    _notify();
    final result = _engine.ingestLabOcrText(text, now: now);
    busyLabel = _labelPreparingPreview;
    _notify();
    _applyTurn(result);
    isBusy = false;
    await _persistHistory();
    _notify();
  }

  Future<void> confirmPending() async {
    if (pendingAction == null || isBusy) return;
    isBusy = true;
    busyLabel = _labelVerifyReminder;
    final actionAtStart = pendingAction;
    _notify();
    await _pauseForIndicator();
    if (_disposed) return;
    busyLabel = _labelSaving;
    _notify();
    final result = await _engine.confirmPending();
    if (_disposed) return;

    final failed = result.pending != null;
    saveFailed = failed;
    lastSavedAction = failed
        ? const {}
        : computeCareChatSuccessMetadata(actionAtStart);

    final assistantWithCard = <CareChatMessage>[];
    for (var i = 0; i < result.assistantMessages.length; i++) {
      final msg = result.assistantMessages[i];
      if (i == 0) {
        assistantWithCard.add(
          CareChatMessage(
            id: msg.id,
            role: msg.role,
            text: msg.text,
            createdAt: msg.createdAt,
            sourceLabel: msg.sourceLabel,
            sourceDate: msg.sourceDate,
            cardType: failed ? 'action_error' : 'action_success',
            metadata: lastSavedAction,
          ),
        );
      } else {
        assistantWithCard.add(msg);
      }
    }

    _applyTurn(
      CareChatTurnResult(
        assistantMessages: assistantWithCard,
        pending: result.pending,
        mode: result.mode,
      ),
    );
    isBusy = false;
    await _persistHistory();
    _notify();
  }

  void cancelPending() {
    _engine.cancelPending();
    pendingAction = null;
    mode = CareChatInteractionMode.read;
    lastSavedAction = const {};
    saveFailed = false;
    messages = [
      ...messages,
      CareChatMessage(
        id: _uuid.v4(),
        role: CareChatMessageRole.system,
        text: 'Action cancelled. No changes were saved.',
        createdAt: DateTime.now(),
      ),
    ];
    _notify();
    _persistHistory();
  }

  void updatePendingLabDate(DateTime date) {
    final pending = pendingAction;
    final draft = pending?.labDraft;
    if (draft == null) return;
    final updatedUncertain = Set<String>.from(draft.uncertainFields);
    updatedUncertain.remove('Date');
    updatedUncertain.remove('date');
    final updated = draft.copyWith(
      date: date,
      uncertainFields: updatedUncertain,
    );
    pendingAction = _engine.updatePendingLabDraft(updated);
    _notify();
  }

  CareChatPendingAction? editPendingMedicineTime(
    String newTime, {
    int? weekday,
    int? removeWeekday,
  }) {
    final pending = pendingAction;
    final draft = pending?.medicineDraft;
    if (draft == null) return pendingAction;
    final canonical =
        careChatParseBanglaTimePhrase(newTime) ??
        (careChatParseAllTimes(newTime).isNotEmpty
            ? careChatParseAllTimes(newTime).first
            : null);
    if (canonical == null) return pendingAction;

    List<String> newTimes;
    List<WeeklyReminderSlot> newWeekly;

    if (draft.isCustomWeekly) {
      final weekly = List<WeeklyReminderSlot>.from(draft.weeklySchedule);
      if (weekday != null) {
        final idx = weekly.indexWhere((s) => s.weekday == weekday);
        if (idx >= 0) {
          weekly[idx] = weekly[idx].copyWith(time: canonical);
        } else {
          weekly.add(WeeklyReminderSlot(weekday: weekday, time: canonical));
        }
      } else if (removeWeekday != null) {
        weekly.removeWhere((s) => s.weekday == removeWeekday);
      } else {
        for (var i = 0; i < weekly.length; i++) {
          weekly[i] = weekly[i].copyWith(time: canonical);
        }
      }
      newWeekly = weekly;
      newTimes = const [];
    } else {
      newTimes = [canonical];
      newWeekly = const [];
    }

    final updatedDraft = CareChatMedicineDraft(
      name: draft.name,
      dosage: draft.dosage,
      frequency: draft.frequency,
      times: newTimes,
      weeklySchedule: newWeekly,
      notes: draft.notes,
      instructions: draft.instructions,
      existingId: draft.existingId,
      enabled: draft.enabled,
    );
    pendingAction = _engine.updatePendingMedicineDraft(updatedDraft);
    _notify();
    return pendingAction;
  }

  CareChatPendingAction? updatePendingLabHb(double hb) {
    final pending = pendingAction;
    final draft = pending?.labDraft;
    if (draft == null) return pendingAction;
    final updatedUncertain = Set<String>.from(draft.uncertainFields);
    updatedUncertain.remove('Hb');
    final updated = draft.copyWith(
      hemoglobin: hb,
      uncertainFields: updatedUncertain,
    );
    pendingAction = _engine.updatePendingLabDraft(updated);
    _notify();
    return pendingAction;
  }

  CareChatPendingAction? updatePendingLabReportType(String type) {
    final pending = pendingAction;
    final draft = pending?.labDraft;
    if (draft == null) return pendingAction;
    final updatedNotes = StringBuffer();
    final existingLines = draft.notes.split('\n');
    var foundReportType = false;
    for (final line in existingLines) {
      if (line.startsWith('[reportType:')) {
        updatedNotes.writeln('[reportType:$type]');
        foundReportType = true;
      } else {
        updatedNotes.writeln(line);
      }
    }
    if (!foundReportType) {
      final buf = StringBuffer();
      buf.writeln('[reportType:$type]');
      buf.write(updatedNotes.toString());
      final updated = CareChatLabDraft(
        date: draft.date,
        hemoglobin: draft.hemoglobin,
        ferritin: draft.ferritin,
        wbc: draft.wbc,
        platelets: draft.platelets,
        notes: buf.toString().trimRight(),
        uncertainFields: draft.uncertainFields,
        source: draft.source,
        reportType: type,
        patientName: draft.patientName,
        patientId: draft.patientId,
      );
      pendingAction = _engine.updatePendingLabDraft(updated);
    } else {
      final updated = CareChatLabDraft(
        date: draft.date,
        hemoglobin: draft.hemoglobin,
        ferritin: draft.ferritin,
        wbc: draft.wbc,
        platelets: draft.platelets,
        notes: updatedNotes.toString().trimRight(),
        uncertainFields: draft.uncertainFields,
        source: draft.source,
        reportType: type,
        patientName: draft.patientName,
        patientId: draft.patientId,
      );
      pendingAction = _engine.updatePendingLabDraft(updated);
    }
    _notify();
    return pendingAction;
  }

  void _applyTurn(CareChatTurnResult result) {
    messages = [...messages, ...result.assistantMessages];
    pendingAction = result.pending ?? _engine.pendingAction;
    mode = result.mode;
    _provider.dashboardSummary; // refresh derived snapshot on next read
  }

  Future<void> _persistHistory() => _history.save(messages);

  Future<void> clearChatHistory() async {
    messages = [];
    pendingAction = null;
    mode = CareChatInteractionMode.read;
    lastSavedAction = const {};
    saveFailed = false;
    _engine.cancelPending();
    await _history.clear();
    _notify();
  }
}
