import '../../shared/models/app_models.dart';
import 'adherence_analyzer.dart';
import 'cycle_prediction_service.dart';
import 'health_pattern_analyzer.dart';

class CareIntelligenceEngine {
  const CareIntelligenceEngine({
    this.cyclePredictionService = const CyclePredictionService(),
    this.adherenceAnalyzer = const AdherenceAnalyzer(),
    this.healthPatternAnalyzer = const HealthPatternAnalyzer(),
  });

  final CyclePredictionService cyclePredictionService;
  final AdherenceAnalyzer adherenceAnalyzer;
  final HealthPatternAnalyzer healthPatternAnalyzer;

  CareIntelligenceSnapshot analyze({
    required String patientId,
    required List<Transfusion> transfusions,
    required List<LabReport> labs,
    required List<SymptomEntry> symptoms,
    required List<Medicine> medicines,
    required List<DoseHistoryEntry> doseHistory,
    required AppSettings settings,
    required DateTime now,
  }) {
    final provisionalPrediction = cyclePredictionService.predict(
      transfusions: transfusions,
      settings: settings,
      now: now,
    );
    final provisionalPatterns = healthPatternAnalyzer.analyze(
      transfusions: transfusions,
      labs: labs,
      symptoms: symptoms,
      doseHistory: doseHistory,
      prediction: provisionalPrediction,
    );
    final prediction = cyclePredictionService.predict(
      transfusions: transfusions,
      settings: settings,
      now: now,
      lowHbAdjustment: provisionalPatterns.repeatedLowHbBeforeTransfusion,
    );
    final patterns = healthPatternAnalyzer.analyze(
      transfusions: transfusions,
      labs: labs,
      symptoms: symptoms,
      doseHistory: doseHistory,
      prediction: prediction,
    );
    final adherence = adherenceAnalyzer.analyze(
      medicines: medicines,
      history: doseHistory,
      now: now,
    );

    return CareIntelligenceSnapshot(
      patientId: patientId,
      cyclePrediction: prediction,
      adherence: adherence,
      patterns: patterns,
      insights: _insights(prediction, adherence, patterns),
      caregiverSummaries: _caregiverSummaries(prediction, adherence),
      emergencyEscalation: _emergencyEscalation(
        prediction,
        adherence,
        patterns,
      ),
      generatedAt: now,
    );
  }

  List<String> _insights(
    CyclePrediction? prediction,
    AdherenceInsight adherence,
    HealthPatternInsight patterns,
  ) {
    final result = <String>[];
    if (prediction?.trend == CycleTrend.becomingMoreFrequent) {
      result.add('Pattern detected: transfusions are becoming more frequent.');
    } else if (prediction?.trend == CycleTrend.becomingLessFrequent) {
      result.add('Pattern detected: transfusions are becoming less frequent.');
    }
    if (adherence.improvedThisWeek) {
      result.add('Medicine adherence improved this week.');
    }
    if (patterns.stableCycleMonths >= 3) {
      result.add('Cycle remained stable for 3 months.');
    }
    if (patterns.irregularCareCycle) {
      result.add('Pattern detected: care cycle has been irregular recently.');
    }
    if (patterns.repeatedLowHbBeforeTransfusion) {
      result.add(
        'Pattern detected: low Hb before transfusion was logged repeatedly.',
      );
    }
    if (prediction?.anomalyDetected == true) {
      result.add('Pattern detected: cycle changed significantly recently.');
    }
    if (prediction?.confidenceDecayed == true) {
      result.add(
        'Tracking incomplete recently; prediction confidence is lower.',
      );
    }
    if (patterns.lowHbRisk == LowHbRiskLevel.elevated) {
      result.add('Pattern detected: low Hb risk has been elevated recently.');
    }
    if (patterns.ferritinTrend == FerritinTrend.elevatedRecently) {
      result.add('Ferritin trend remained elevated recently.');
    } else if (patterns.ferritinTrend == FerritinTrend.rising) {
      result.add('Pattern detected: ferritin trend moved upward recently.');
    } else if (patterns.ferritinTrend == FerritinTrend.falling) {
      result.add('Pattern detected: ferritin trend moved downward recently.');
    }
    if (patterns.symptomsCorrelatedWithLowHb) {
      result.add('Pattern detected: symptoms were logged near low Hb records.');
    }
    if (patterns.symptomsCorrelatedWithDelayedTransfusion) {
      result.add(
        'Pattern detected: symptoms were logged near delayed transfusion timing.',
      );
    }
    if (patterns.symptomsCorrelatedWithMissedMedicine) {
      result.add(
        'Pattern detected: symptoms were logged near missed medicine days.',
      );
    }
    return result.take(3).toList();
  }

  List<String> _caregiverSummaries(
    CyclePrediction? prediction,
    AdherenceInsight adherence,
  ) {
    final summaries = <String>[];
    if (adherence.totalDoses >= 3 &&
        adherence.skippedDoses == 0 &&
        adherence.inactiveMedicineIds.isEmpty) {
      summaries.add('Medicine schedule remained stable this week.');
    }
    if (prediction?.urgency == CareUrgency.approaching ||
        prediction?.urgency == CareUrgency.dueSoon) {
      summaries.add('Transfusion may be needed soon.');
    }
    if (prediction?.confidenceDecayed == true) {
      summaries.add('Tracking has been incomplete recently.');
    }
    return summaries.take(2).toList();
  }

  CareUrgency _emergencyEscalation(
    CyclePrediction? prediction,
    AdherenceInsight adherence,
    HealthPatternInsight patterns,
  ) {
    var score = 0;
    if (prediction?.urgency == CareUrgency.delayed) score += 2;
    if (prediction?.urgency == CareUrgency.criticalAttention) score += 3;
    if (patterns.repeatedLowHbBeforeTransfusion ||
        patterns.lowHbRisk == LowHbRiskLevel.elevated) {
      score += 2;
    }
    if (adherence.frequentlySkippedMedicineIds.isNotEmpty ||
        adherence.skippedDoses >= 3) {
      score += 1;
    }
    if (prediction?.confidenceDecayed == true) score += 1;
    if (score >= 5) return CareUrgency.criticalAttention;
    if (score >= 3) return CareUrgency.delayed;
    if (score >= 2) return CareUrgency.dueSoon;
    if (score == 1) return CareUrgency.approaching;
    return prediction?.urgency ?? CareUrgency.stable;
  }
}
