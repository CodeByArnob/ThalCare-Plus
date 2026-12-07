import 'package:intl/intl.dart';

import '../../shared/models/app_models.dart';
import '../utils/medicine_schedule.dart';
import '../utils/time_format.dart';
import 'care_chat_models.dart';

class CareChatReadHandler {
  static List<CareChatMessage> answer(
    CareChatParsedIntent intent,
    CareChatDataSnapshot data,
    String messageId,
  ) {
    switch (intent.kind) {
      case CareChatIntentKind.quickAction:
        return _quickAction(intent.quickActionId!, data, messageId);
      case CareChatIntentKind.queryLastTransfusion:
        return [_lastTransfusion(data, messageId)];
      case CareChatIntentKind.queryNextTransfusion:
        return [_nextTransfusion(data, messageId)];
      case CareChatIntentKind.queryTodayMedicineCount:
        return [_todayMedicineCount(data, messageId)];
      case CareChatIntentKind.queryTodayMedicines:
        return [_todayMedicines(data, messageId)];
      case CareChatIntentKind.queryLatestHb:
        return [_latestHb(data, intent.hbCount, messageId)];
      case CareChatIntentKind.queryLatestFerritin:
        return [_latestFerritin(data, messageId)];
      case CareChatIntentKind.queryPendingDoses:
        return [_pendingDoses(data, messageId)];
      case CareChatIntentKind.queryBloodGroup:
        return [_bloodGroup(data, messageId)];
      case CareChatIntentKind.queryWeeklyMedicineSchedule:
        return [_weeklySchedule(data, messageId)];
      case CareChatIntentKind.queryAdherence:
        return [_adherence(data, messageId)];
      case CareChatIntentKind.queryReportDates:
        return [_reportDates(data, intent.hbCount, messageId)];
      case CareChatIntentKind.queryLastReportByType:
        return [
          _lastReportByType(data, intent.reportType, intent.hbCount, messageId),
        ];
      case CareChatIntentKind.queryReferenceInfo:
        return [
          CareChatMessage(
            id: messageId,
            role: CareChatMessageRole.assistant,
            text: intent.referenceTopic ?? '',
            createdAt: data.now,
            sourceLabel: 'Reference (bundled)',
            cardType: 'reference',
          ),
        ];
      case CareChatIntentKind.outOfScopeMedicalAdvice:
        return [
          CareChatMessage(
            id: messageId,
            role: CareChatMessageRole.assistant,
            text:
                'CareChat only works with your stored ThalCare+ records and '
                'predefined reference notes. It cannot diagnose, recommend '
                'treatment, or guess clinical values. Please consult your '
                'doctor for medical decisions.',
            createdAt: data.now,
            cardType: 'safety',
          ),
        ];
      case CareChatIntentKind.unknown:
        return [
          CareChatMessage(
            id: messageId,
            role: CareChatMessageRole.assistant,
            text:
                'I could not match that to a stored-data question or a '
                'supported command. Try quick actions like “Today’s Medicines”, '
                '“Latest Hb”, or “Hydrea 500 daily at 8 PM reminder”.',
            createdAt: data.now,
          ),
        ];
      default:
        return const [];
    }
  }

  static List<CareChatMessage> _quickAction(
    String id,
    CareChatDataSnapshot data,
    String messageId,
  ) {
    switch (id) {
      case 'today_medicines':
        return [_todayMedicines(data, messageId)];
      case 'tomorrow_medicines':
        return [_tomorrowMedicines(data, messageId)];
      case 'latest_hb':
        return [_latestHb(data, 1, messageId)];
      case 'latest_ferritin':
        return [_latestFerritin(data, messageId)];
      case 'last_transfusion':
        return [_lastTransfusion(data, messageId)];
      case 'next_transfusion':
        return [_nextTransfusion(data, messageId)];
      case 'adherence':
        return [_adherence(data, messageId)];
      case 'add_medicine':
        return [
          CareChatMessage(
            id: messageId,
            role: CareChatMessageRole.assistant,
            text:
                'Tell me the medicine name, strength, days and time(s). '
                'Examples:\n'
                '• Hydrea 500 mg daily 8 PM reminder\n'
                '• Deferoxamine 500 mg দিনে তিনবার সকাল ৮টা, দুপুর ২টা, রাত ১০টায়\n'
                '• Folic Acid 5 mg saturday monday 10 AM reminder\n'
                'You will see a preview first. Nothing is saved until you tap '
                'Confirm & Save.',
            createdAt: data.now,
            sourceLabel: 'Quick Action',
          ),
        ];
      default:
        return [
          CareChatMessage(
            id: messageId,
            role: CareChatMessageRole.assistant,
            text:
                'Use the command bar to add records. Confirmation is required.',
            createdAt: data.now,
          ),
        ];
    }
  }

  static CareChatMessage _lastTransfusion(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    final last = data.transfusions.isEmpty
        ? null
        : (List<Transfusion>.from(
            data.transfusions,
          )..sort((a, b) => b.date.compareTo(a.date))).first;
    if (last == null) {
      return CareChatMessage(
        id: messageId,
        role: CareChatMessageRole.assistant,
        text:
            'রেকর্ড পাওয়া যায়নি. No transfusion history is stored in ThalCare+ yet.',
        createdAt: data.now,
        sourceLabel: 'From Transfusion History',
      );
    }
    final date = DateFormat.yMMMd().format(last.date);
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text:
          'Your last recorded transfusion was on $date'
          '${last.hemoglobin > 0 ? ' (pre Hb ${last.hemoglobin.toStringAsFixed(1)})' : ''}.',
      createdAt: data.now,
      sourceLabel: 'From Transfusion History',
      sourceDate: date,
      cardType: 'transfusion',
    );
  }

  static CareChatMessage _nextTransfusion(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    final next = resolveNextExpected(
      settings: data.settings,
      transfusions: data.transfusions,
      prediction: data.cyclePrediction,
    ).date;
    if (next == null) {
      return CareChatMessage(
        id: messageId,
        role: CareChatMessageRole.assistant,
        text:
            'রেকর্ড পাওয়া যায়নি. Next transfusion date is not stored or '
            'cannot be calculated from your current records.',
        createdAt: data.now,
        sourceLabel: 'From Transfusion Schedule',
      );
    }
    final formatted = DateFormat.yMMMd().format(next);
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text: 'Next expected transfusion: $formatted.',
      createdAt: data.now,
      sourceLabel: 'From Transfusion Schedule',
      sourceDate: formatted,
      cardType: 'transfusion',
    );
  }

  static CareChatMessage _todayMedicineCount(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text:
          'Today you have ${data.dashboard.totalDoses} scheduled dose(s) '
          'across active medicines.',
      createdAt: data.now,
      sourceLabel: 'From Medicines',
      sourceDate: DateFormat.yMMMd().format(data.now),
      cardType: 'medicine',
    );
  }

  static CareChatMessage _todayMedicines(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    final lines = <String>[];
    for (final med in data.medicines.where((m) => m.enabled)) {
      for (final time in medicineTimesForDate(med, data.now)) {
        lines.add('${med.name} (${med.dosage}) at ${formatReminderTime(time)}');
      }
    }
    if (lines.isEmpty) {
      return CareChatMessage(
        id: messageId,
        role: CareChatMessageRole.assistant,
        text:
            'রেকর্ড পাওয়া যায়নি. No medicines are scheduled for today in your stored records.',
        createdAt: data.now,
        sourceLabel: 'From Medicines',
      );
    }
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text: "Today's medicines:\n${lines.map((e) => '• $e').join('\n')}",
      createdAt: data.now,
      sourceLabel: 'From Medicines',
      sourceDate: DateFormat.yMMMd().format(data.now),
      cardType: 'medicine',
    );
  }

  static CareChatMessage _tomorrowMedicines(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    // Calendar construction follows the local DateTime convention already
    // used by CareChat and the Asia/Dhaka reminder scheduler. It deliberately
    // does not create a second timezone or schedule implementation.
    final tomorrow = DateTime(data.now.year, data.now.month, data.now.day + 1);
    final lines = <String>[];
    for (final med in data.medicines.where((m) => m.enabled)) {
      for (final time in medicineTimesForDate(med, tomorrow)) {
        final scheduleType = med.frequency == 'Custom Weekly'
            ? 'Custom Weekly'
            : 'Daily (${med.frequency})';
        lines.add(
          '${med.name} (${med.dosage}) — ${formatReminderTime(time)} • $scheduleType',
        );
      }
    }
    if (lines.isEmpty) {
      return CareChatMessage(
        id: messageId,
        role: CareChatMessageRole.assistant,
        text:
            'আগামীকালের জন্য কোনো ওষুধ নির্ধারিত নেই।\nNo medicines are scheduled for tomorrow.',
        createdAt: data.now,
        sourceLabel: 'From Medicines',
        sourceDate: DateFormat.yMMMd().format(tomorrow),
      );
    }
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text: "Tomorrow's medicines:\n${lines.map((e) => '• $e').join('\n')}",
      createdAt: data.now,
      sourceLabel: 'From Medicines',
      sourceDate: DateFormat.yMMMd().format(tomorrow),
      cardType: 'medicine',
    );
  }

  static CareChatMessage _latestHb(
    CareChatDataSnapshot data,
    int count,
    String messageId,
  ) {
    final sorted = List<LabReport>.from(data.labs)
      ..sort((a, b) => b.date.compareTo(a.date));
    final withHb = sorted.where((l) => l.hemoglobin > 0).take(count).toList();
    if (withHb.isEmpty) {
      return CareChatMessage(
        id: messageId,
        role: CareChatMessageRole.assistant,
        text: 'রেকর্ড পাওয়া যায়নি. No Hb values are stored in Lab Records.',
        createdAt: data.now,
        sourceLabel: 'From Lab Records',
      );
    }
    final lines = withHb
        .map(
          (l) =>
              '${DateFormat.yMMMd().format(l.date)}: ${l.hemoglobin.toStringAsFixed(1)} g/dL',
        )
        .join('\n');
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text: 'Recent Hb:\n$lines',
      createdAt: data.now,
      sourceLabel: 'From Lab Records',
      sourceDate: DateFormat.yMMMd().format(withHb.first.date),
      cardType: 'lab',
    );
  }

  static CareChatMessage _latestFerritin(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    final sorted = List<LabReport>.from(data.labs)
      ..sort((a, b) => b.date.compareTo(a.date));
    LabReport? latest;
    for (final lab in sorted) {
      if (lab.ferritin != null && lab.ferritin! > 0) {
        latest = lab;
        break;
      }
    }
    if (latest == null) {
      return CareChatMessage(
        id: messageId,
        role: CareChatMessageRole.assistant,
        text:
            'রেকর্ড পাওয়া যায়নি. No Ferritin value is stored in Lab Records.',
        createdAt: data.now,
        sourceLabel: 'From Lab Records',
      );
    }
    final date = DateFormat.yMMMd().format(latest.date);
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text:
          'Latest Ferritin: ${latest.ferritin!.toStringAsFixed(0)} ng/mL ($date).',
      createdAt: data.now,
      sourceLabel: 'From Lab Records',
      sourceDate: date,
      cardType: 'lab',
    );
  }

  static CareChatMessage _pendingDoses(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text:
          'Pending doses today: ${data.dashboard.pendingDoses} '
          '(Taken ${data.dashboard.takenDoses}, Skipped ${data.dashboard.skippedDoses}).',
      createdAt: data.now,
      sourceLabel: 'From Dose Tracking',
      sourceDate: DateFormat.yMMMd().format(data.now),
      cardType: 'adherence',
    );
  }

  static CareChatMessage _bloodGroup(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    final bg = data.settings.bloodType.trim();
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text: bg.isEmpty
          ? 'রেকর্ড পাওয়া যায়নি. Blood group is not stored in your Patient Profile.'
          : 'Blood group: $bg.',
      createdAt: data.now,
      sourceLabel: 'From Patient Profile',
    );
  }

  static CareChatMessage _weeklySchedule(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    final lines = <String>[];
    for (final med in data.medicines.where((m) => m.enabled)) {
      lines.add('${med.name}: ${medicineScheduleLabel(med)}');
    }
    if (lines.isEmpty) {
      return CareChatMessage(
        id: messageId,
        role: CareChatMessageRole.assistant,
        text: 'রেকর্ড পাওয়া যায়নি. No active medicine schedules are stored.',
        createdAt: data.now,
        sourceLabel: 'From Medicines',
      );
    }
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text: 'Weekly / daily schedules:\n${lines.map((e) => '• $e').join('\n')}',
      createdAt: data.now,
      sourceLabel: 'From Medicines',
      cardType: 'medicine',
    );
  }

  static CareChatMessage _adherence(
    CareChatDataSnapshot data,
    String messageId,
  ) {
    final pct = data.dashboard.completionPercent.toStringAsFixed(0);
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text:
          "Today's adherence: $pct% "
          '(${data.dashboard.takenDoses}/${data.dashboard.totalDoses} doses taken).',
      createdAt: data.now,
      sourceLabel: 'From Dose Tracking',
      sourceDate: DateFormat.yMMMd().format(data.now),
      cardType: 'adherence',
    );
  }

  static CareChatMessage _reportDates(
    CareChatDataSnapshot data,
    int count,
    String messageId,
  ) {
    final sorted = List<LabReport>.from(data.labs)
      ..sort((a, b) => b.date.compareTo(a.date));
    final withValues = sorted
        .where((l) => l.hemoglobin > 0)
        .take(count)
        .toList();
    if (withValues.isEmpty) {
      return CareChatMessage(
        id: messageId,
        role: CareChatMessageRole.assistant,
        text: 'রেকর্ড পাওয়া যায়নি. No lab reports are stored yet.',
        createdAt: data.now,
        sourceLabel: 'From Lab Records',
      );
    }
    final lines = withValues
        .map((l) {
          final date = DateFormat.yMMMd().format(l.date);
          final hb = l.hemoglobin.toStringAsFixed(1);
          final fer = (l.ferritin != null && l.ferritin! > 0)
              ? ', Ferritin ${l.ferritin!.toStringAsFixed(0)}'
              : '';
          return '• $date. Hb $hb g/dL$fer';
        })
        .join('\n');
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text: 'Last ${withValues.length} lab report(s):\n$lines',
      createdAt: data.now,
      sourceLabel: 'From Lab Records',
      sourceDate: DateFormat.yMMMd().format(withValues.first.date),
      cardType: 'lab',
    );
  }

  static CareChatMessage _lastReportByType(
    CareChatDataSnapshot data,
    String? reportType,
    int count,
    String messageId,
  ) {
    final sorted = List<LabReport>.from(data.labs)
      ..sort((a, b) => b.date.compareTo(a.date));
    Iterable<LabReport> filtered = sorted;
    if (reportType == 'hb') {
      filtered = sorted.where((l) => l.hemoglobin > 0);
    } else if (reportType == 'ferritin') {
      filtered = sorted.where((l) => l.ferritin != null && l.ferritin! > 0);
    }
    final limited = filtered.take(count).toList();
    if (limited.isEmpty) {
      final label = reportType == 'hb'
          ? 'Hb'
          : (reportType == 'ferritin' ? 'Ferritin' : 'lab');
      return CareChatMessage(
        id: messageId,
        role: CareChatMessageRole.assistant,
        text: 'রেকর্ড পাওয়া যায়নি. No $label reports are stored yet.',
        createdAt: data.now,
        sourceLabel: 'From Lab Records',
      );
    }
    final label = reportType == 'hb'
        ? 'Hb'
        : (reportType == 'ferritin' ? 'Ferritin' : 'Lab');
    final lines = limited
        .map((l) {
          final date = DateFormat.yMMMd().format(l.date);
          if (reportType == 'hb') {
            return '• $date. ${l.hemoglobin.toStringAsFixed(1)} g/dL';
          }
          if (reportType == 'ferritin') {
            return '• $date. ${l.ferritin!.toStringAsFixed(0)} ng/mL';
          }
          final hb = l.hemoglobin > 0
              ? ', Hb ${l.hemoglobin.toStringAsFixed(1)}'
              : '';
          final fer = (l.ferritin != null && l.ferritin! > 0)
              ? ', Ferritin ${l.ferritin!.toStringAsFixed(0)}'
              : '';
          return '• $date$hb$fer';
        })
        .join('\n');
    return CareChatMessage(
      id: messageId,
      role: CareChatMessageRole.assistant,
      text: 'Last ${limited.length} $label report(s):\n$lines',
      createdAt: data.now,
      sourceLabel: 'From Lab Records',
      sourceDate: DateFormat.yMMMd().format(limited.first.date),
      cardType: 'lab',
    );
  }
}
