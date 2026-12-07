import '../../shared/models/app_models.dart';

class CyclePredictionService {
  const CyclePredictionService();

  CyclePrediction? predict({
    required List<Transfusion> transfusions,
    required AppSettings settings,
    required DateTime now,
    bool lowHbAdjustment = false,
  }) {
    if (transfusions.isEmpty) return null;
    final sorted = [...transfusions]..sort((a, b) => b.date.compareTo(a.date));
    final last = sorted.first;
    final intervals = _intervals(sorted);
    final average = intervals.isEmpty
        ? settings.transfusionThreshold.toDouble()
        : intervals.reduce((a, b) => a + b) / intervals.length;
    final recentAverage = intervals.take(3).isEmpty
        ? average
        : intervals.take(3).reduce((a, b) => a + b) / intervals.take(3).length;
    var learned = recentAverage.round().clamp(1, 365);
    if (lowHbAdjustment && learned > 14) learned -= 2;

    final expected = _datePlusDays(last.date, learned);
    final dayCount = daysSince(last.date, now: now);
    final left = daysUntil(expected, now: now);
    final progress = (dayCount / learned * 100).clamp(0, 100).toDouble();
    final irregular = _isIrregular(intervals);
    final trackingGap = _latestActivityGap(sorted, now);
    final decayed = trackingGap > (learned * 2).clamp(21, 120);
    final confidence = _confidence(intervals, irregular, decayed);

    return CyclePrediction(
      expectedDate: expected,
      learnedIntervalDays: learned,
      averageIntervalDays: average,
      confidence: confidence,
      urgency: _urgency(left, learned, decayed: decayed),
      progressPercent: progress,
      daysLeft: left,
      trend: _trend(intervals),
      irregular: irregular,
      anomalyDetected: _hasRecentAnomaly(intervals),
      confidenceDecayed: decayed,
      trackingGapDays: trackingGap,
      supportingRecords: sorted.length,
    );
  }

  List<int> _intervals(List<Transfusion> newestFirst) {
    final result = <int>[];
    for (var i = 0; i < newestFirst.length - 1; i++) {
      final newer = newestFirst[i].date;
      final older = newestFirst[i + 1].date;
      final days = DateTime(
        newer.year,
        newer.month,
        newer.day,
      ).difference(DateTime(older.year, older.month, older.day)).inDays;
      if (days > 0 && days <= 365) result.add(days);
    }
    return result;
  }

  bool _isIrregular(List<int> intervals) {
    if (intervals.length < 3) return false;
    final average = intervals.reduce((a, b) => a + b) / intervals.length;
    final variance =
        intervals
            .map((days) {
              final delta = days - average;
              return delta * delta;
            })
            .reduce((a, b) => a + b) /
        intervals.length;
    return variance > 36 || intervals.any((days) => (days - average).abs() > 8);
  }

  IntelligenceConfidence _confidence(
    List<int> intervals,
    bool irregular,
    bool decayed,
  ) {
    if (decayed || intervals.length < 2) return IntelligenceConfidence.low;
    if (!irregular && intervals.length >= 5) return IntelligenceConfidence.high;
    return IntelligenceConfidence.medium;
  }

  CycleTrend _trend(List<int> intervals) {
    if (intervals.length < 4) return CycleTrend.unknown;
    final recent = intervals.take(2).reduce((a, b) => a + b) / 2;
    final earlier = intervals.skip(2).take(2).reduce((a, b) => a + b) / 2;
    if (recent <= earlier - 3) return CycleTrend.becomingMoreFrequent;
    if (recent >= earlier + 3) return CycleTrend.becomingLessFrequent;
    return CycleTrend.stable;
  }

  bool _hasRecentAnomaly(List<int> intervals) {
    if (intervals.length < 4) return false;
    final recent = intervals.first;
    final baseline = intervals.skip(1).take(4).toList();
    if (baseline.length < 3) return false;
    final average = baseline.reduce((a, b) => a + b) / baseline.length;
    return (recent - average).abs() >= 7 ||
        recent <= average * 0.65 ||
        recent >= average * 1.35;
  }

  int _latestActivityGap(List<Transfusion> sorted, DateTime now) {
    final last = sorted.first.date;
    return DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(last.year, last.month, last.day)).inDays;
  }

  CareUrgency _urgency(int daysLeft, int intervalDays, {bool decayed = false}) {
    if (daysLeft <= -7 || daysLeft <= -(intervalDays * 0.25).ceil()) {
      return CareUrgency.criticalAttention;
    }
    if (decayed && daysLeft < 3) return CareUrgency.delayed;
    if (daysLeft < 0) return CareUrgency.delayed;
    if (daysLeft <= (intervalDays <= 10 ? 1 : 3)) return CareUrgency.dueSoon;
    if (daysLeft <= (intervalDays <= 14 ? 3 : 7)) {
      return CareUrgency.approaching;
    }
    return CareUrgency.stable;
  }

  DateTime _datePlusDays(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);
}
