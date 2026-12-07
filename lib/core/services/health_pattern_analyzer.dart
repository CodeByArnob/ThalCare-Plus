import '../../shared/models/app_models.dart';

class HealthPatternAnalyzer {
  const HealthPatternAnalyzer();

  HealthPatternInsight analyze({
    required List<Transfusion> transfusions,
    required List<LabReport> labs,
    required List<SymptomEntry> symptoms,
    required List<DoseHistoryEntry> doseHistory,
    CyclePrediction? prediction,
  }) {
    final sorted = [...transfusions]..sort((a, b) => b.date.compareTo(a.date));
    final lowHbRisk = _lowHbRisk(sorted, labs);
    return HealthPatternInsight(
      repeatedLowHbBeforeTransfusion: _repeatedLowHb(sorted, labs),
      stableCycleMonths: _stableMonths(sorted),
      irregularCareCycle: prediction?.irregular ?? false,
      lowHbRisk: lowHbRisk,
      ferritinTrend: _ferritinTrend(labs),
      symptomsCorrelatedWithLowHb: _symptomsNearLowHb(symptoms, labs, sorted),
      symptomsCorrelatedWithDelayedTransfusion: _symptomsNearDelayedCycle(
        symptoms,
        prediction,
      ),
      symptomsCorrelatedWithMissedMedicine: _symptomsNearMissedMedicine(
        symptoms,
        doseHistory,
      ),
    );
  }

  bool _repeatedLowHb(List<Transfusion> transfusions, List<LabReport> labs) {
    var lowCount = transfusions
        .take(4)
        .where((t) => t.hemoglobin > 0 && t.hemoglobin < 8)
        .length;
    for (final transfusion in transfusions.take(4)) {
      final windowStart = DateTime(
        transfusion.date.year,
        transfusion.date.month,
        transfusion.date.day - 7,
      );
      final matchingLab = labs.where(
        (lab) =>
            !lab.date.isBefore(windowStart) &&
            !lab.date.isAfter(transfusion.date) &&
            lab.hemoglobin > 0 &&
            lab.hemoglobin < 8,
      );
      if (matchingLab.isNotEmpty) lowCount++;
    }
    return lowCount >= 3;
  }

  int _stableMonths(List<Transfusion> transfusions) {
    if (transfusions.length < 4) return 0;
    final intervals = <int>[];
    for (var i = 0; i < transfusions.length - 1; i++) {
      intervals.add(
        transfusions[i].date.difference(transfusions[i + 1].date).inDays,
      );
    }
    if (intervals.take(3).any((days) => (days - intervals.first).abs() > 3)) {
      return 0;
    }
    final newest = transfusions.first.date;
    final oldest = transfusions[3].date;
    return (newest.difference(oldest).inDays / 30).floor();
  }

  LowHbRiskLevel _lowHbRisk(
    List<Transfusion> transfusions,
    List<LabReport> labs,
  ) {
    final values = <double>[
      ...transfusions.take(5).map((t) => t.hemoglobin),
      ...labs.take(5).map((l) => l.hemoglobin),
    ].where((value) => value > 0).toList();
    if (values.length < 2) return LowHbRiskLevel.unknown;
    final lowCount = values.where((value) => value < 8).length;
    if (lowCount >= 3) return LowHbRiskLevel.elevated;
    if (lowCount >= 1) return LowHbRiskLevel.moderate;
    return LowHbRiskLevel.low;
  }

  FerritinTrend _ferritinTrend(List<LabReport> labs) {
    final values = labs
        .where((lab) => lab.ferritin != null && lab.ferritin! > 0)
        .take(6)
        .toList();
    if (values.length < 3) return FerritinTrend.unknown;
    final recent = values.take(3).map((e) => e.ferritin!).toList();
    final average = recent.reduce((a, b) => a + b) / recent.length;
    if (average >= 1000) return FerritinTrend.elevatedRecently;
    final newest = values.first.ferritin!;
    final oldest = values.last.ferritin!;
    if (newest >= oldest + 150) return FerritinTrend.rising;
    if (newest <= oldest - 150) return FerritinTrend.falling;
    return FerritinTrend.stable;
  }

  bool _symptomsNearLowHb(
    List<SymptomEntry> symptoms,
    List<LabReport> labs,
    List<Transfusion> transfusions,
  ) {
    final lowDates = [
      ...labs
          .where((lab) => lab.hemoglobin > 0 && lab.hemoglobin < 8)
          .map((e) => e.date),
      ...transfusions
          .where((t) => t.hemoglobin > 0 && t.hemoglobin < 8)
          .map((e) => e.date),
    ];
    return _symptomMatches(symptoms, lowDates);
  }

  bool _symptomsNearDelayedCycle(
    List<SymptomEntry> symptoms,
    CyclePrediction? prediction,
  ) {
    if (prediction == null || prediction.daysLeft >= 0) return false;
    return symptoms
            .where(
              (entry) =>
                  prediction.expectedDate.difference(entry.date).inDays.abs() <=
                  7,
            )
            .length >=
        2;
  }

  bool _symptomsNearMissedMedicine(
    List<SymptomEntry> symptoms,
    List<DoseHistoryEntry> doseHistory,
  ) {
    final missedDates = doseHistory
        .where((entry) => entry.skippedSlots.length >= 2)
        .map((entry) => DateTime.tryParse(entry.date))
        .nonNulls
        .toList();
    return _symptomMatches(symptoms, missedDates);
  }

  bool _symptomMatches(List<SymptomEntry> symptoms, List<DateTime> dates) {
    var matches = 0;
    for (final symptom in symptoms) {
      if (dates.any(
        (date) => symptom.date.difference(date).inDays.abs() <= 3,
      )) {
        matches++;
      }
    }
    return matches >= 2;
  }
}
