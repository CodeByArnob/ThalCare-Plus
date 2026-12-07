import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../shared/models/app_models.dart';
import '../utils/patient_id_format.dart';
import '../utils/time_format.dart';

class ReportExportResult {
  const ReportExportResult({required this.success, required this.message});
  final bool success;
  final String message;
}

class PdfReportService {
  static final Map<String, Uint8List> _avatarByteCache = {};
  static const _maleAvatarAsset = 'assets/avatars/male_default_avatar.png';
  static const _femaleAvatarAsset = 'assets/avatars/female_default_avatar.png';
  static const _regularFontAsset = 'assets/fonts/NotoSans-Regular.ttf';
  static const _boldFontAsset = 'assets/fonts/NotoSans-Bold.ttf';
  static const _bengaliRegularFontAsset =
      'assets/fonts/NotoSansBengali-Regular.ttf';
  static const _bengaliBoldFontAsset = 'assets/fonts/NotoSansBengali-Bold.ttf';

  static Future<ReportExportResult> export({
    required AppSettings settings,
    required List<Medicine> medicines,
    required List<Transfusion> transfusions,
    required List<LabReport> labs,
    required List<SymptomEntry> symptoms,
    required List<HospitalVisit> hospitalVisits,
    required List<MedicineStock> stocks,
    required List<BloodDonor> donors,
    required List<GrowthRecord> growthRecords,
    required CareIntelligenceSnapshot intelligence,
    required String patientId,
  }) async {
    try {
      final photoBytes = await loadPatientAvatarBytes(settings);
      final generatedAt = DateTime.now();
      final bytes = await buildBytes(
        settings: settings,
        medicines: medicines,
        transfusions: transfusions,
        labs: labs,
        symptoms: symptoms,
        hospitalVisits: hospitalVisits,
        stocks: stocks,
        donors: donors,
        growthRecords: growthRecords,
        intelligence: intelligence,
        patientId: patientId,
        generatedAt: generatedAt,
        profilePhotoBytes: photoBytes,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: buildFilename(patientId, generatedAt),
      );
      return const ReportExportResult(
        success: true,
        message: 'PDF report ready to share',
      );
    } catch (e) {
      return ReportExportResult(
        success: false,
        message: 'Could not export PDF report: $e',
      );
    }
  }

  static Future<Uint8List> buildBytes({
    required AppSettings settings,
    required List<Medicine> medicines,
    required List<Transfusion> transfusions,
    required List<LabReport> labs,
    required List<SymptomEntry> symptoms,
    required List<HospitalVisit> hospitalVisits,
    required List<MedicineStock> stocks,
    required List<BloodDonor> donors,
    required List<GrowthRecord> growthRecords,
    required CareIntelligenceSnapshot intelligence,
    required String patientId,
    required DateTime generatedAt,
    Uint8List? profilePhotoBytes,
  }) async {
    final regularBytes = await _readAssetBytes(_regularFontAsset);
    final boldBytes = await _readAssetBytes(_boldFontAsset);
    final bengaliRegularBytes = await _readAssetBytes(_bengaliRegularFontAsset);
    final bengaliBoldBytes = await _readAssetBytes(_bengaliBoldFontAsset);
    return compute(_buildPdfBytes, <String, Object?>{
      'settings': settings.toJson(),
      'medicines': medicines.map((e) => e.toJson()).toList(),
      'transfusions': transfusions.map((e) => e.toJson()).toList(),
      'labs': labs.map((e) => e.toJson()).toList(),
      'symptoms': symptoms.map((e) => e.toJson()).toList(),
      'hospitalVisits': hospitalVisits.map((e) => e.toJson()).toList(),
      'stocks': stocks.map((e) => e.toJson()).toList(),
      'donors': donors.map((e) => e.toJson()).toList(),
      'growthRecords': growthRecords.map((e) => e.toJson()).toList(),
      'intelligence': intelligence.toCacheJson(),
      'patientId': patientId,
      'generatedAt': generatedAt.toIso8601String(),
      'profilePhotoBytes': profilePhotoBytes,
      'regularFont': regularBytes,
      'boldFont': boldBytes,
      'bengaliRegularFont': bengaliRegularBytes,
      'bengaliBoldFont': bengaliBoldBytes,
    });
  }

  @visibleForTesting
  static String reportPatientId(String patientId) {
    return _hasAssignedPatientId(patientId) ? patientId : 'Not assigned';
  }

  @visibleForTesting
  static String compactReportPatientId(String patientId) =>
      compactPatientId(reportPatientId(patientId));

  @visibleForTesting
  static String buildReportId(String patientId, DateTime generatedAt) {
    if (!_hasAssignedPatientId(patientId)) return 'Not assigned';
    return 'THALCARE-$patientId-${_timestamp(generatedAt)}';
  }

  @visibleForTesting
  static String compactReportId(String patientId, DateTime generatedAt) {
    if (!_hasAssignedPatientId(patientId)) return 'Not assigned';
    return 'THALCARE-${compactReportPatientId(patientId)}-${_timestamp(generatedAt)}';
  }

  @visibleForTesting
  static String buildQrPayload(String patientId, DateTime generatedAt) {
    final reportId = buildReportId(patientId, generatedAt);
    final displayPatientId = reportPatientId(patientId);
    return [
      'ThalCare+ Health Report',
      'patientId=${_qrSafeAscii(displayPatientId)}',
      'reportId=${_qrSafeAscii(reportId)}',
      'generatedAt=${generatedAt.toIso8601String()}',
      'source=local',
    ].join('\n');
  }

  /// QR barcodes use a Latin-only font; keep visible report text unchanged.
  static String _qrSafeAscii(String value) {
    final buffer = StringBuffer();
    for (final codeUnit in value.codeUnits) {
      if (codeUnit >= 0x20 && codeUnit <= 0x7E) {
        buffer.writeCharCode(codeUnit);
      } else {
        buffer.write('?');
      }
    }
    return buffer.toString();
  }

  @visibleForTesting
  static List<List<String>> clinicalMedicineTableRows(
    List<Medicine> medicines,
    Map<String, MedicineStock> stocks,
  ) {
    return medicines.map((medicine) {
      final stock = stocks[medicine.id];
      return [
        _cleanPdfText(medicine.name, fallback: 'Medicine'),
        _cleanPdfText(medicine.dosage),
        _englishMedicineSchedule(medicine),
        medicine.enabled ? 'Active' : 'Inactive',
        stock == null
            ? '-'
            : '${stock.quantity}${stock.isLow ? ' low' : ''}',
      ];
    }).toList();
  }

  @visibleForTesting
  static String buildFilename(String patientId, DateTime generatedAt) {
    final timestamp = _timestamp(generatedAt);
    if (!_hasAssignedPatientId(patientId)) {
      return 'thalcare-health-report-$timestamp.pdf';
    }
    final safePatientId = patientId
        .replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-')
        .replaceAll(RegExp(r'\s+'), '_')
        .trim();
    return 'thalcare-health-report-$safePatientId-$timestamp.pdf';
  }

  static bool _hasAssignedPatientId(String patientId) {
    final normalized = patientId.trim().toLowerCase();
    return normalized.isNotEmpty && normalized != 'default';
  }

  static String _timestamp(DateTime generatedAt) =>
      DateFormat('yyyyMMddHHmm', 'en_US').format(generatedAt);

  @visibleForTesting
  static Future<Uint8List?> loadPatientAvatarBytes(AppSettings settings) async {
    final customPath = settings.patientPhotoPath.trim();
    if (customPath.isNotEmpty) {
      final customBytes = await _readImageBytes(customPath);
      if (customBytes != null) return customBytes;
    }
    return _readImageBytes(_defaultAvatarAsset(settings.gender));
  }

  static String _defaultAvatarAsset(String gender) {
    final normalized = gender.trim().toLowerCase();
    if (normalized == 'female' || normalized == 'girl') {
      return _femaleAvatarAsset;
    }
    return _maleAvatarAsset;
  }

  static Future<Uint8List?> _readImageBytes(String path) async {
    final cacheKey = path.trim();
    final cached = _avatarByteCache[cacheKey];
    if (cached != null) return cached;
    final bytes = _looksLikeAssetPath(cacheKey)
        ? await _readAssetBytes(cacheKey)
        : await _readFileBytes(cacheKey);
    if (bytes != null) _avatarByteCache[cacheKey] = bytes;
    return bytes;
  }

  static bool _looksLikeAssetPath(String path) =>
      path.startsWith('assets/') || path.startsWith('packages/');

  static Future<Uint8List?> _readAssetBytes(String assetPath) async {
    try {
      final data = await rootBundle.load(assetPath);
      if (data.lengthInBytes > 0) {
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      }
    } catch (_) {}
    try {
      final file = File(assetPath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) return bytes;
      }
      final alt = File('assets/fonts/${assetPath.split('/').last}');
      if (await alt.exists()) {
        final bytes = await alt.readAsBytes();
        if (bytes.isNotEmpty) return bytes;
      }
    } catch (_) {}
    return null;
  }

  static Future<Uint8List?> _readFileBytes(String path) async {
    final clean = path.trim();
    if (clean.isEmpty) return null;
    try {
      final file = File(clean);
      if (!await file.exists()) return null;
      final stat = await file.stat();
      if (stat.size > 2 * 1024 * 1024) return null;
      return file.readAsBytes();
    } catch (_) {
      return null;
    }
  }
}

Future<Uint8List> _buildPdfBytes(Map<String, Object?> payload) async {
  final regularBytes = payload['regularFont'] as Uint8List?;
  final boldBytes = payload['boldFont'] as Uint8List?;
  final bengaliRegularBytes = payload['bengaliRegularFont'] as Uint8List?;
  final bengaliBoldBytes = payload['bengaliBoldFont'] as Uint8List?;
  final pw.ThemeData theme;
  if (regularBytes != null &&
      regularBytes.isNotEmpty &&
      boldBytes != null &&
      boldBytes.isNotEmpty) {
    final regularFont = pw.Font.ttf(ByteData.sublistView(regularBytes));
    final boldFont = pw.Font.ttf(ByteData.sublistView(boldBytes));
    final fallbackFonts = <pw.Font>[regularFont, boldFont];
    if (bengaliRegularBytes != null && bengaliRegularBytes.isNotEmpty) {
      fallbackFonts.add(pw.Font.ttf(ByteData.sublistView(bengaliRegularBytes)));
    }
    if (bengaliBoldBytes != null && bengaliBoldBytes.isNotEmpty) {
      fallbackFonts.add(pw.Font.ttf(ByteData.sublistView(bengaliBoldBytes)));
    }
    theme = pw.ThemeData.withFont(
      base: regularFont,
      bold: boldFont,
      italic: regularFont,
      boldItalic: boldFont,
      fontFallback: fallbackFonts,
    );
  } else {
    theme = pw.ThemeData.base();
  }
  final settings = AppSettings.fromJson(_map(payload['settings']));
  final medicines = _maps(payload['medicines']).map(Medicine.fromJson).toList();
  final transfusions =
      _maps(payload['transfusions']).map(Transfusion.fromJson).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
  final labs = _maps(payload['labs']).map(LabReport.fromJson).toList()
    ..sort((a, b) => b.date.compareTo(a.date));
  final symptoms =
      _maps(payload['symptoms']).map(SymptomEntry.fromJson).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
  final visits =
      _maps(payload['hospitalVisits']).map(HospitalVisit.fromJson).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
  final stocks = {
    for (final stock in _maps(payload['stocks']).map(MedicineStock.fromJson))
      stock.medicineId: stock,
  };
  final donors = _maps(payload['donors']).map(BloodDonor.fromJson).toList();
  final growthRecords =
      _maps(payload['growthRecords']).map(GrowthRecord.fromJson).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
  final intelligence = CareIntelligenceSnapshot.fromCacheJson(
    _map(payload['intelligence']),
  );
  final generatedAt =
      DateTime.tryParse(payload['generatedAt']?.toString() ?? '') ??
      DateTime.now();
  final rawPatientId = payload['patientId']?.toString() ?? '';
  final patientId = PdfReportService.reportPatientId(rawPatientId);
  final profilePhotoBytes = payload['profilePhotoBytes'] is Uint8List
      ? payload['profilePhotoBytes'] as Uint8List
      : null;

  final generated = DateFormat(
    'MMM d, yyyy h:mm a',
    'en_US',
  ).format(generatedAt);
  final reportId = PdfReportService.buildReportId(rawPatientId, generatedAt);
  final displayReportId = PdfReportService.compactReportId(
    rawPatientId,
    generatedAt,
  );
  final qrPayload = PdfReportService.buildQrPayload(rawPatientId, generatedAt);
  final latestLab = labs.firstOrNull;
  final latestFerritin = labs.firstWhere(
    (lab) => lab.ferritin != null && lab.ferritin! > 0,
    orElse: () => LabReport(
      id: '',
      date: DateTime(1900),
      hemoglobin: 0,
      notes: '',
      createdAt: DateTime(1900),
    ),
  );
  final latestTransfusion = transfusions.firstOrNull;
  final prediction = intelligence.cyclePrediction;
  final avgInterval = _averageInterval(transfusions);
  final adherence = _medicineAdherence(intelligence);
  final effectiveNext = resolveNextExpected(
    settings: settings,
    transfusions: transfusions,
    prediction: prediction,
  );

  if (settings.doctorShareMode) {
    return _buildClinicalPdfBytes(
      settings: settings,
      medicines: medicines,
      transfusions: transfusions,
      labs: labs,
      stocks: stocks,
      intelligence: intelligence,
      patientId: patientId,
      generated: generated,
      reportId: displayReportId,
      latestLab: latestLab,
      latestFerritin: latestFerritin,
      latestTransfusion: latestTransfusion,
      prediction: prediction,
      avgInterval: avgInterval,
      adherence: adherence,
      theme: theme,
    );
  }

  final pdf = pw.Document(
    theme: theme,
    title: 'ThalCare+ Health Report • $patientId',
    author: 'ThalCare+',
    subject: 'Patient ID: $patientId; Report ID: $reportId',
  );

  pdf.addPage(
    pw.MultiPage(
      maxPages: 120,
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(22, 22, 22, 20),
        theme: theme.copyWith(
          defaultTextStyle: theme.defaultTextStyle.copyWith(
            fontSize: 8.7,
            color: const PdfColor(0.08, 0.12, 0.20),
            lineSpacing: 1.18,
          ),
        ),
      ),
      footer: (context) => _footer(generated),
      build: (context) => [
        _header(generated, displayReportId),
        pw.SizedBox(height: 12),
        _patientCard(
          settings: settings,
          patientId: patientId,
          generated: generated,
          reportId: displayReportId,
          qrPayload: qrPayload,
          profilePhotoBytes: profilePhotoBytes,
        ),
        pw.SizedBox(height: 12),
        _overviewGrid(
          transfusions: transfusions,
          medicines: medicines,
          prediction: prediction,
          effectiveNext: effectiveNext,
          avgInterval: avgInterval,
          adherence: adherence,
        ),
        pw.SizedBox(height: 12),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(flex: 49, child: _historySection(transfusions)),
            pw.SizedBox(width: 10),
            pw.Expanded(
              flex: 51,
              child: _healthTrendsSection(
                labs: labs,
                transfusions: transfusions,
                intelligence: intelligence,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: _intelligenceSection(intelligence)),
            pw.SizedBox(width: 10),
            pw.Expanded(child: _predictionSection(prediction, effectiveNext)),
          ],
        ),
        pw.SizedBox(height: 12),
        // Top-level widget: MultiPage can split a long medicine table safely.
        _medicineSection(medicines, stocks, adherence),
        pw.SizedBox(height: 12),
        _metricsSection(latestLab, latestFerritin, intelligence),
        pw.SizedBox(height: 12),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: _contactsSection(settings)),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: _notesSection(
                visits,
                symptoms,
                latestTransfusion,
                donors,
                growthRecords,
              ),
            ),
            pw.SizedBox(width: 10),
            pw.Expanded(child: _summarySection(generated, displayReportId)),
          ],
        ),
        if (visits.length > 3 || symptoms.length > 3) ...[
          pw.SizedBox(height: 12),
          _visitsAndSymptomsTables(visits, symptoms),
        ],
      ],
    ),
  );

  return pdf.save();
}

Future<Uint8List> _buildClinicalPdfBytes({
  required AppSettings settings,
  required List<Medicine> medicines,
  required List<Transfusion> transfusions,
  required List<LabReport> labs,
  required Map<String, MedicineStock> stocks,
  required CareIntelligenceSnapshot intelligence,
  required String patientId,
  required String generated,
  required String reportId,
  required LabReport? latestLab,
  required LabReport latestFerritin,
  required Transfusion? latestTransfusion,
  required CyclePrediction? prediction,
  required double? avgInterval,
  required double adherence,
  required pw.ThemeData theme,
}) async {
  final effectiveNext = resolveNextExpected(
    settings: settings,
    transfusions: transfusions,
    prediction: prediction,
  );
  final pdf = pw.Document(
    theme: theme,
    title: 'ThalCare+ Clinical Report • $patientId',
    author: 'ThalCare+',
    subject: 'Doctor-share clinical report; Patient ID: $patientId',
  );

  pdf.addPage(
    pw.MultiPage(
      maxPages: 80,
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 22),
        theme: theme.copyWith(
          defaultTextStyle: theme.defaultTextStyle.copyWith(
            fontSize: 8.2,
            color: const PdfColor(0.08, 0.09, 0.11),
            lineSpacing: 1.08,
          ),
        ),
      ),
      footer: (context) => _clinicalFooter(generated),
      build: (context) => [
        _clinicalHeader(generated, reportId),
        pw.SizedBox(height: 10),
        _clinicalPatientBlock(settings, patientId),
        pw.SizedBox(height: 9),
        _clinicalMedicalSummary(
          settings: settings,
          transfusions: transfusions,
          medicines: medicines,
          latestLab: latestLab,
          latestFerritin: latestFerritin,
          latestTransfusion: latestTransfusion,
          prediction: prediction,
          effectiveNext: effectiveNext,
          avgInterval: avgInterval,
          adherence: adherence,
          intelligence: intelligence,
        ),
        pw.SizedBox(height: 9),
        _clinicalRiskSummary(intelligence, prediction),
        pw.SizedBox(height: 9),
        _clinicalLabSection(labs),
        pw.SizedBox(height: 9),
        // Keep this out of a Row so long clinical tables can paginate.
        _clinicalMedicineSection(medicines, stocks),
        pw.SizedBox(height: 9),
        _clinicalTransfusionSection(transfusions),
        pw.SizedBox(height: 9),
        _clinicalContactsSection(settings, generated, reportId),
      ],
    ),
  );

  return pdf.save();
}

pw.Widget _clinicalHeader(String generated, String reportId) {
  return pw.Container(
    padding: const pw.EdgeInsets.only(bottom: 8),
    decoration: pw.BoxDecoration(
      border: pw.Border(
        bottom: pw.BorderSide(color: _clinicalRule, width: 0.8),
      ),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'ThalCare+ Clinical Report',
                style: pw.TextStyle(
                  color: _clinicalInk,
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'Doctor-share mode • compact local care summary',
                style: pw.TextStyle(color: _clinicalMuted, fontSize: 8),
              ),
            ],
          ),
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              _cleanPdfText(reportId),
              style: pw.TextStyle(fontSize: 7.2),
            ),
            pw.Text(
              _cleanPdfText(generated),
              style: pw.TextStyle(color: _clinicalMuted, fontSize: 7),
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _clinicalPatientBlock(AppSettings settings, String patientId) {
  return _clinicalSection(
    'Patient',
    pw.Wrap(
      spacing: 14,
      runSpacing: 5,
      children: [
        _clinicalInline(
          'Name',
          _cleanPdfText(settings.patientName, fallback: 'Patient'),
        ),
        _clinicalInline(
          'Patient ID',
          PdfReportService.compactReportPatientId(patientId),
        ),
        _clinicalInline('DOB', _dateText(settings.dateOfBirth)),
        _clinicalInline('Gender', settings.gender),
        _clinicalInline('Blood group', settings.bloodType),
        _clinicalInline(
          'Condition',
          settings.condition.isEmpty ? 'Thalassemia care' : settings.condition,
        ),
      ],
    ),
  );
}

pw.Widget _clinicalMedicalSummary({
  required AppSettings settings,
  required List<Transfusion> transfusions,
  required List<Medicine> medicines,
  required LabReport? latestLab,
  required LabReport latestFerritin,
  required Transfusion? latestTransfusion,
  required CyclePrediction? prediction,
  required ({DateTime? date, NextExpectedSource source}) effectiveNext,
  required double? avgInterval,
  required double adherence,
  required CareIntelligenceSnapshot intelligence,
}) {
  final activeMeds = medicines.where((m) => m.enabled).length;
  final nextDate = effectiveNext.date;
  final nextDaysLeft = nextDate == null ? null : daysUntil(nextDate);
  final userInterval =
      settings.userCycleIntervalDays ??
      (effectiveNext.source == NextExpectedSource.userSchedule &&
              nextDate != null &&
              latestTransfusion != null
          ? nextDate.difference(latestTransfusion.date).inDays
          : null);
  final effectiveInterval = userInterval != null && userInterval > 0
      ? userInterval
      : null;
  final nextContext = nextDate == null
      ? 'Not enough transfusion data'
      : effectiveNext.source == NextExpectedSource.userSchedule
      ? '${effectiveNext.source.label}; ${nextDaysLeft ?? '-'} days left'
      : '${effectiveNext.source.label}; ${prediction == null ? '-' : '${_urgencyLabel(prediction.urgency)}; ${prediction.daysLeft} days left; ${_confidence(prediction)} confidence'}';
  return _clinicalSection(
    'Medical Summary',
    _clinicalTable(
      ['Item', 'Current value', 'Context'],
      [
        [
          'Latest Hb',
          latestLab == null || latestLab.hemoglobin <= 0
              ? '-'
              : '${latestLab.hemoglobin.toStringAsFixed(1)} g/dL',
          latestLab == null ? 'No lab report' : _date(latestLab.date),
        ],
        [
          'Ferritin',
          latestFerritin.id.isEmpty
              ? '-'
              : '${latestFerritin.ferritin!.toStringAsFixed(0)} ng/mL',
          latestFerritin.id.isEmpty
              ? 'No ferritin report'
              : '${_date(latestFerritin.date)}; ${_ferritinTrend(intelligence.patterns.ferritinTrend)}',
        ],
        [
          'Last transfusion',
          latestTransfusion == null ? '-' : _date(latestTransfusion.date),
          latestTransfusion == null
              ? 'No transfusion history'
              : 'Hb ${latestTransfusion.hemoglobin > 0 ? latestTransfusion.hemoglobin.toStringAsFixed(1) : '-'}; ${latestTransfusion.volume > 0 ? '${latestTransfusion.volume} mL' : 'volume not recorded'}',
        ],
        [
          'Next expected transfusion',
          nextDate == null ? '-' : _date(nextDate),
          nextContext,
        ],
        [
          'Cycle interval',
          effectiveInterval != null
              ? '$effectiveInterval days'
              : prediction == null
              ? (avgInterval == null ? '-' : '${avgInterval.round()} days')
              : '${prediction.learnedIntervalDays} days',
          'Average: ${avgInterval == null ? '-' : '${avgInterval.round()} days'}',
        ],
        [
          'Medicines',
          '$activeMeds active',
          adherence == 0
              ? 'Adherence history unavailable'
              : 'Adherence ${adherence.round()}%',
        ],
      ],
      widths: const {
        0: pw.FlexColumnWidth(1.2),
        1: pw.FlexColumnWidth(1.35),
        2: pw.FlexColumnWidth(2.2),
      },
    ),
  );
}

pw.Widget _clinicalRiskSummary(
  CareIntelligenceSnapshot intelligence,
  CyclePrediction? prediction,
) {
  final rows = [
    ['Hb risk', _lowHbRiskLabel(intelligence.patterns.lowHbRisk)],
    ['Ferritin status', _ferritinTrend(intelligence.patterns.ferritinTrend)],
    ['Care cycle', _cycleStatus(prediction)],
    ['Escalation', _urgencyLabel(intelligence.emergencyEscalation)],
  ];
  final insightLines = intelligence.insights.isEmpty
      ? ['No local pattern summary available yet.']
      : intelligence.insights.take(3).map((e) => _cleanPdfText(e)).toList();
  return _clinicalSection(
    'Risk Summary',
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _clinicalTable(
          ['Risk area', 'Status'],
          rows,
          widths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(2)},
        ),
        pw.SizedBox(height: 7),
        ...insightLines.map(
          (line) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Text(
              '• $line',
              style: pw.TextStyle(color: _clinicalInk, fontSize: 7.8),
            ),
          ),
        ),
      ],
    ),
  );
}

pw.Widget _clinicalLabSection(List<LabReport> labs) {
  return _clinicalSection(
    'Recent Labs',
    labs.isEmpty
        ? _clinicalEmpty('No lab reports recorded')
        : _clinicalTable(
            ['Date', 'Hb', 'Ferritin', 'WBC', 'Platelets'],
            labs.take(10).map((lab) {
              return [
                _date(lab.date),
                lab.hemoglobin > 0 ? lab.hemoglobin.toStringAsFixed(1) : '-',
                lab.ferritin == null ? '-' : lab.ferritin!.toStringAsFixed(0),
                lab.wbc == null ? '-' : lab.wbc!.toStringAsFixed(1),
                lab.platelets == null ? '-' : lab.platelets!.toString(),
              ];
            }).toList(),
            widths: const {
              0: pw.FlexColumnWidth(1.3),
              1: pw.FlexColumnWidth(0.7),
              2: pw.FlexColumnWidth(0.9),
              3: pw.FlexColumnWidth(0.7),
              4: pw.FlexColumnWidth(0.9),
            },
          ),
  );
}

pw.Widget _clinicalMedicineSection(
  List<Medicine> medicines,
  Map<String, MedicineStock> stocks,
) {
  return _clinicalSection(
    'Medicines',
    medicines.isEmpty
        ? _clinicalEmpty('No medicine records available')
        : _clinicalTable(
            ['Medicine', 'Dose', 'Schedule', 'Status', 'Stock'],
            PdfReportService.clinicalMedicineTableRows(medicines, stocks),
            widths: const {
              0: pw.FlexColumnWidth(1.3),
              1: pw.FlexColumnWidth(0.8),
              2: pw.FlexColumnWidth(1.2),
              3: pw.FlexColumnWidth(0.7),
              4: pw.FlexColumnWidth(0.6),
            },
          ),
  );
}

pw.Widget _clinicalTransfusionSection(List<Transfusion> transfusions) {
  return _clinicalSection(
    'Transfusion History',
    transfusions.isEmpty
        ? _clinicalEmpty('No transfusion history recorded')
        : _clinicalTable(
            ['Date', 'Pre Hb', 'Blood group', 'Volume', 'Hospital', 'Notes'],
            transfusions.take(16).map((t) {
              return [
                _date(t.date),
                t.hemoglobin > 0 ? t.hemoglobin.toStringAsFixed(1) : '-',
                _cleanPdfText(t.bloodType),
                t.volume > 0 ? '${t.volume} mL' : '-',
                _cleanPdfText(t.hospital),
                _cleanPdfText(t.notes, maxLength: 70),
              ];
            }).toList(),
            widths: const {
              0: pw.FlexColumnWidth(1.1),
              1: pw.FlexColumnWidth(0.6),
              2: pw.FlexColumnWidth(0.8),
              3: pw.FlexColumnWidth(0.8),
              4: pw.FlexColumnWidth(1.4),
              5: pw.FlexColumnWidth(1.8),
            },
          ),
  );
}

pw.Widget _clinicalContactsSection(
  AppSettings settings,
  String generated,
  String reportId,
) {
  return _clinicalSection(
    'Care Team And Report Details',
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _clinicalLine('Doctor', settings.doctorName),
              _clinicalLine('Hospital', settings.hospitalName),
              _clinicalLine('Phone', settings.contactPhone),
            ],
          ),
        ),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _clinicalLine('Generated', generated),
              _clinicalLine('Report ID', reportId),
              _clinicalLine('Source', 'ThalCare+ local records'),
            ],
          ),
        ),
      ],
    ),
  );
}

pw.Widget _clinicalSection(String title, pw.Widget child) {
  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _clinicalRule, width: 0.5),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          title.toUpperCase(),
          style: pw.TextStyle(
            color: _clinicalInk,
            fontSize: 8.6,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 6),
        child,
      ],
    ),
  );
}

pw.Widget _clinicalTable(
  List<String> headers,
  List<List<String>> rows, {
  Map<int, pw.TableColumnWidth>? widths,
}) {
  return pw.Builder(
    builder: (context) {
      final baseStyle = pw.Theme.of(context).defaultTextStyle;
      return pw.TableHelper.fromTextArray(
        context: context,
        headers: headers,
        data: rows
            .map(
              (row) => row
                  .map((cell) => _cleanPdfText(cell, fallback: '-'))
                  .toList(),
            )
            .toList(),
        headerStyle: baseStyle.merge(
          pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            color: _clinicalInk,
            fontSize: 7.1,
          ),
        ),
        headerDecoration: pw.BoxDecoration(color: _clinicalHeaderFill),
        cellStyle: baseStyle.merge(
          pw.TextStyle(fontSize: 6.9, color: _clinicalInk),
        ),
        cellAlignment: pw.Alignment.centerLeft,
        headerAlignment: pw.Alignment.centerLeft,
        cellPadding: const pw.EdgeInsets.symmetric(
          horizontal: 5,
          vertical: 4.2,
        ),
        border: pw.TableBorder(
          horizontalInside: pw.BorderSide(color: _clinicalRule, width: 0.35),
          verticalInside: pw.BorderSide(color: _clinicalRule, width: 0.25),
          top: pw.BorderSide(color: _clinicalRule, width: 0.45),
          bottom: pw.BorderSide(color: _clinicalRule, width: 0.45),
          left: pw.BorderSide(color: _clinicalRule, width: 0.35),
          right: pw.BorderSide(color: _clinicalRule, width: 0.35),
        ),
        columnWidths: widths,
      );
    },
  );
}

pw.Widget _clinicalInline(String label, String? value) {
  return pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Text(
        '$label: ',
        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.8),
      ),
      pw.Text(_cleanPdfText(value), style: pw.TextStyle(fontSize: 7.8)),
    ],
  );
}

pw.Widget _clinicalLine(String label, String? value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 3.5),
    child: _clinicalInline(label, value),
  );
}

pw.Widget _clinicalEmpty(String label) {
  return pw.Text(
    _cleanPdfText(label),
    style: pw.TextStyle(color: _clinicalMuted, fontSize: 7.8),
  );
}

pw.Widget _clinicalFooter(String generated) {
  return pw.Container(
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(color: _clinicalRule, width: 0.45)),
    ),
    child: pw.Row(
      children: [
        pw.Text(
          'Doctor-share report generated from local patient-entered records.',
          style: pw.TextStyle(color: _clinicalMuted, fontSize: 6.8),
        ),
        pw.Spacer(),
        pw.Text(
          generated,
          style: pw.TextStyle(color: _clinicalMuted, fontSize: 6.8),
        ),
      ],
    ),
  );
}

pw.Widget _header(String generated, String reportId) {
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      _logo(),
      pw.SizedBox(width: 10),
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'ThalCare+',
              style: pw.TextStyle(
                color: _greenDark,
                fontSize: 22,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.Text(
              'Your Health, Our Priority',
              style: pw.TextStyle(color: _slate, fontSize: 8.5),
            ),
          ],
        ),
      ),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            'HEALTH REPORT',
            style: pw.TextStyle(
              color: _ink,
              fontSize: 22,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
          pw.Text(
            'Comprehensive Thalassemia Care Summary',
            style: pw.TextStyle(color: _slate, fontSize: 8.5),
          ),
          pw.Text(
            _cleanPdfText(reportId),
            style: pw.TextStyle(color: _muted, fontSize: 7),
          ),
        ],
      ),
    ],
  );
}

pw.Widget _logo() {
  return pw.Container(
    width: 38,
    height: 38,
    decoration: pw.BoxDecoration(
      gradient: pw.LinearGradient(colors: [_green, _greenDark]),
      borderRadius: pw.BorderRadius.circular(8),
    ),
    child: pw.Center(
      child: pw.Text(
        '+',
        style: pw.TextStyle(
          color: PdfColors.white,
          fontSize: 24,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    ),
  );
}

pw.Widget _patientCard({
  required AppSettings settings,
  required String patientId,
  required String generated,
  required String reportId,
  required String qrPayload,
  required Uint8List? profilePhotoBytes,
}) {
  final rows = [
    ('Patient ID', PdfReportService.compactReportPatientId(patientId)),
    ('Date of Birth', _dateText(settings.dateOfBirth)),
    ('Blood Group', settings.bloodType),
    ('Gender', settings.gender),
    ('Phone', settings.contactPhone),
    ('Doctor', settings.doctorName),
    ('Hospital', settings.hospitalName),
  ];
  return _card(
    padding: const pw.EdgeInsets.all(14),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        _avatar(settings, profilePhotoBytes),
        pw.SizedBox(width: 18),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                _cleanPdfText(settings.patientName, fallback: 'Patient'),
                style: pw.TextStyle(
                  color: _greenDark,
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 7),
              ...rows.map(
                (row) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Row(
                    children: [
                      pw.Container(width: 74, child: _label(row.$1)),
                      pw.Text(':', style: pw.TextStyle(color: _muted)),
                      pw.SizedBox(width: 8),
                      pw.Expanded(child: _value(row.$2)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 10),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: qrPayload,
              width: 70,
              height: 70,
            ),
            pw.SizedBox(height: 12),
            pw.Text(
              _cleanPdfText('Report ID: $reportId'),
              style: pw.TextStyle(fontSize: 7.2, color: _ink),
            ),
            pw.Text(
              _cleanPdfText('Generated: $generated'),
              style: pw.TextStyle(fontSize: 7, color: _slate),
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _avatar(AppSettings settings, Uint8List? bytes) {
  if (bytes != null) {
    return pw.Container(
      width: 86,
      height: 86,
      padding: const pw.EdgeInsets.all(2.4),
      decoration: pw.BoxDecoration(
        shape: pw.BoxShape.circle,
        color: PdfColors.white,
        border: pw.Border.all(color: _greenPale, width: 2),
      ),
      child: pw.ClipOval(
        child: pw.Container(
          color: _greenPale,
          child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.cover),
        ),
      ),
    );
  }
  final initials = _initials(settings.patientName);
  return pw.Container(
    width: 86,
    height: 86,
    decoration: pw.BoxDecoration(shape: pw.BoxShape.circle, color: _greenPale),
    child: pw.Center(
      child: pw.Text(
        initials,
        style: pw.TextStyle(
          color: _greenDark,
          fontSize: 22,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    ),
  );
}

pw.Widget _overviewGrid({
  required List<Transfusion> transfusions,
  required List<Medicine> medicines,
  required CyclePrediction? prediction,
  required ({DateTime? date, NextExpectedSource source}) effectiveNext,
  required double? avgInterval,
  required double adherence,
}) {
  final last = transfusions.firstOrNull;
  final activeMeds = medicines.where((m) => m.enabled).length;
  final nextDate = effectiveNext.date;
  final nextLine = nextDate == null
      ? 'Next: -'
      : 'Next: ${_date(nextDate)} (${effectiveNext.source.label})';
  return pw.Row(
    children: [
      pw.Expanded(
        child: _statCard(
          'TRANSFUSION OVERVIEW',
          transfusions.length.toString(),
          'Total Transfusions',
          ['Last: ${last == null ? '-' : _date(last.date)}', nextLine],
        ),
      ),
      pw.SizedBox(width: 9),
      pw.Expanded(
        child: _statCard(
          'AVERAGE INTERVAL',
          avgInterval == null ? '-' : avgInterval.round().toString(),
          avgInterval == null ? 'No interval data' : 'Days',
          [
            'Pattern: ${_cycleStatus(prediction)}',
            'Confidence: ${_confidence(prediction)}',
          ],
        ),
      ),
      pw.SizedBox(width: 9),
      pw.Expanded(
        child: _statCard(
          'MEDICINES TRACKED',
          activeMeds.toString(),
          'Active Medicines',
          [
            'Adherence: ${adherence == 0 ? '-' : '${adherence.round()}%'}',
            'Status: ${medicines.isEmpty ? 'No records' : 'Tracked'}',
          ],
        ),
      ),
      pw.SizedBox(width: 9),
      pw.Expanded(
        child: _statCard(
          'HEALTH STATUS',
          _urgencyLabel(prediction?.urgency),
          'Cycle Status',
          [
            'Risk: ${_urgencyLabel(prediction?.urgency)}',
            'Trend: ${_trendLabel(prediction?.trend)}',
          ],
          valueSmall: true,
        ),
      ),
    ],
  );
}

pw.Widget _statCard(
  String title,
  String value,
  String subtitle,
  List<String> lines, {
  bool valueSmall = false,
}) {
  return _card(
    padding: const pw.EdgeInsets.all(12),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _sectionTitle(title),
        pw.SizedBox(height: 14),
        pw.Text(
          _cleanPdfText(value),
          style: pw.TextStyle(
            color: _green,
            fontSize: valueSmall ? 16 : 20,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.Text(
          _cleanPdfText(subtitle),
          style: pw.TextStyle(color: _slate, fontSize: 8),
        ),
        pw.SizedBox(height: 10),
        ...lines.map(
          (line) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Text(
              _cleanPdfText(line),
              style: pw.TextStyle(color: _ink, fontSize: 8),
            ),
          ),
        ),
      ],
    ),
  );
}

pw.Widget _historySection(List<Transfusion> transfusions) {
  return _sectionCard(
    'TRANSFUSION HISTORY',
    transfusions.isEmpty
        ? _empty('No transfusion records available')
        : pw.Column(
            children: [
              _table(
                ['#', 'Date', 'Hb', 'Volume', 'Hospital'],
                transfusions.take(8).toList().asMap().entries.map((entry) {
                  final t = entry.value;
                  return [
                    '${entry.key + 1}',
                    _date(t.date),
                    t.hemoglobin > 0 ? t.hemoglobin.toStringAsFixed(1) : '-',
                    t.volume > 0 ? '${t.volume}' : '-',
                    _cleanPdfText(t.hospital),
                  ];
                }).toList(),
                widths: const {
                  0: pw.FixedColumnWidth(16),
                  1: pw.FlexColumnWidth(1.1),
                  2: pw.FlexColumnWidth(0.7),
                  3: pw.FlexColumnWidth(0.8),
                  4: pw.FlexColumnWidth(1.8),
                },
              ),
              pw.SizedBox(height: 8),
              pw.Row(
                children: [
                  pw.Text(
                    'Total Records: ${transfusions.length}',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 8,
                    ),
                  ),
                  pw.Spacer(),
                  pw.Text(
                    'Full history stored in app',
                    style: pw.TextStyle(color: _green, fontSize: 7.5),
                  ),
                ],
              ),
            ],
          ),
  );
}

pw.Widget _healthTrendsSection({
  required List<LabReport> labs,
  required List<Transfusion> transfusions,
  required CareIntelligenceSnapshot intelligence,
}) {
  final hbPoints = _hbPoints(
    labs,
    transfusions,
  ).take(8).toList().reversed.toList();
  final ferritinPoints = labs
      .where((lab) => lab.ferritin != null && lab.ferritin! > 0)
      .take(8)
      .map((lab) => _ChartPoint(lab.date, lab.ferritin!))
      .toList()
      .reversed
      .toList();
  final intervalPoints = _intervalPoints(
    transfusions,
  ).take(8).toList().reversed.toList();
  return _sectionCard(
    'HEALTH TRENDS',
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          children: [
            pw.Expanded(
              child: _lineChart('Hemoglobin (Hb)', 'g/dL', hbPoints, _green),
            ),
            pw.SizedBox(width: 12),
            pw.Expanded(
              child: _lineChart(
                'Ferritin',
                'ng/mL',
                ferritinPoints,
                PdfColor.fromHex('#4F46E5'),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        _lineChart(
          'Transfusion Interval',
          'days',
          intervalPoints,
          PdfColor.fromHex('#0EA5E9'),
          short: true,
        ),
        pw.SizedBox(height: 10),
        _softInsight(_trendInsight(intelligence)),
      ],
    ),
  );
}

pw.Widget _lineChart(
  String title,
  String unit,
  List<_ChartPoint> points,
  PdfColor color, {
  bool short = false,
}) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        title,
        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
      ),
      pw.Text('($unit)', style: pw.TextStyle(color: _slate, fontSize: 7)),
      pw.SizedBox(height: 5),
      if (points.length < 2)
        _empty('Not enough real history to render chart')
      else
        pw.Container(
          height: short ? 76 : 94,
          child: pw.CustomPaint(
            painter: (canvas, size) =>
                _paintLineChart(canvas, size, points, color),
          ),
        ),
    ],
  );
}

void _paintLineChart(
  PdfGraphics canvas,
  PdfPoint size,
  List<_ChartPoint> points,
  PdfColor color,
) {
  final left = 20.0;
  final right = 6.0;
  final top = 8.0;
  final bottom = 18.0;
  final width = size.x - left - right;
  final height = size.y - top - bottom;
  final values = points.map((p) => p.value).toList();
  var minValue = values.reduce(math.min);
  var maxValue = values.reduce(math.max);
  if (minValue == maxValue) {
    minValue -= 1;
    maxValue += 1;
  }
  canvas
    ..setStrokeColor(PdfColor.fromHex('#DDEBE4'))
    ..setLineWidth(0.6);
  for (var i = 0; i < 4; i++) {
    final y = top + height * i / 3;
    canvas.drawLine(left, y, left + width, y);
    canvas.strokePath();
  }
  final coords = <PdfPoint>[];
  for (var i = 0; i < points.length; i++) {
    final x = left + width * (i / (points.length - 1));
    final normalized = (points[i].value - minValue) / (maxValue - minValue);
    final y = top + height - normalized * height;
    coords.add(PdfPoint(x, y));
  }
  canvas
    ..setStrokeColor(color)
    ..setLineWidth(1.4);
  for (var i = 0; i < coords.length - 1; i++) {
    canvas.drawLine(coords[i].x, coords[i].y, coords[i + 1].x, coords[i + 1].y);
    canvas.strokePath();
  }
  for (final point in coords) {
    canvas
      ..setFillColor(PdfColors.white)
      ..drawEllipse(point.x - 2.2, point.y - 2.2, 4.4, 4.4)
      ..fillPath()
      ..setStrokeColor(color)
      ..setLineWidth(1)
      ..drawEllipse(point.x - 2.2, point.y - 2.2, 4.4, 4.4)
      ..strokePath();
  }
}

pw.Widget _medicineSection(
  List<Medicine> medicines,
  Map<String, MedicineStock> stocks,
  double adherence,
) {
  return _sectionCard(
    'MEDICINE SUMMARY',
    medicines.isEmpty
        ? _empty('No medicine records available')
        : pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _table(
                ['Medicine', 'Dose', 'Schedule', 'Status'],
                medicines.map((m) {
                  final stock = stocks[m.id];
                  return [
                    _cleanPdfText(m.name, fallback: 'Medicine'),
                    _cleanPdfText(m.dosage),
                    _englishMedicineSchedule(m),
                    m.enabled
                        ? 'Active${stock?.isLow == true ? ' / Low stock' : ''}'
                        : 'Inactive',
                  ];
                }).toList(),
                widths: const {
                  0: pw.FlexColumnWidth(1.6),
                  1: pw.FlexColumnWidth(1.0),
                  2: pw.FlexColumnWidth(1.6),
                  3: pw.FlexColumnWidth(1.0),
                },
              ),
              pw.SizedBox(height: 12),
              pw.Text(
                'Overall Adherence: ${adherence == 0 ? 'No adherence history' : '${adherence.round()}%'}',
                style: pw.TextStyle(color: _ink, fontSize: 8.5),
              ),
            ],
          ),
  );
}

pw.Widget _intelligenceSection(CareIntelligenceSnapshot intelligence) {
  final insights = intelligence.insights;
  return _sectionCard(
    'INTELLIGENCE SUMMARY',
    insights.isEmpty
        ? _empty('No intelligence insights available from stored records yet')
        : pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: insights
                .map(
                  (insight) => pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 6),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Container(
                          width: 10,
                          height: 10,
                          decoration: pw.BoxDecoration(
                            color: _green,
                            shape: pw.BoxShape.circle,
                          ),
                        ),
                        pw.SizedBox(width: 7),
                        pw.Expanded(
                          child: pw.Text(
                            _cleanPdfText(insight),
                            style: pw.TextStyle(fontSize: 8.4, color: _ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
  );
}

pw.Widget _predictionSection(
  CyclePrediction? prediction,
  ({DateTime? date, NextExpectedSource source}) effectiveNext,
) {
  final nextDate = effectiveNext.date;
  final daysLeft = nextDate == null
      ? 0
      : (nextDate.difference(DateTime.now()).inDays < 0
            ? 0
            : nextDate.difference(DateTime.now()).inDays);
  return _sectionCard(
    'NEXT TRANSFUSION PREDICTION',
    nextDate == null
        ? _empty('No transfusion prediction available')
        : pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                children: [
                  pw.Text(
                    _date(nextDate),
                    style: pw.TextStyle(
                      color: _green,
                      fontSize: 17,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Spacer(),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: pw.BoxDecoration(
                      color: _greenPale,
                      borderRadius: pw.BorderRadius.circular(7),
                    ),
                    child: pw.Text(
                      '$daysLeft Days Left',
                      style: pw.TextStyle(
                        color: _greenDark,
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 8,
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 7),
              pw.Row(
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: pw.BoxDecoration(
                      color:
                          effectiveNext.source ==
                              NextExpectedSource.userSchedule
                          ? _greenPale
                          : _clinicalMuted,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      effectiveNext.source.label,
                      style: pw.TextStyle(
                        color:
                            effectiveNext.source ==
                                NextExpectedSource.userSchedule
                            ? _greenDark
                            : _clinicalInk,
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 7,
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 6),
                  pw.Expanded(
                    child: pw.Text(
                      prediction == null
                          ? 'Expected window from threshold fallback.'
                          : 'Expected window based on local records. Confidence: ${_confidence(prediction)}.',
                      style: pw.TextStyle(color: _ink, fontSize: 8),
                    ),
                  ),
                ],
              ),
            ],
          ),
  );
}

pw.Widget _metricsSection(
  LabReport? latestLab,
  LabReport latestFerritin,
  CareIntelligenceSnapshot intelligence,
) {
  final extraMetrics = <pw.Widget>[
    if (latestLab?.wbc != null)
      _miniMetric(
        'WBC',
        latestLab!.wbc!.toStringAsFixed(1),
        'Latest available lab value',
      ),
    if (latestLab?.platelets != null)
      _miniMetric(
        'Platelets',
        latestLab!.platelets!.toString(),
        'Latest available lab value',
      ),
  ];
  return _sectionCard(
    'HEALTH METRICS',
    pw.Column(
      children: [
        pw.Row(
          children: [
            pw.Expanded(
              child: _miniMetric(
                'Latest Hb',
                latestLab == null || latestLab.hemoglobin <= 0
                    ? '-'
                    : latestLab.hemoglobin.toStringAsFixed(1),
                latestLab == null
                    ? 'No lab records available'
                    : 'g/dL on ${_date(latestLab.date)}',
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: _miniMetric(
                'Ferritin',
                latestFerritin.id.isEmpty
                    ? '-'
                    : latestFerritin.ferritin!.toStringAsFixed(0),
                latestFerritin.id.isEmpty
                    ? 'No ferritin records available'
                    : 'ng/mL on ${_date(latestFerritin.date)}',
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: _miniMetric(
                'Trend Status',
                _ferritinTrend(intelligence.patterns.ferritinTrend),
                'Real lab records only',
              ),
            ),
          ],
        ),
        if (extraMetrics.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              for (var i = 0; i < extraMetrics.length; i++) ...[
                pw.Expanded(child: extraMetrics[i]),
                if (i != extraMetrics.length - 1) pw.SizedBox(width: 8),
              ],
              if (extraMetrics.length == 1) pw.Expanded(child: pw.SizedBox()),
            ],
          ),
        ],
      ],
    ),
  );
}

pw.Widget _contactsSection(AppSettings settings) {
  return _sectionCard(
    'MEDICAL CONTACTS',
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _contactLine('Doctor', settings.doctorName),
        _contactLine('Hospital', settings.hospitalName),
        _contactLine('Phone', settings.contactPhone),
      ],
    ),
  );
}

pw.Widget _notesSection(
  List<HospitalVisit> visits,
  List<SymptomEntry> symptoms,
  Transfusion? latestTransfusion,
  List<BloodDonor> donors,
  List<GrowthRecord> growthRecords,
) {
  final latestGrowth = growthRecords.firstOrNull;
  final eligibleDonors = donors
      .where((donor) => donor.isLikelyEligible())
      .length;
  final notes = <String>[
    if (eligibleDonors > 0) '$eligibleDonors blood donor contacts likely ready',
    if (latestGrowth?.weightKg != null)
      'Latest weight: ${latestGrowth!.weightKg!.toStringAsFixed(1)} kg',
    if (latestTransfusion?.notes.trim().isNotEmpty == true)
      latestTransfusion!.notes,
    ...visits
        .where((v) => v.notes.trim().isNotEmpty)
        .take(2)
        .map((v) => v.notes),
    ...symptoms
        .where((s) => s.notes.trim().isNotEmpty)
        .take(2)
        .map((s) => s.notes),
  ];
  return _sectionCard(
    'NOTES',
    notes.isEmpty
        ? _empty('No user-entered notes available')
        : pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: notes
                .take(4)
                .map(
                  (note) => pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 7),
                    child: pw.Text(
                      _cleanPdfText(note, maxLength: 120),
                      style: pw.TextStyle(color: _ink, fontSize: 8.5),
                    ),
                  ),
                )
                .toList(),
          ),
  );
}

pw.Widget _summarySection(String generated, String reportId) {
  return _sectionCard(
    'REPORT SUMMARY',
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _contactLine('Report Type', 'Comprehensive'),
        _contactLine('Generated On', generated),
        _contactLine('Data Source', 'ThalCare+ App (Local)'),
        _contactLine('Report ID', reportId),
        pw.SizedBox(height: 8),
        pw.Text(
          'This report is computer generated and does not replace medical advice.',
          style: pw.TextStyle(color: _ink, fontSize: 8),
        ),
      ],
    ),
  );
}

pw.Widget _visitsAndSymptomsTables(
  List<HospitalVisit> visits,
  List<SymptomEntry> symptoms,
) {
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(
        child: _sectionCard(
          'HOSPITAL VISITS',
          visits.isEmpty
              ? _empty('No hospital visit records available')
              : _table(
                  ['Date', 'Hospital', 'Doctor', 'Reason'],
                  visits
                      .take(12)
                      .map(
                        (v) => [
                          _date(v.date),
                          _cleanPdfText(v.hospital),
                          _cleanPdfText(v.doctor),
                          _cleanPdfText(v.reason),
                        ],
                      )
                      .toList(),
                ),
        ),
      ),
      pw.SizedBox(width: 10),
      pw.Expanded(
        child: _sectionCard(
          'SYMPTOM NOTES',
          symptoms.isEmpty
              ? _empty('No symptom records available')
              : _table(
                  ['Date', 'Symptoms', 'Severity'],
                  symptoms
                      .take(12)
                      .map(
                        (s) => [
                          _date(s.date),
                          _cleanPdfText(s.symptoms.join(', ')),
                          '${s.severity}/3',
                        ],
                      )
                      .toList(),
                ),
        ),
      ),
    ],
  );
}

pw.Widget _sectionCard(String title, pw.Widget child) {
  return _card(
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [_sectionTitle(title), pw.SizedBox(height: 9), child],
    ),
  );
}

pw.Widget _card({
  required pw.Widget child,
  pw.EdgeInsets padding = const pw.EdgeInsets.all(11),
}) {
  return pw.Container(
    padding: padding,
    decoration: pw.BoxDecoration(
      color: PdfColors.white,
      borderRadius: pw.BorderRadius.circular(10),
      border: pw.Border.all(color: _border, width: 0.65),
    ),
    child: child,
  );
}

pw.Widget _sectionTitle(String title) {
  return pw.Row(
    children: [
      pw.Container(
        width: 16,
        height: 16,
        decoration: pw.BoxDecoration(
          color: _greenPale,
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Center(
          child: pw.Text(
            '+',
            style: pw.TextStyle(
              color: _green,
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      ),
      pw.SizedBox(width: 7),
      pw.Text(
        title,
        style: pw.TextStyle(
          color: _greenDark,
          fontSize: 10,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    ],
  );
}

pw.Widget _table(
  List<String> headers,
  List<List<String>> rows, {
  Map<int, pw.TableColumnWidth>? widths,
}) {
  return pw.Builder(
    builder: (context) {
      final baseStyle = pw.Theme.of(context).defaultTextStyle;
      return pw.TableHelper.fromTextArray(
        context: context,
        headers: headers,
        data: rows
            .map(
              (row) => row
                  .map((cell) => _cleanPdfText(cell, fallback: '-'))
                  .toList(),
            )
            .toList(),
        headerStyle: baseStyle.merge(
          pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
            fontSize: 7.2,
          ),
        ),
        headerDecoration: pw.BoxDecoration(
          color: _green,
          borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
        ),
        cellStyle: baseStyle.merge(pw.TextStyle(fontSize: 7.1, color: _ink)),
        cellAlignment: pw.Alignment.centerLeft,
        headerAlignment: pw.Alignment.centerLeft,
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        border: pw.TableBorder(
          horizontalInside: pw.BorderSide(
            color: PdfColor.fromHex('#E5E7EB'),
            width: 0.35,
          ),
          verticalInside: pw.BorderSide(
            color: PdfColor.fromHex('#EEF2F7'),
            width: 0.3,
          ),
          bottom: pw.BorderSide(color: PdfColor.fromHex('#E5E7EB'), width: 0.4),
        ),
        columnWidths: widths,
      );
    },
  );
}

pw.Widget _empty(String label) {
  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: pw.BoxDecoration(
      color: PdfColor.fromHex('#F8FAFC'),
      borderRadius: pw.BorderRadius.circular(8),
      border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0'), width: 0.5),
    ),
    child: pw.Text(
      _cleanPdfText(label),
      style: pw.TextStyle(fontSize: 8, color: _slate),
    ),
  );
}

pw.Widget _softInsight(String text) {
  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    decoration: pw.BoxDecoration(
      color: _greenPale,
      borderRadius: pw.BorderRadius.circular(8),
    ),
    child: pw.Text(
      _cleanPdfText(text),
      style: pw.TextStyle(
        fontSize: 8.2,
        color: _ink,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  );
}

pw.Widget _miniMetric(String label, String value, String caption) {
  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      color: PdfColor.fromHex('#F8FAFC'),
      borderRadius: pw.BorderRadius.circular(8),
      border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0'), width: 0.5),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: pw.TextStyle(color: _slate, fontSize: 7.5)),
        pw.SizedBox(height: 3),
        pw.Text(
          _cleanPdfText(value),
          style: pw.TextStyle(
            color: _green,
            fontSize: 14,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.Text(
          _cleanPdfText(caption),
          style: pw.TextStyle(color: _muted, fontSize: 7),
        ),
      ],
    ),
  );
}

pw.Widget _footer(String generated) {
  return pw.Container(
    padding: const pw.EdgeInsets.only(top: 8),
    decoration: pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(color: _border, width: 0.5)),
    ),
    child: pw.Row(
      children: [
        pw.Text(
          'Generated locally by ThalCare+',
          style: pw.TextStyle(
            color: _greenDark,
            fontSize: 7.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.Spacer(),
        pw.Text(
          'Informational only - not medical advice - $generated',
          style: pw.TextStyle(color: _slate, fontSize: 7),
        ),
      ],
    ),
  );
}

pw.Widget _label(String text) =>
    pw.Text(_cleanPdfText(text), style: pw.TextStyle(color: _ink, fontSize: 8));

pw.Widget _value(String? text) => pw.Text(
  _cleanPdfText(text),
  style: pw.TextStyle(color: _ink, fontSize: 8, fontWeight: pw.FontWeight.bold),
);

pw.Widget _contactLine(String label, String? value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '$label:  ',
          style: pw.TextStyle(
            color: _ink,
            fontSize: 8,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            _cleanPdfText(value),
            style: pw.TextStyle(color: _ink, fontSize: 8),
          ),
        ),
      ],
    ),
  );
}

List<_ChartPoint> _hbPoints(
  List<LabReport> labs,
  List<Transfusion> transfusions,
) {
  final points = <_ChartPoint>[
    ...labs
        .where((lab) => lab.hemoglobin > 0)
        .map((lab) => _ChartPoint(lab.date, lab.hemoglobin)),
    ...transfusions
        .where((t) => t.hemoglobin > 0)
        .map((t) => _ChartPoint(t.date, t.hemoglobin)),
  ]..sort((a, b) => b.date.compareTo(a.date));
  final seen = <String>{};
  return points
      .where((point) => seen.add('${isoDate(point.date)}-${point.value}'))
      .toList();
}

List<_ChartPoint> _intervalPoints(List<Transfusion> transfusions) {
  final sorted = [...transfusions]..sort((a, b) => b.date.compareTo(a.date));
  final points = <_ChartPoint>[];
  for (var i = 0; i < sorted.length - 1; i++) {
    final days = sorted[i].date.difference(sorted[i + 1].date).inDays;
    if (days > 0 && days <= 365) {
      points.add(_ChartPoint(sorted[i].date, days.toDouble()));
    }
  }
  return points;
}

double? _averageInterval(List<Transfusion> transfusions) {
  final points = _intervalPoints(transfusions);
  if (points.isEmpty) return null;
  return points.map((p) => p.value).reduce((a, b) => a + b) / points.length;
}

double _medicineAdherence(CareIntelligenceSnapshot intelligence) {
  return intelligence.adherence.totalDoses == 0
      ? 0
      : intelligence.adherence.adherencePercent;
}

String _trendInsight(CareIntelligenceSnapshot intelligence) {
  if (intelligence.insights.isNotEmpty) {
    return 'Trend Insight: ${intelligence.insights.first}';
  }
  return 'Trend Insight: Not enough stored history for trend insight.';
}

String _date(DateTime date) => DateFormat('MMM d, yyyy', 'en_US').format(date);

String _dateText(String raw) {
  final parsed = DateTime.tryParse(raw.trim());
  if (parsed == null) return raw;
  final age = calcAge(parsed);
  final ageText = age.valid ? ' (${age.years}Y ${age.months}M)' : '';
  return '${_date(parsed)}$ageText';
}

String _englishSchedule(List<String> times) {
  final cleaned =
      times
          .map(canonicalTime)
          .where((time) => RegExp(r'^\d{2}:\d{2}$').hasMatch(time))
          .toSet()
          .toList()
        ..sort();
  if (cleaned.isEmpty) return 'Not scheduled';
  return cleaned.map(_englishTime).join(', ');
}

/// Formats the currently persisted schedule without altering report layout.
/// Legacy medicines continue to use their daily [Medicine.times] schedule;
/// Custom Weekly medicines use their explicit weekday/time pairs instead.
@visibleForTesting
String englishMedicineSchedule(Medicine medicine) =>
    _englishMedicineSchedule(medicine);

String _englishMedicineSchedule(Medicine medicine) {
  if (medicine.frequency == 'Custom Weekly') {
    final slots =
        medicine.weeklySchedule
            .where(
              (slot) =>
                  slot.weekday >= DateTime.monday &&
                  slot.weekday <= DateTime.sunday &&
                  RegExp(r'^\d{2}:\d{2}$').hasMatch(canonicalTime(slot.time)),
            )
            .map(
              (slot) => (weekday: slot.weekday, time: canonicalTime(slot.time)),
            )
            .toSet()
            .toList()
          ..sort((a, b) {
            final day = a.weekday.compareTo(b.weekday);
            return day != 0 ? day : a.time.compareTo(b.time);
          });
    if (slots.isEmpty) return 'Not scheduled';
    return slots
        .map(
          (slot) =>
              '${weekdayName(slot.weekday, short: true)} ${_englishTime(slot.time)}',
        )
        .join(', ');
  }
  return _englishSchedule(medicine.times);
}

String _englishTime(String value) {
  final parts = value.split(':');
  final hour = int.tryParse(parts.first) ?? 0;
  final minute = int.tryParse(parts.last) ?? 0;
  final suffix = hour >= 12 ? 'PM' : 'AM';
  final displayHour = hour % 12 == 0 ? 12 : hour % 12;
  return '$displayHour:${minute.toString().padLeft(2, '0')} $suffix';
}

String _initials(String value) {
  final parts = value
      .trim()
      .split(RegExp(r'\s+'))
      .where((e) => e.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'TC';
  return parts.take(2).map((e) => e[0].toUpperCase()).join();
}

String _cycleStatus(CyclePrediction? prediction) {
  if (prediction == null) return 'No data';
  if (prediction.irregular || prediction.anomalyDetected) return 'Changed';
  if (prediction.trend == CycleTrend.stable) return 'Stable';
  return _trendLabel(prediction.trend);
}

String _confidence(CyclePrediction? prediction) {
  if (prediction == null) return '-';
  switch (prediction.confidence) {
    case IntelligenceConfidence.high:
      return 'High';
    case IntelligenceConfidence.medium:
      return 'Medium';
    case IntelligenceConfidence.low:
      return 'Low';
  }
}

String _urgencyLabel(CareUrgency? urgency) {
  switch (urgency) {
    case CareUrgency.stable:
      return 'Stable';
    case CareUrgency.approaching:
      return 'Approaching';
    case CareUrgency.dueSoon:
      return 'Due Soon';
    case CareUrgency.delayed:
      return 'Delayed';
    case CareUrgency.criticalAttention:
      return 'Attention';
    case null:
      return 'No data';
  }
}

String _trendLabel(CycleTrend? trend) {
  switch (trend) {
    case CycleTrend.stable:
      return 'Stable';
    case CycleTrend.becomingMoreFrequent:
      return 'Shortening';
    case CycleTrend.becomingLessFrequent:
      return 'Extending';
    case CycleTrend.unknown:
    case null:
      return 'No trend';
  }
}

String _ferritinTrend(FerritinTrend trend) {
  switch (trend) {
    case FerritinTrend.stable:
      return 'Stable';
    case FerritinTrend.rising:
      return 'Rising';
    case FerritinTrend.falling:
      return 'Falling';
    case FerritinTrend.elevatedRecently:
      return 'Elevated';
    case FerritinTrend.unknown:
      return 'No trend';
  }
}

String _lowHbRiskLabel(LowHbRiskLevel risk) {
  switch (risk) {
    case LowHbRiskLevel.low:
      return 'Low';
    case LowHbRiskLevel.moderate:
      return 'Moderate';
    case LowHbRiskLevel.elevated:
      return 'Elevated';
    case LowHbRiskLevel.unknown:
      return 'Unknown';
  }
}

String _cleanPdfText(
  String? value, {
  String fallback = '-',
  int maxLength = 160,
}) {
  var text = (value ?? '')
      .replaceAll('\u00A0', ' ')
      .replaceAll('\u2013', '-')
      .replaceAll('\u2014', '-')
      .replaceAll('\u2212', '-')
      .replaceAll('\u2018', "'")
      .replaceAll('\u2019', "'")
      .replaceAll('\u201C', '"')
      .replaceAll('\u201D', '"')
      .replaceAll('\u2026', '...')
      .replaceAll(
        RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F]'),
        '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (text.isEmpty) return fallback;
  if (text.length <= maxLength) return text;
  return '${text.substring(0, maxLength - 3).trimRight()}...';
}

Map<String, dynamic> _map(Object? value) {
  if (value is! Map) return const {};
  return value.map((key, value) => MapEntry(key.toString(), value));
}

List<Map<String, dynamic>> _maps(Object? value) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map(
        (entry) => entry.map((key, value) => MapEntry(key.toString(), value)),
      )
      .toList();
}

class _ChartPoint {
  const _ChartPoint(this.date, this.value);
  final DateTime date;
  final double value;
}

final _green = PdfColor.fromHex('#047857');
final _greenDark = PdfColor.fromHex('#065F46');
final _greenPale = PdfColor.fromHex('#E6F5EF');
final _ink = PdfColor.fromHex('#111827');
final _slate = PdfColor.fromHex('#667085');
final _muted = PdfColor.fromHex('#94A3B8');
final _border = PdfColor.fromHex('#BBDDD1');
final _clinicalInk = PdfColor.fromHex('#111827');
final _clinicalMuted = PdfColor.fromHex('#6B7280');
final _clinicalRule = PdfColor.fromHex('#D1D5DB');
final _clinicalHeaderFill = PdfColor.fromHex('#F3F4F6');
