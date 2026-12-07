import '../../shared/models/app_models.dart';
import 'time_format.dart';

/// Returns canonical medicine times applicable to [date]. Daily schedules keep
/// their legacy behaviour; Custom Weekly schedules only exist on selected days.
List<String> medicineTimesForDate(Medicine medicine, DateTime date) {
  final raw = medicine.frequency == 'Custom Weekly'
      ? medicine.weeklySchedule
            .where((slot) => slot.weekday == date.weekday)
            .map((slot) => slot.time)
      : medicine.times;
  final times = raw.map(canonicalTime).where(_isCanonicalTime).toSet().toList()
    ..sort();
  return times;
}

String medicineScheduleLabel(Medicine medicine) {
  if (medicine.frequency != 'Custom Weekly') {
    return formatReminderSchedule(medicine.times);
  }
  final slots = medicine.weeklySchedule.toList()
    ..sort(
      (a, b) => a.weekday != b.weekday
          ? a.weekday.compareTo(b.weekday)
          : canonicalTime(a.time).compareTo(canonicalTime(b.time)),
    );
  return slots
      .map(
        (slot) =>
            '${weekdayName(slot.weekday, short: true)} ${formatReminderTime(slot.time)}',
      )
      .join(', ');
}

DateTime? nextMedicineOccurrence(Medicine medicine, DateTime now) {
  if (medicine.frequency != 'Custom Weekly') {
    return _nextDaily(medicineTimesForDate(medicine, now), now);
  }
  DateTime? next;
  for (var offset = 0; offset <= 7; offset++) {
    final date = DateTime(now.year, now.month, now.day + offset);
    for (final time in medicineTimesForDate(medicine, date)) {
      final parts = time.split(':');
      final candidate = DateTime(
        date.year,
        date.month,
        date.day,
        int.parse(parts[0]),
        int.parse(parts[1]),
      );
      if (candidate.isAfter(now) &&
          (next == null || candidate.isBefore(next))) {
        next = candidate;
      }
    }
  }
  return next;
}

DateTime? _nextDaily(List<String> times, DateTime now) {
  DateTime? next;
  for (final time in times) {
    final parts = time.split(':');
    var candidate = DateTime(
      now.year,
      now.month,
      now.day,
      int.parse(parts[0]),
      int.parse(parts[1]),
    );
    if (!candidate.isAfter(now)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    if (next == null || candidate.isBefore(next)) next = candidate;
  }
  return next;
}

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
