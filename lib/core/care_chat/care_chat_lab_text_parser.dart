import 'care_chat_models.dart';
import 'care_chat_text_utils.dart';

class _DateCandidate {
  final DateTime date;
  final int priority;
  const _DateCandidate({required this.date, required this.priority});
}

/// Deterministic lab-value extraction from typed or OCR text. Never invents values.
class CareChatLabTextParser {
  static CareChatLabDraft? parse(String raw, {DateTime? defaultDate}) {
    if (raw.trim().isEmpty) return null;
    final text = careChatAsciiDigits(raw);
    final textLower = text.toLowerCase();
    final uncertain = <String>{};
    final parsedValues = <String>[];

    final hb = _firstMatchDouble(text, [
      RegExp(r'hb\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'hemoglobin\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'হিমোগ্লোবিন\s*[:=]?\s*(\d+(?:\.\d+)?)'),
    ]);
    if (hb == null) return null;
    _appendParsedValue(parsedValues, text, 'Hb', [
      RegExp(r'hb\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'hemoglobin\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);

    final ferritin = _firstMatchDouble(text, [
      RegExp(r'ferritin\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'ফেরিটিন\s*[:=]?\s*(\d+(?:\.\d+)?)'),
    ]);
    if (textLower.contains('ferritin') && ferritin == null) {
      uncertain.add('Ferritin');
    }
    _appendParsedValue(parsedValues, text, 'Ferritin', [
      RegExp(r'ferritin\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);

    final wbc = _firstMatchDouble(text, [
      RegExp(r'wbc\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    if (textLower.contains('wbc') && wbc == null) {
      uncertain.add('WBC');
    }
    _appendParsedValue(parsedValues, text, 'WBC', [
      RegExp(r'wbc\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);

    final plateletsDouble = _firstMatchDouble(text, [
      RegExp(r'platelet[s]?\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'plt\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    final platelets = plateletsDouble?.round();
    if ((textLower.contains('platelet') || textLower.contains('plt')) && platelets == null) {
      uncertain.add('Platelets');
    }
    _appendParsedValue(parsedValues, text, 'Platelets', [
      RegExp(r'platelet[s]?\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'plt\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);

    _appendParsedValue(parsedValues, text, 'Creatinine', [
      RegExp(r'\bcr\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'\bcre\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'creatinine\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'ক্রিয়েটিনিন\s*[:=]?\s*(\d+(?:\.\d+)?)'),
    ]);

    _appendParsedValue(parsedValues, text, 'TSH', [
      RegExp(r'\btsh\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'থাইরয়েড\s*[:=]?\s*(\d+(?:\.\d+)?)'),
    ]);

    _appendParsedValue(parsedValues, text, 'Vitamin D', [
      RegExp(r'vitamin\s*d\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'vit\s*d\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'25[\s-]?oh\s*vit\s*d\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'vit[\s-]d\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'ভিটামিন\s*ডি\s*[:=]?\s*(\d+(?:\.\d+)?)'),
    ]);

    _appendParsedValue(parsedValues, text, 'Hct', [
      RegExp(r'\bhct\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    _appendParsedValue(parsedValues, text, 'MCV', [
      RegExp(r'\bmcv\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    _appendParsedValue(parsedValues, text, 'MCH', [
      RegExp(r'\bmch\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    _appendParsedValue(parsedValues, text, 'MCHC', [
      RegExp(r'\bmchc\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    _appendParsedValue(parsedValues, text, 'RDW', [
      RegExp(r'\brdw\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);

    _appendParsedValue(parsedValues, text, 'Neutrophil', [
      RegExp(r'neutrophil\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'\bneu\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    _appendParsedValue(parsedValues, text, 'Lymphocyte', [
      RegExp(r'lymphocyte\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'\btym\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    _appendParsedValue(parsedValues, text, 'Monocyte', [
      RegExp(r'monocyte\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'\bmon\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    _appendParsedValue(parsedValues, text, 'Eosinophil', [
      RegExp(r'eosinophil\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'\beos\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);
    _appendParsedValue(parsedValues, text, 'Basophil', [
      RegExp(r'basophil\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
      RegExp(r'\bbaso\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);

    _appendParsedValue(parsedValues, text, 'ESR', [
      RegExp(r'\besr\b\s*[:=]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    ]);

    final reportType = _detectReportType(textLower);

    final allCandidates = _collectAllDateCandidates(text);
    final uniqueCandidates = _dedupeDates(allCandidates);
    final uniqueDates = uniqueCandidates.map((c) => DateTime(c.date.year, c.date.month, c.date.day)).toList();

    DateTime primaryDate;
    final candidateDates = <DateTime>[];

    if (uniqueDates.isEmpty) {
      primaryDate = defaultDate != null
          ? DateTime(defaultDate.year, defaultDate.month, defaultDate.day)
          : DateTime(0);
      uncertain.add('Date');
    } else {
      uniqueCandidates.sort((a, b) => a.priority.compareTo(b.priority));
      primaryDate = DateTime(
        uniqueCandidates.first.date.year,
        uniqueCandidates.first.date.month,
        uniqueCandidates.first.date.day,
      );
      candidateDates.addAll(uniqueDates);
      if (uniqueDates.length >= 2) {
        uncertain.add('Date');
      }
    }

    final patientId = _parsePatientId(text);
    final hasPatientIdKeyword = RegExp(r'(patient\s*id|pid|reg(istration)?\s*no|id)\s*:', caseSensitive: false).hasMatch(text);
    if (hasPatientIdKeyword && patientId == null) {
      uncertain.add('Patient ID');
    }

    final patientName = _parsePatientName(text);
    final hasNameKeyword = RegExp(r'(patient\s*)?name\s*:', caseSensitive: false).hasMatch(text);
    if (hasNameKeyword && patientName == null) {
      uncertain.add('Patient Name');
    }

    final dateOnly = DateTime(primaryDate.year, primaryDate.month, primaryDate.day);
    final fingerprint = _fnv1a32Hex(
      '${reportType ?? ''}|${_isoDate(dateOnly)}|'
      '${hb.toStringAsFixed(1)}|'
      '${ferritin?.toStringAsFixed(0) ?? ''}|'
      '${patientId ?? ''}',
    );

    final notesBuffer = StringBuffer();
    notesBuffer.writeln('[fingerprint:$fingerprint]');
    if (parsedValues.isNotEmpty) {
      notesBuffer.writeln('[ParsedValues]');
      for (final pv in parsedValues) {
        notesBuffer.writeln(pv);
      }
    }
    notesBuffer.write('Imported via CareChat');
    final notes = notesBuffer.toString();

    return CareChatLabDraft(
      date: dateOnly,
      hemoglobin: hb,
      ferritin: ferritin,
      wbc: wbc,
      platelets: platelets,
      reportType: reportType,
      patientName: patientName,
      patientId: patientId,
      notes: notes,
      uncertainFields: uncertain,
      candidateDates: candidateDates,
    );
  }

  static List<_DateCandidate> _collectAllDateCandidates(String text) {
    final candidates = <_DateCandidate>[];

    void addIfValid(DateTime? d, int priority) {
      if (d != null) {
        candidates.add(_DateCandidate(date: d, priority: priority));
      }
    }

    final labelPatterns = <List<dynamic>>[
      [1, [RegExp(r'report\s*date\s*:?\s*', caseSensitive: false), RegExp(r'রিপোর্ট\s*তারিখ\s*:?\s*')]],
      [2, [RegExp(r'collection\s*date\s*:?\s*', caseSensitive: false), RegExp(r'collected\s*on\s*:?\s*', caseSensitive: false), RegExp(r'সংগ্রহের\s*তারিখ\s*:?\s*')]],
      [3, [RegExp(r'updated\s*on\s*:?\s*', caseSensitive: false), RegExp(r'আপডেট\s*:?\s*'), RegExp(r'print\s*date\s*:?\s*', caseSensitive: false)]],
    ];

    for (final group in labelPatterns) {
      final priority = group[0] as int;
      final labelRes = group[1] as List<RegExp>;
      for (final labelRe in labelRes) {
        for (final labelMatch in labelRe.allMatches(text)) {
          final tail = text.substring(labelMatch.end);
          addIfValid(_tryIsoFirst(tail), priority);
          addIfValid(_trySlashDateFirst(tail), priority);
          addIfValid(_tryDayMonYearFirst(tail), priority);
          addIfValid(_tryMmmYyyyFirst(tail), priority);
          addIfValid(_tryBengaliDateFirst(tail), priority);
        }
      }
    }

    for (final m in RegExp(r'(\d{4})-(\d{2})-(\d{2})').allMatches(text)) {
      final y = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      final d = int.parse(m.group(3)!);
      if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) {
        addIfValid(DateTime(y, mo, d), 4);
      }
    }

    for (final m in RegExp(r'(?<![\d-])(\d{1,2})[\./-](\d{1,2})[\./-](\d{2,4})(?!\d)').allMatches(text)) {
      addIfValid(_parseSlashMatch(m), 5);
    }

    for (final m in _bengaliDateRegex().allMatches(text)) {
      addIfValid(_parseBengaliMatch(m), 6);
    }

    for (final m in RegExp(
      r'\b(\d{1,2})\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?,?\s+(\d{4})\b',
      caseSensitive: false,
    ).allMatches(text)) {
      addIfValid(_parseDayMonYearMatch(m), 4);
    }
    for (final m in RegExp(
      r'\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(\d{1,2}),?\s+(\d{4})\b',
      caseSensitive: false,
    ).allMatches(text)) {
      addIfValid(_parseMonDayYearMatch(m), 4);
    }
    for (final m in RegExp(r'\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s*,?\s*(\d{4})\b', caseSensitive: false).allMatches(text)) {
      addIfValid(_parseMmmYyyyMatch(m), 7);
    }

    return candidates;
  }

  static List<_DateCandidate> _dedupeDates(List<_DateCandidate> candidates) {
    final seen = <String, _DateCandidate>{};
    for (final c in candidates) {
      final key = '${c.date.year}-${c.date.month}-${c.date.day}';
      final existing = seen[key];
      if (existing == null || c.priority < existing.priority) {
        seen[key] = c;
      }
    }
    return seen.values.toList();
  }

  static DateTime? _tryIsoFirst(String text) {
    final iso = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
    if (iso != null) {
      final y = int.parse(iso.group(1)!);
      final m = int.parse(iso.group(2)!);
      final d = int.parse(iso.group(3)!);
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        return DateTime(y, m, d);
      }
    }
    return null;
  }

  static DateTime? _trySlashDateFirst(String text) {
    final m = RegExp(r'(?<![\d-])(\d{1,2})[\./-](\d{1,2})[\./-](\d{2,4})(?!\d)').firstMatch(text);
    if (m == null) return null;
    return _parseSlashMatch(m);
  }

  static DateTime? _parseSlashMatch(RegExpMatch m) {
    final a = int.parse(m.group(1)!);
    final b = int.parse(m.group(2)!);
    var y = int.parse(m.group(3)!);
    if (y < 100) y += 2000;
    int d, mo;
    if (a > 12) {
      d = a;
      mo = b;
    } else if (b > 12) {
      mo = a;
      d = b;
    } else {
      d = a;
      mo = b;
    }
    if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) {
      return DateTime(y, mo, d);
    }
    return null;
  }

  static DateTime? _tryDayMonYearFirst(String text) {
    final dayMon = RegExp(
      r'\b(\d{1,2})\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?,?\s+(\d{4})\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (dayMon != null) return _parseDayMonYearMatch(dayMon);
    final monDay = RegExp(
      r'\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(\d{1,2}),?\s+(\d{4})\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (monDay != null) return _parseMonDayYearMatch(monDay);
    return null;
  }

  static DateTime? _tryMmmYyyyFirst(String text) {
    final m = RegExp(r'\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s*,?\s*(\d{4})\b', caseSensitive: false).firstMatch(text);
    if (m == null) return null;
    return _parseMmmYyyyMatch(m);
  }

  static const _englishMonths = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  static DateTime? _parseMmmYyyyMatch(RegExpMatch m) {
    final mon = _englishMonths[(m.group(1) ?? '').toLowerCase().substring(0, 3)];
    final y = int.parse(m.group(2)!);
    if (mon != null) return DateTime(y, mon, 15);
    return null;
  }

  static DateTime? _parseDayMonYearMatch(RegExpMatch m) {
    final d = int.parse(m.group(1)!);
    final mon = _englishMonths[(m.group(2) ?? '').toLowerCase().substring(0, 3)];
    final y = int.parse(m.group(3)!);
    if (mon != null && d >= 1 && d <= 31) return DateTime(y, mon, d);
    return null;
  }

  static DateTime? _parseMonDayYearMatch(RegExpMatch m) {
    final mon = _englishMonths[(m.group(1) ?? '').toLowerCase().substring(0, 3)];
    final d = int.parse(m.group(2)!);
    final y = int.parse(m.group(3)!);
    if (mon != null && d >= 1 && d <= 31) return DateTime(y, mon, d);
    return null;
  }

  static DateTime? _tryBengaliDateFirst(String text) {
    final m = _bengaliDateRegex().firstMatch(text);
    if (m == null) return null;
    return _parseBengaliMatch(m);
  }

  static RegExp _bengaliDateRegex() {
    return RegExp(r'(\d{1,2})(?:ই|া)?\s*(' + _bengaliMonthMap.keys.join('|') + r')\s*(\d{4})');
  }

  static DateTime? _parseBengaliMatch(RegExpMatch m) {
    final d = int.parse(m.group(1)!);
    final monthName = m.group(2)!;
    final y = int.parse(m.group(3)!);
    final mo = _bengaliMonthMap[monthName];
    if (mo != null && d >= 1 && d <= 31) {
      return DateTime(y, mo, d);
    }
    return null;
  }

  static void _appendParsedValue(List<String> parsedValues, String text, String label, List<RegExp> patterns) {
    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final fullMatch = match.group(0) ?? '';
        final value = match.group(1) ?? '';
        final unit = _extractUnit(fullMatch, text, match.end);
        final refRange = _extractRefRange(text, match.end);
        final buffer = StringBuffer('$label=$value');
        if (unit.isNotEmpty) buffer.write(' $unit');
        if (refRange.isNotEmpty) buffer.write(' (Ref: $refRange)');
        parsedValues.add(buffer.toString());
        return;
      }
    }
  }

  static String _extractUnit(String fullMatch, String text, int matchEnd) {
    final after = text.substring(matchEnd).trimLeft();
    final unitMatch = RegExp(r'^(%|mmol/l|mg/dl|ug/l|ng/ml|uIU/ml|fl|pg|g/dl|cells?/[^,\s]+|mm/h|cells?/\s*\d+\s*\w+|x?10\^?\d+/[uUlL]\w*|k/?u?l|million/[uUlL]|/\s*(mm|cu\s*mm|ul|ul|µl|microl|mcL))', caseSensitive: false).matchAsPrefix(after);
    if (unitMatch != null) return unitMatch.group(0) ?? '';
    return '';
  }

  static String _extractRefRange(String text, int matchEnd) {
    final after = text.substring(matchEnd).trimLeft();
    final patterns = [
      RegExp(r'^\(\s*ref\s*:?\s*([^\)]+)\)', caseSensitive: false),
      RegExp(r'^\(\s*([\d\s<>\-.,/a-zA-Z%]+)\)'),
      RegExp(r'^\[\s*([^\]]+)\]'),
      RegExp(r'^ref\s*:?\s*([\d\s<>\-.,/a-zA-Z%]+)', caseSensitive: false),
    ];
    for (final p in patterns) {
      final m = p.matchAsPrefix(after);
      if (m != null) {
        final raw = (m.groupCount >= 1 ? (m.group(1) ?? m.group(0)!) : m.group(0)!).trim();
        return raw.replaceAll(RegExp(r'^ref\s*:?\s*', caseSensitive: false), '').trim();
      }
    }
    return '';
  }

  static String? _detectReportType(String textLower) {
    if (textLower.contains('cbc') && textLower.contains('esr')) return 'CBC with ESR';
    if (textLower.contains('cbc')) return 'CBC';
    if (textLower.contains('tsh') || textLower.contains('thyroid') || textLower.contains('থাইরয়েড')) return 'TSH';
    if (textLower.contains('ferritin')) return 'Ferritin';
    if (textLower.contains('vitamin d') || textLower.contains('vit d') || textLower.contains('ভিটামিন ডি')) return 'Vitamin D';
    if (textLower.contains('creatinine') || textLower.contains('renal') || textLower.contains('ক্রিয়েটিনিন')) return 'Creatinine';
    return null;
  }

  static const _bengaliMonthMap = <String, int>{
    'বৈশাখ': 4, 'জ্যৈষ্ঠ': 5, 'আষাঢ়': 6, 'শ্রাবণ': 7, 'ভাদ্র': 8,
    'আশ্বিন': 9, 'কার্তিক': 10, 'অগ্রহায়ণ': 11, 'পৌষ': 12, 'মাঘ': 1,
    'ফাল্গুন': 2, 'চৈত্র': 3,
    'সেপ্টেম্বর': 9, 'অক্টোবর': 10, 'নভেম্বর': 11, 'ডিসেম্বর': 12,
    'জানুয়ারি': 1, 'ফেব্রুয়ারি': 2, 'মার্চ': 3, 'এপ্রিল': 4,
    'মে': 5, 'জুন': 6, 'জুলাই': 7, 'আগস্ট': 8,
  };

  static String? _parsePatientId(String text) {
    final patterns = [
      RegExp(r'(?:patient\s*id|pid|reg(?:istration)?\s*no(?:\.)?|id)\s*:\s*([^\n\r,;]+)', caseSensitive: false),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(text);
      if (m != null) {
        final val = m.group(1)?.trim();
        if (val != null && val.isNotEmpty) return val;
      }
    }
    return null;
  }

  static String? _parsePatientName(String text) {
    final patterns = [
      RegExp(r'(?:patient\s*)?name\s*:\s*([^\n\r,;]+)', caseSensitive: false),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(text);
      if (m != null) {
        final val = m.group(1)?.trim();
        if (val != null && val.isNotEmpty) return val;
      }
    }
    return null;
  }

  static double? _firstMatchDouble(String text, List<RegExp> patterns) {
    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        return double.tryParse(match.group(1)!);
      }
    }
    return null;
  }

  static String _isoDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static int _fnv1a32(String input) {
    const offset = 2166136261;
    const prime = 16777619;
    const mask = 0xFFFFFFFF;
    var hash = offset;
    for (final ch in input.codeUnits) {
      hash ^= ch;
      hash = (hash * prime) & mask;
    }
    return hash;
  }

  static String _fnv1a32Hex(String input) {
    final h = _fnv1a32(input);
    return h.toUnsigned(32).toRadixString(16).padLeft(8, '0');
  }
}
