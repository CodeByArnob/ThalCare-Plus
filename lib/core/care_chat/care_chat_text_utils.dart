import '../utils/time_format.dart';

const _banglaDigits = '০১২৩৪৫৬৭৮৯';

String careChatNormalizeText(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final char = String.fromCharCode(rune);
    final idx = _banglaDigits.indexOf(char);
    if (idx >= 0) {
      buffer.write(idx);
    } else {
      buffer.write(char);
    }
  }
  return buffer
      .toString()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
}

String careChatAsciiDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final char = String.fromCharCode(rune);
    final idx = _banglaDigits.indexOf(char);
    if (idx >= 0) {
      buffer.write(idx);
    } else {
      buffer.write(char);
    }
  }
  return buffer.toString();
}

const careChatWeekdayAliases = <String, int>{
  'monday': DateTime.monday,
  'mon': DateTime.monday,
  'mondoy': DateTime.monday,
  'mondey': DateTime.monday,
  'tuesday': DateTime.tuesday,
  'tue': DateTime.tuesday,
  'tues': DateTime.tuesday,
  'tusday': DateTime.tuesday,
  'wednesday': DateTime.wednesday,
  'wed': DateTime.wednesday,
  'weds': DateTime.wednesday,
  'wendsday': DateTime.wednesday,
  'thursday': DateTime.thursday,
  'thu': DateTime.thursday,
  'thur': DateTime.thursday,
  'thrusday': DateTime.thursday,
  'friday': DateTime.friday,
  'fri': DateTime.friday,
  'fridy': DateTime.friday,
  'saturday': DateTime.saturday,
  'sat': DateTime.saturday,
  'saterday': DateTime.saturday,
  'sunday': DateTime.sunday,
  'sun': DateTime.sunday,
  'sundayy': DateTime.sunday,
  'sombar': DateTime.monday,
  'sombār': DateTime.monday,
  'som': DateTime.monday,
  'somobar': DateTime.monday,
  'somwar': DateTime.monday,
  'somvar': DateTime.monday,
  'shombar': DateTime.monday,
  'shom': DateTime.monday,
  'shomobar': DateTime.monday,
  'shomwar': DateTime.monday,
  'shomvar': DateTime.monday,
  'shombār': DateTime.monday,
  'mangalbar': DateTime.tuesday,
  'mangal': DateTime.tuesday,
  'mongol': DateTime.tuesday,
  'mongolbar': DateTime.tuesday,
  'mangolbar': DateTime.tuesday,
  'manglobar': DateTime.tuesday,
  'mongolobar': DateTime.tuesday,
  'mangalobar': DateTime.tuesday,
  'mongolwar': DateTime.tuesday,
  'mangol': DateTime.tuesday,
  'budhbar': DateTime.wednesday,
  'budh': DateTime.wednesday,
  'bud': DateTime.wednesday,
  'budobar': DateTime.wednesday,
  'budhobar': DateTime.wednesday,
  'budwar': DateTime.wednesday,
  'budhwar': DateTime.wednesday,
  'brihoshpati': DateTime.thursday,
  'brihospoti': DateTime.thursday,
  'brishaspoti': DateTime.thursday,
  'brihaspati': DateTime.thursday,
  'brishpoti': DateTime.thursday,
  'brisspoti': DateTime.thursday,
  'brihospotibar': DateTime.thursday,
  'brihoshpotibar': DateTime.thursday,
  'brishaspotibar': DateTime.thursday,
  'brihaspotibar': DateTime.thursday,
  'brihospati': DateTime.thursday,
  'shukrobar': DateTime.friday,
  'shukro': DateTime.friday,
  'sukrobar': DateTime.friday,
  'sukro': DateTime.friday,
  'shukrabar': DateTime.friday,
  'shukobar': DateTime.friday,
  'shukrôbar': DateTime.friday,
  'shukra': DateTime.friday,
  'shonibar': DateTime.saturday,
  'shonibār': DateTime.saturday,
  'shanibar': DateTime.saturday,
  'shani': DateTime.saturday,
  'shoni': DateTime.saturday,
  'shaniwar': DateTime.saturday,
  'shanwar': DateTime.saturday,
  'sanibar': DateTime.saturday,
  'shoniwar': DateTime.saturday,
  'robibar': DateTime.sunday,
  'robi': DateTime.sunday,
  'rabibar': DateTime.sunday,
  'rabi': DateTime.sunday,
  'robiwar': DateTime.sunday,
  'rabiwar': DateTime.sunday,
  'robobar': DateTime.sunday,
  'সোমবার': DateTime.monday,
  'মঙ্গলবার': DateTime.tuesday,
  'বুধবার': DateTime.wednesday,
  'বৃহস্পতিবার': DateTime.thursday,
  'শুক্রবার': DateTime.friday,
  'শনিবার': DateTime.saturday,
  'রবিবার': DateTime.sunday,
  'সোম': DateTime.monday,
  'মঙ্গল': DateTime.tuesday,
  'বুধ': DateTime.wednesday,
  'বৃহস্পতি': DateTime.thursday,
  'শুক্র': DateTime.friday,
  'শনি': DateTime.saturday,
  'রবি': DateTime.sunday,
};

List<int> careChatParseWeekdays(String text) {
  final normalized = careChatNormalizeText(text);
  final found = <int>{};
  for (final entry in careChatWeekdayAliases.entries) {
    if (normalized.contains(entry.key)) {
      found.add(entry.value);
    }
  }
  final sorted = found.toList()..sort();
  return sorted;
}

String? careChatParseBanglaTimePhrase(String text) {
  final times = careChatParseAllTimes(text);
  return times.isEmpty ? null : times.first;
}

List<String> careChatParseAllTimes(String text) {
  final ascii = careChatAsciiDigits(text);
  final results = <String>{};

  void add(int hour, int minute) {
    if (hour < 0 || hour > 23) return;
    if (minute < 0 || minute > 59) minute = 0;
    final t = canonicalTime(
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
    );
    if (t.isNotEmpty) results.add(t);
  }

  final patterns = <_TimePattern>[
    _TimePattern(
      RegExp(
        r'(?:রাত|রাতে|rat|raat|raate|raatri|rātrī|night)\s*(\d{1,2})(?:\s*[:.]?\s*(\d{2}))?\s*(?:ট[াা]?য়?|টায়|ta|baje|বাজে)?',
        caseSensitive: false,
      ),
      (h, m) {
        var hour = h;
        if (hour >= 1 && hour <= 11) hour += 12;
        if (hour == 12) hour = 0;
        return (hour, m);
      },
    ),
    _TimePattern(
      RegExp(
        r'(?:সকাল|সকালে|shokal|shokāl|sokal|shokal|subah|śubāḥ|morning)\s*(\d{1,2})(?:\s*[:.]?\s*(\d{2}))?\s*(?:ট[াা]?য়?|টায়|ta|baje|বাজে)?',
        caseSensitive: false,
      ),
      (h, m) {
        var hour = h;
        if (hour == 12) hour = 0;
        return (hour, m);
      },
    ),
    _TimePattern(
      RegExp(
        r'(?:দুপুর|দুপুরে|dupur|dúpūr|dopur|duropur|noon|lunch)\s*(\d{1,2})(?:\s*[:.]?\s*(\d{2}))?\s*(?:ট[াা]?য়?|টায়|ta|baje|বাজে)?',
        caseSensitive: false,
      ),
      (h, m) {
        var hour = h;
        if (hour >= 1 && hour <= 11) hour += 12;
        if (hour == 12) hour = 12;
        return (hour, m);
      },
    ),
    _TimePattern(
      RegExp(
        r'(?:বিকাল|বিকেল|বিকেলে|bikal|bikāl|bikel|bihal|afternoon)\s*(\d{1,2})(?:\s*[:.]?\s*(\d{2}))?\s*(?:ট[াা]?য়?|টায়|ta|baje|বাজে)?',
        caseSensitive: false,
      ),
      (h, m) {
        var hour = h;
        if (hour >= 1 && hour <= 11) hour += 12;
        if (hour == 12) hour = 12;
        return (hour, m);
      },
    ),
    _TimePattern(
      RegExp(
        r'(?:সন্ধ্যা|সন্ধ্যায়|sandhya|sondhya|shondha|sondha|sondhyā|śandhyā|evening|dusk)\s*(\d{1,2})(?:\s*[:.]?\s*(\d{2}))?\s*(?:ট[াা]?য়?|টায়|ta|baje|বাজে)?',
        caseSensitive: false,
      ),
      (h, m) {
        var hour = h;
        if (hour >= 1 && hour <= 11) hour += 12;
        if (hour == 12) hour = 12;
        return (hour, m);
      },
    ),
    _TimePattern(
      RegExp(
        r'(\d{1,2})(?::(\d{2}))?\s*(?:pm|p\.m\.|p\.m)',
        caseSensitive: false,
      ),
      (h, m) {
        var hour = h;
        if (hour != 12) hour += 12;
        return (hour, m);
      },
    ),
    _TimePattern(
      RegExp(
        r'(\d{1,2})(?::(\d{2}))?\s*(?:am|a\.m\.|a\.m)',
        caseSensitive: false,
      ),
      (h, m) {
        var hour = h;
        if (hour == 12) hour = 0;
        return (hour, m);
      },
    ),
  ];

  // Period-word times ("রাত ৯:৩০") claim the digits they already consumed so
  // the bare am/pm and hh:mm passes cannot re-read them as a second, wrong
  // time — which would otherwise look like an extra dose per day.
  final claimed = <(int, int)>[];
  for (final p in patterns) {
    for (final m in p.regex.allMatches(ascii)) {
      final startsAtDigit = RegExp(r'^\d').hasMatch(ascii.substring(m.start));
      if (!startsAtDigit) {
        claimed.add((m.start, m.end));
      } else if (claimed.any((r) => m.start >= r.$1 && m.start < r.$2)) {
        continue;
      }
      final h = int.parse(m.group(1)!);
      final mm = int.tryParse(m.group(2) ?? '') ?? 0;
      final (hour, minute) = p.transform(h, mm);
      add(hour, minute);
    }
  }

  final hhmmMatches = RegExp(r'\b(\d{1,2}):(\d{2})\b').allMatches(ascii);
  for (final m in hhmmMatches) {
    if (claimed.any((r) => m.start >= r.$1 && m.start < r.$2)) continue;
    final hour = int.parse(m.group(1)!);
    final minute = int.parse(m.group(2)!);
    if (hour >= 0 && hour <= 23) add(hour, minute);
  }

  final out = results.toList()..sort();
  return out;
}

/// Parses bare clock times such as "8 baje", "৮টা" or "৮টায়" — times written
/// without a morning/evening qualifier. The AM/PM part is deliberately NOT
/// inferred: callers must ask the user to clarify সকাল/রাত (morning/evening)
/// instead of silently guessing when the reminder fires.
List<String> careChatParseBareClockTimes(String text) {
  final ascii = careChatAsciiDigits(text);
  final re = RegExp(
    r'(?:^|[\s,])(\d{1,2})(?::(\d{2}))?\s*(?:টায়|টা|baje|বাজে)(?![A-Za-z\u0980-\u09FF])',
    caseSensitive: false,
  );
  final results = <String>{};
  for (final m in re.allMatches(ascii)) {
    final hour = int.parse(m.group(1)!);
    if (hour < 1 || hour > 12) continue;
    final minute = int.tryParse(m.group(2) ?? '') ?? 0;
    if (minute < 0 || minute > 59) continue;
    // "৫টা ওষুধ" is a count of tablets, not a time of day.
    final after = ascii.substring(m.end);
    if (RegExp(r'^\s+(?:ওষুধ|ওশুধ|medicine|ট্যাবলেট|tablet|ক্যাপসুল|capsule)').hasMatch(after)) {
      continue;
    }
    final t = canonicalTime(
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
    );
    if (t.isNotEmpty) results.add(t);
  }
  final out = results.toList()..sort();
  return out;
}

typedef _TimeTransform = (int, int) Function(int hour, int minute);

class _TimePattern {
  final RegExp regex;
  final _TimeTransform transform;
  const _TimePattern(this.regex, this.transform);
}

class CareChatFrequencyResult {
  const CareChatFrequencyResult({
    required this.frequency,
    this.times = const [],
    this.weeklyDays = const [],
    this.isExplicit = false,
  });

  final String frequency;
  final List<String> times;
  final List<int> weeklyDays;
  final bool isExplicit;

  bool get hasFrequencyOverride =>
      frequency == 'Once daily' ||
      frequency == 'Twice daily' ||
      frequency == 'Three times daily' ||
      frequency == 'Four times daily' ||
      frequency == 'Weekly' ||
      frequency == 'Custom Weekly' ||
      frequency == 'As needed';
}

CareChatFrequencyResult careChatParseFrequency(String text) {
  final n = careChatNormalizeText(text);

  final dailyPatterns = <_FreqRule>[
    _FreqRule(
      RegExp(r'(?:once daily|\bod\b|\bo\.d\b|1\s*\+\s*0\s*\+\s*0|din e ekbar|dine ekbar|দিনে একবার|everyday once|daily once|per day 1|1 time)\b'),
      'Once daily',
      ['09:00'],
    ),
    _FreqRule(
      RegExp(r'(?:twice daily|\bbd\b|\bb\.d\b|\bbid\b|\bb\.i\.d\b|1\s*\+\s*0\s*\+\s*1\b|din e duibar|dine duibar|দিনে দুইবার|everyday twice|daily twice|per day 2|2 times|1\+1\b|1 \+ 1\b)\b'),
      'Twice daily',
      ['09:00', '21:00'],
    ),
    _FreqRule(
      RegExp(r'(?:three times daily|\btds\b|\bt\.d\.s\b|\btid\b|\bt\.i\.d\b|1\s*\+\s*1\s*\+\s*1\b|din e tinbar|dine tinbar|দিনে তিনবার|daily thrice|per day 3|3 times|\bq8h\b)\b'),
      'Three times daily',
      ['09:00', '14:00', '21:00'],
    ),
    _FreqRule(
      RegExp(r'(?:four times daily|\bqds\b|\bq\.d\.s\b|\bqid\b|\bq\.i\.d\b|1\s*\+\s*1\s*\+\s*1\s*\+\s*1\b|din e carbar|dine charbar|দিনে চারবার|per day 4|4 times|\bq6h\b)\b'),
      'Four times daily',
      ['09:00', '13:00', '17:00', '21:00'],
    ),
    _FreqRule(
      RegExp(r'(?:weekly once|weekly 1|\bweekly\b|soptah e ekbar|সপ্তাহে একবার|সপ্তাহে 1 দিন|soptah e 1 din)\b'),
      'Weekly',
      ['09:00'],
    ),
    _FreqRule(
      RegExp(r'(?:as needed|\bprn\b|\bp\.r\.n\b|pro re nata|jarur lage|when needed|on demand)\b'),
      'As needed',
      ['21:00'],
    ),
  ];

  for (final rule in dailyPatterns) {
    if (rule.regex.hasMatch(n)) {
      return CareChatFrequencyResult(
        frequency: rule.frequency,
        times: rule.times,
        isExplicit: true,
      );
    }
  }

  final weekdays = careChatParseWeekdays(text);
  if (weekdays.isNotEmpty) {
    return CareChatFrequencyResult(
      frequency: 'Custom Weekly',
      weeklyDays: weekdays,
      isExplicit: true,
    );
  }

  if (RegExp(r'(?:daily|everyday|প্রতিদিন|protidin|potidin|বিরতি ছাড়া)\b').hasMatch(n)) {
    return const CareChatFrequencyResult(
      frequency: 'Once daily',
      times: ['09:00'],
      isExplicit: true,
    );
  }

  return const CareChatFrequencyResult(frequency: 'Once daily');
}

class _FreqRule {
  final RegExp regex;
  final String frequency;
  final List<String> times;
  const _FreqRule(this.regex, this.frequency, this.times);
}

(String?, String?) careChatExtractMedicineNameDosage(String raw) {
  final trimmed = raw.trim();
  final patterns = <_NameDosePattern>[
    _NameDosePattern(
      nameRegex: RegExp(r'medicine\s*name\s*[:=]\s*([^,;\n\r।]{1,60}?)(?:\s*[,;\n\r।]|$)', caseSensitive: false),
      doseRegex: RegExp(r'(?:dosage|dose|strength|doseage|মাত্রা)\s*[:=]\s*([^,;\n\r।]{1,40}?)(?:\s*[,;\n\r।]|$)', caseSensitive: false),
    ),
    _NameDosePattern(
      nameRegex: RegExp(r'name\s*[:=]\s*([^,;\n\r।]{1,60}?)(?:\s*[,;\n\r।]|$)', caseSensitive: false),
      doseRegex: RegExp(r'(?:dosage|dose|strength|doseage|মাত্রা)\s*[:=]\s*([^,;\n\r।]{1,40}?)(?:\s*[,;\n\r।]|$)', caseSensitive: false),
    ),
    _NameDosePattern(
      nameRegex: RegExp(r'ওষুধের\s*নাম\s*[:=]?\s*([^,;\n\r।]{1,60}?)(?:\s*[,;\n\r।]|$)'),
      doseRegex: RegExp(r'(?:মাত্রা|dose)\s*[:=]?\s*([^,;\n\r।]{1,40}?)(?:\s*[,;\n\r।]|$)'),
    ),
  ];

  for (final p in patterns) {
    final nm = p.nameRegex.firstMatch(trimmed);
    if (nm == null) continue;
    var name = nm.group(1)!.trim();
    String? dosage;
    final dm = p.doseRegex.firstMatch(trimmed);
    if (dm != null) {
      dosage = dm.group(1)!.trim();
    }
    // A labelled name can swallow the strength ("name: Hydrea 500 mg").
    final split = _splitNameStrength(name);
    if (split != null) {
      dosage ??= split.dose;
      name = split.name;
    }
    dosage ??= _splitNameStrength(trimmed)?.dose;
    final cleaned = _cleanMedicineName(name);
    return (cleaned.isEmpty ? null : cleaned, dosage);
  }

  final split = _splitNameStrength(trimmed);
  if (split == null) return (null, null);
  final cleaned = _cleanMedicineName(split.name);
  return (cleaned.isEmpty ? null : cleaned, split.dose);
}

/// Splits the first strength-shaped number ("500", "500 mg", "৫ মি.গ্রা") out
/// of [text] so everything typed before it becomes the medicine name.
/// Clock times ("8 pm", "৮টা") and date fragments ("2026-09-27") are skipped
/// so they are never mistaken for a strength.
({String name, String dose})? _splitNameStrength(String text) {
  final boundary = RegExp(
    r'(?:^|\s)([0-9\u09E6-\u09EF]+(?:[.][0-9\u09E6-\u09EF]+)?'
    r'(?:\s*(?:mg|mcg|ml|iu|tablet|tab|capsule|caps|g|মিলিগ্রাম|মিগ্রাম|মিঃগ্রাঃ|মিগ্রা|মি\s*\.?\s*গ্রা|গ্রাম|গ্রা|মিলি)'
    r'(?![A-Za-z\u0980-\u09FF]))?)',
    caseSensitive: false,
  );
  final clock = RegExp(
    r'^\s*(?:am|pm|p\.?m\.?|a\.?m\.?|টা|টায়|baje|বাজে)',
    caseSensitive: false,
  );
  final dateFragment = RegExp(r'^[-/]\d');
  for (final m in boundary.allMatches(text)) {
    final after = text.substring(m.end);
    if (clock.hasMatch(after)) continue;
    if (dateFragment.hasMatch(after)) continue;
    final dose = m.group(1)!.trim();
    if (dose.isEmpty) continue;
    return (name: text.substring(0, m.start).trim(), dose: careChatAsciiDigits(dose));
  }
  return null;
}

/// Command-style filler that must never end up inside a saved medicine name:
/// frequency words, weekday names, clock times, period words and chat
/// phrasing like "ওষুধ যোগ করো". Only whole leading/trailing tokens are
/// removed, so names such as "Folic Acid" or "Deferoxamine" stay untouched.
const _nameFiller = r'once daily|twice daily|three times daily|four times daily'
    r'|once|twice|daily|every\s*day|everyday|per\s*day|weekly|as\s*needed|prn'
    r'|reminders?|remind|schedule|morning|midday|night|noon|afternoon|evening'
    r'|medicine|tablet|capsule|injection|syrup|syp|inj|tab|caps|new|add'
    r'|dose|dosage|doseage|strength|take|the|and|at|for'
    r'|monday|tuesday|wednesday|thursday|friday|saturday|sunday'
    r'|mon|tue|wed|thu|fri|sat|sun'
    r'|ওষুধের|ওষুধ|ওশুধ|নতুন|দিনে|প্রতিদিন|প্রতি|একবার|দুইবার|তিনবার|চারবার'
    r'|সপ্তাহে|সকাল|দুপুর|বিকাল|সন্ধ্যা|রাত|খেতে|খাবার|খাওয়ার'
    r'|ট্যাবলেট|ক্যাপসুল|রিমাইন্ডার|সময়';

String _cleanMedicineName(String raw) {
  var name = raw.trim();
  if (name.isEmpty) return name;
  final lead = RegExp(r'^(?:' + _nameFiller + r')[\s,:=]+', caseSensitive: false);
  final trail = RegExp(r'[\s,:=]+(?:' + _nameFiller + r')$', caseSensitive: false);
  final trailNumber = RegExp(
    r'[\s,]+[\d\u09E6-\u09EF]{1,2}(?::[\d\u09E6-\u09EF]{2})?'
    r'(?:\s*(?:am|pm|p\.?m\.?|a\.?m\.?|টায়|টা|baje|বাজে))?$',
    caseSensitive: false,
  );
  for (var i = 0; i < 6; i++) {
    var next = name.replaceFirst(lead, '').replaceFirst(trail, '');
    next = next.replaceFirst(trailNumber, '').trim();
    if (next == name) break;
    name = next;
  }
  // A name that is nothing but filler ("রাত", "daily") is not a medicine name.
  if (RegExp(r'^(?:' + _nameFiller + r')$', caseSensitive: false).hasMatch(name)) {
    return '';
  }
  return name;
}

class _NameDosePattern {
  final RegExp nameRegex;
  final RegExp doseRegex;
  const _NameDosePattern({required this.nameRegex, required this.doseRegex});
}

String careChatWeekdayLabel(int weekday) =>
    weekdayName(weekday, short: false);
