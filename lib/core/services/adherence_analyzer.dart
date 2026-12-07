import '../../shared/models/app_models.dart';
import '../utils/medicine_schedule.dart';

class AdherenceAnalyzer {
  const AdherenceAnalyzer();

  AdherenceInsight analyze({
    required List<Medicine> medicines,
    required List<DoseHistoryEntry> history,
    required DateTime now,
  }) {
    final active = medicines.where((m) => m.enabled).toList();
    if (active.isEmpty) {
      return const AdherenceInsight(
        totalDoses: 0,
        takenDoses: 0,
        skippedDoses: 0,
        adherencePercent: 0,
        frequentlySkippedMedicineIds: [],
        inactiveMedicineIds: [],
        improvedThisWeek: false,
      );
    }
    final since = _dateOnly(now).subtract(const Duration(days: 30));
    final recentHistory = history
        .where((entry) => _parse(entry.date)?.isBefore(since) == false)
        .toList();
    var total = 0;
    var taken = 0;
    var skipped = 0;
    final skippedByMedicine = <String, int>{};
    final touchedByMedicine = <String, int>{};

    for (final entry in recentHistory) {
      final date = _parse(entry.date);
      if (date == null) continue;
      for (final medicine in active) {
        for (final time in medicineTimesForDate(medicine, date)) {
          final key = '${medicine.id}|$time';
          if (entry.takenSlots.contains(key) ||
              entry.skippedSlots.contains(key)) {
            total++;
            touchedByMedicine[medicine.id] =
                (touchedByMedicine[medicine.id] ?? 0) + 1;
          }
          if (entry.takenSlots.contains(key)) taken++;
          if (entry.skippedSlots.contains(key)) {
            skipped++;
            skippedByMedicine[medicine.id] =
                (skippedByMedicine[medicine.id] ?? 0) + 1;
          }
        }
      }
    }

    final frequentlySkipped = active
        .where((medicine) {
          final misses = skippedByMedicine[medicine.id] ?? 0;
          final touches = touchedByMedicine[medicine.id] ?? 0;
          return misses >= 3 && touches > 0 && misses / touches >= 0.4;
        })
        .map((medicine) => medicine.id)
        .toList();
    final inactive = active
        .where((medicine) {
          final age = now.difference(medicine.createdAt).inDays;
          return age >= 7 && (touchedByMedicine[medicine.id] ?? 0) == 0;
        })
        .map((medicine) => medicine.id)
        .toList();

    return AdherenceInsight(
      totalDoses: total,
      takenDoses: taken,
      skippedDoses: skipped,
      adherencePercent: total == 0 ? 0 : taken / total * 100,
      frequentlySkippedMedicineIds: frequentlySkipped,
      inactiveMedicineIds: inactive,
      improvedThisWeek: _improvedThisWeek(history, active, now),
      ignoredReminderWindows: Map.unmodifiable(skippedByMedicine),
      adaptiveReminderOffsetsMinutes: _adaptiveOffsets(active, recentHistory),
    );
  }

  Map<String, int> _adaptiveOffsets(
    List<Medicine> active,
    List<DoseHistoryEntry> history,
  ) {
    final offsets = <String, int>{};
    for (final medicine in active) {
      var touches = 0;
      var lateTouches = 0;
      for (final entry in history) {
        final date = _parse(entry.date);
        if (date == null) continue;
        for (final time in medicineTimesForDate(medicine, date)) {
          final key = '${medicine.id}|$time';
          if (!entry.takenSlots.contains(key)) continue;
          final parts = time.split(':');
          if (parts.length != 2) continue;
          final hour = int.tryParse(parts[0]);
          final minute = int.tryParse(parts[1]);
          if (hour == null || minute == null) continue;
          touches++;
          final expectedMinutes = hour * 60 + minute;
          final actualMinutes =
              entry.updatedAt.hour * 60 + entry.updatedAt.minute;
          final delta = actualMinutes - expectedMinutes;
          if (delta >= 15 && delta <= 90) lateTouches++;
        }
      }
      if (touches >= 3 && lateTouches / touches >= 0.6) {
        offsets[medicine.id] = 15;
      }
    }
    return offsets;
  }

  bool _improvedThisWeek(
    List<DoseHistoryEntry> history,
    List<Medicine> active,
    DateTime now,
  ) {
    final today = _dateOnly(now);
    final thisWeek = _rate(
      history,
      active,
      today.subtract(const Duration(days: 7)),
      today,
    );
    final lastWeek = _rate(
      history,
      active,
      today.subtract(const Duration(days: 14)),
      today.subtract(const Duration(days: 8)),
    );
    return thisWeek.total >= 3 &&
        lastWeek.total >= 3 &&
        thisWeek.rate >= lastWeek.rate + 10;
  }

  ({int total, double rate}) _rate(
    List<DoseHistoryEntry> history,
    List<Medicine> active,
    DateTime start,
    DateTime end,
  ) {
    var total = 0;
    var taken = 0;
    for (final entry in history) {
      final date = _parse(entry.date);
      if (date == null || date.isBefore(start) || date.isAfter(end)) continue;
      for (final medicine in active) {
        for (final time in medicineTimesForDate(medicine, date)) {
          final key = '${medicine.id}|$time';
          if (entry.takenSlots.contains(key) ||
              entry.skippedSlots.contains(key)) {
            total++;
          }
          if (entry.takenSlots.contains(key)) taken++;
        }
      }
    }
    return (total: total, rate: total == 0 ? 0 : taken / total * 100);
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  DateTime? _parse(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }
}
