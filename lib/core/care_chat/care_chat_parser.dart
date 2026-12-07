import '../../shared/models/app_models.dart';
import 'care_chat_lab_extractor.dart';
import 'care_chat_models.dart';
import 'care_chat_reference.dart';
import 'care_chat_text_utils.dart';

class CareChatParser {
  CareChatParsedIntent parse(
    String input, {
    List<Medicine> medicines = const [],
  }) {
    final raw = input.trim();
    if (raw.isEmpty) {
      return const CareChatParsedIntent(
        kind: CareChatIntentKind.clarify,
        missingFields: ['message'],
        rawText: '',
      );
    }
    final n = careChatNormalizeText(raw);

    if (_isMedicalAdviceRequest(n)) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.outOfScopeMedicalAdvice,
        rawText: raw,
      );
    }

    final quick = _matchQuickAction(n);
    if (quick != null) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.quickAction,
        quickActionId: quick,
        rawText: raw,
      );
    }

    // Read-only report-date questions may contain a test name and a number.
    // Detect them before the report-entry branch so they never make a draft.
    if (_isReportDateQuery(n)) {
      return _reportDateQuery(raw, n);
    }

    if (_containsAny(n, ['আজকের সব ওষুধ', 'all medicines', 'সব ওষুধের'])) {
      final missing = <String>[];
      var allHaveTimes = true;
      for (final med in medicines) {
        if (med.times.isEmpty && med.weeklySchedule.isEmpty) {
          allHaveTimes = false;
          missing.add('${med.name} ${med.dosage}: missing reminder time');
        }
      }
      return CareChatParsedIntent(
        kind: CareChatIntentKind.addMedicine,
        missingFields: missing,
        medicineName: '__batch_all_medicines__',
        notes: allHaveTimes
            ? 'All ${medicines.length} medicines already have reminders. Activate all'
            : null,
        rawText: raw,
      );
    }

    if (_containsAny(n, [
      'add medicine',
      'medicine add',
      'নতুন ওষুধ',
      'medicine ta add',
      'reminder add',
      'reminder set',
      'যোগ করো',
      'jog koro',
      'সেট করো',
      'set koro',
      'সেট কর',
      'reminder deo',
      'reminder dao',
      'reminder add koro',
      'reminder set koro',
      'new medicine',
      'medicine create',
      'medicine save',
      'ওষুধ যোগ',
      'ওষুধ সেট',
      'রিমাইন্ডার',
      'add koro',
      'add করো',
      'schedule koro',
      'schedule করো',
      'routine banao',
      'রুটিন বানাও',
      'reminder দাও',
    ])) {
      return _parseAddMedicine(raw, n, medicines: medicines);
    }

    if (_containsAny(n, [
      'reminder',
      'খেতে হবে',
      'remind',
      'সময়',
      'schedule',
      'দাও',
      'dao',
      'করো',
      'koro',
    ])) {
      final add = _parseAddMedicine(raw, n, medicines: medicines);
      if (add.kind == CareChatIntentKind.addMedicine) return add;
    }

    if (_containsAny(n, [
      'delete medicine',
      'remove medicine',
      'medicine delete',
      'medicine remove',
      'ওষুধ মুছে দাও',
      'ওশুধ মুছে দাও',
      'oshudh muchhe dao',
      'oshudh muchhe deo',
      'মুছে ফেলো',
      'muccho',
      'muchhe dao',
      'muchhe deo',
      'delete',
      'remove oshudh',
      'remove medicine',
      'মুছে দাও',
    ])) {
      return _parseRemoveMedicine(raw, n, medicines);
    }
    if (_containsAny(n, [
      'disable',
      'বন্ধ',
      'bandho',
      'stop medicine',
      'off koro',
      'off korun',
      'বন্ধ করো',
      'bandh koro',
      'medicine off',
      'reminder off',
    ])) {
      return _parseMedicineTarget(
        raw,
        n,
        medicines,
        CareChatIntentKind.disableMedicine,
      );
    }
    if (_containsAny(n, [
      'enable',
      'চালু',
      'chalu',
      'on koro',
      'start medicine',
      'medicine on',
      'reminder on',
      'চালু করো',
      'chalu koro',
      'on korun',
    ])) {
      return _parseMedicineTarget(
        raw,
        n,
        medicines,
        CareChatIntentKind.enableMedicine,
      );
    }
    if (_containsAny(n, [
      'snooze',
      'স্নুজ',
      'snooze koro',
      'snooze করো',
      'snooze deo',
      'later reminder',
      '10 min snooze',
      '30 min snooze',
      'snooze 10',
      'snooze 30',
      'snooze 60',
    ])) {
      return _parseDoseSnooze(raw, n, medicines);
    }
    if (_containsAny(n, [
      'skip',
      'skipped',
      'skip koro',
      'skip করো',
      'বাদ দিয়েছি',
      'bad diyechi',
      'na khai',
      'না খাই',
      'na khaichi',
      'না খাইছি',
      'missed',
      'miss korechi',
      'মিস করেছি',
      'miss korsi',
      'missed dose',
      'miss today',
      'dose skipped',
      'skip today',
      'skip করলাম',
      'bad dilam',
      'বাদ দিলাম',
    ])) {
      return _parseDoseSkipped(raw, n, medicines);
    }
    if (_containsAny(n, [
      'taken',
      'mark taken',
      'dose taken',
      'খেয়ে',
      'niyechi',
      'খেয়েছি',
      'kheyecchi',
      'নিয়েছি',
      'nilam',
      'নিলাম',
      'completed',
      'কমপ্লিট',
    ])) {
      return _parseDoseTaken(raw, n, medicines);
    }
    if (_containsAny(n, [
          'সময়',
          'time',
          'change time',
          'update time',
          'new time',
          'সময় পরিবর্তন',
          'somoy poriborton',
          'সময় সেট',
          'somoy set',
          'সময় বদল',
          'somoy bodol',
          'এর সময়',
          '-র সময়',
          'schedule change',
          'সময় পরিবর্তন করো',
        ]) &&
        _containsAny(n, [
          'থেকে',
          'from',
          'to',
          'করো',
          'koro',
          'কর',
          'করে',
          'দাও',
          'dao',
          'পরিবর্তন',
          'poriborton',
          'বদলে',
          'bodle',
          'set',
          'সেট',
        ])) {
      return _parseTimeUpdate(raw, n, medicines);
    }
    if ((n.contains('এর সময়') || n.contains('-র সময়')) &&
        _findMedicine(raw, medicines) != null &&
        (careChatParseAllTimes(raw).isNotEmpty ||
            careChatParseBanglaTimePhrase(raw) != null)) {
      return _parseTimeUpdate(raw, n, medicines);
    }
    if (_containsAny(n, [
          'reminder বাদ',
          'remove reminder',
          'bad dao',
          'বাদ দাও',
          'reminder bad',
          'remove day',
          'weekday remove',
          'সপ্তাহ বাদ',
          'soptah bad',
          'দিন বাদ',
          'din bad',
        ]) &&
        careChatParseWeekdays(raw).length == 1) {
      return _parseRemoveWeekday(raw, n, medicines);
    }

    final weekdayAdd =
        _containsAny(n, ['reminder', 'add', 'যোগ', 'jog', 'সেট', 'set']) &&
        careChatParseWeekdays(raw).isNotEmpty;
    if (weekdayAdd) {
      final add = _parseAddMedicine(raw, n, medicines: medicines);
      if (add.kind == CareChatIntentKind.addMedicine &&
          add.medicineId != null) {
        return add;
      }
    }

    if (_containsAny(n, ['lab', 'hb', 'ferritin', 'ল্যাব', 'রিপোর্ট']) &&
        RegExp(r'\d').hasMatch(n)) {
      final draft = CareChatLabExtractor.extractFromText(raw);
      if (draft.hemoglobin != null) {
        return CareChatParsedIntent(
          kind: CareChatIntentKind.addLabFromText,
          labDraft: draft,
          rawText: raw,
        );
      }
      return CareChatParsedIntent(
        kind: CareChatIntentKind.clarify,
        missingFields: ['Hb value'],
        rawText: raw,
      );
    }

    if (_containsAny(n, [
      'last transfusion',
      'শেষ রক্ত',
      'শেষ transfusion',
      'last blood',
    ])) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryLastTransfusion,
        rawText: raw,
      );
    }
    if (_containsAny(n, [
      'next transfusion',
      'পরের transfusion',
      'porer transfusion',
      'পরের রক্ত',
      'next blood',
    ])) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryNextTransfusion,
        rawText: raw,
      );
    }
    if (_containsAny(n, [
      'আজ কয়টা medicine',
      'today how many medicine',
      'medicine count today',
    ])) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryTodayMedicineCount,
        rawText: raw,
      );
    }
    if (_containsAny(n, [
      'আজ কোন ওষুধ',
      'today medicine',
      'todays medicine',
      'today medicines',
      'আজ কি medicine',
      'আজকের ওষুধ',
      'আজকের ওশুধ',
      'আজকের medicine',
    ])) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryTodayMedicines,
        rawText: raw,
      );
    }
    if (_containsAny(n, [
      'reports when',
      'report when',
      'report dates',
      'report date',
      'reports dates',
      'রিপোর্ট কবে',
      'report kab',
      'lab dates',
      'lab report dates',
      'when reports',
      'last report',
      'last reports',
      'শেষ রিপোর্ট',
      'sarbesh report',
      'report tarikh',
      'report date koto',
      'report date kobe',
      'হিমোগ্লোবিন রিপোর্ট কবে',
      'hemoglobin report date',
      'hb report date',
      'ferritin report date',
      'ফেরিটিন রিপোর্ট কবে',
    ])) {
      final countMatch = RegExp(r'(?:last|শেষ|সর্বশেষ)\s*(\d+)').firstMatch(n);
      final count = countMatch == null
          ? 3
          : int.tryParse(countMatch.group(1)!) ?? 3;
      String? reportType;
      if (_containsAny(n, ['ferritin', 'ফেরিটিন'])) {
        reportType = 'ferritin';
      } else if (_containsAny(n, ['hb', 'hemoglobin', 'হিমোগ্লোবিন'])) {
        reportType = 'hb';
      }
      return CareChatParsedIntent(
        kind: reportType != null
            ? CareChatIntentKind.queryLastReportByType
            : CareChatIntentKind.queryReportDates,
        hbCount: count.clamp(1, 20),
        reportType: reportType,
        rawText: raw,
      );
    }
    if (_containsAny(n, ['ferritin', 'ফেরিটিন'])) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryLatestFerritin,
        rawText: raw,
      );
    }
    if (_containsAny(n, ['hb', 'hemoglobin', 'হিমোগ্লোবিন'])) {
      final countMatch = RegExp(r'(?:last|শেষ)\s*(\d+)').firstMatch(n);
      final count = countMatch == null
          ? 3
          : int.tryParse(countMatch.group(1)!) ?? 3;
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryLatestHb,
        hbCount: count.clamp(1, 20),
        rawText: raw,
      );
    }
    if (_containsAny(n, [
      'dose বাকি',
      'pending dose',
      'remaining dose',
      'baki dose',
    ])) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryPendingDoses,
        rawText: raw,
      );
    }
    if (_containsAny(n, [
      'blood group',
      'blood type',
      'রক্তের গ্রুপ',
      'blood g',
    ])) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryBloodGroup,
        rawText: raw,
      );
    }
    if (_containsAny(n, [
      'adherence',
      'compliance',
      'অনুগত',
      'medicine taken percent',
    ])) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryAdherence,
        rawText: raw,
      );
    }
    if (_containsAny(n, [
      'this week',
      'weekly schedule',
      'সপ্তাহে',
      'week medicine',
    ])) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryWeeklyMedicineSchedule,
        rawText: raw,
      );
    }

    final ref = CareChatReference.topic(n);
    if (ref != null) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.queryReferenceInfo,
        referenceTopic: ref,
        rawText: raw,
      );
    }

    // Fallback: a complete medicine command without a keyword such as
    // "reminder" (for example "Hydrea 500 mg daily 8 pm"). Every stored-data
    // query above already had its chance, so nothing can be hijacked here.
    if (_looksLikeMedicineCommand(raw, n) ||
        (RegExp(r'\badd\b').hasMatch(n) &&
            _findMedicinesAll(raw, medicines).isNotEmpty) ||
        (_findMedicine(raw, medicines) != null && RegExp(r'\d').hasMatch(n))) {
      return _parseAddMedicine(raw, n, medicines: medicines);
    }

    return CareChatParsedIntent(kind: CareChatIntentKind.unknown, rawText: raw);
  }

  bool _isReportDateQuery(String n) =>
      _containsAny(n, ['report', 'reports', 'রিপোর্ট', 'lab']) &&
      _containsAny(n, [
        'when',
        'date',
        'dates',
        'last',
        'latest',
        'কবে',
        'তারিখ',
        'শেষ',
        'সর্বশেষ',
      ]);

  CareChatParsedIntent _reportDateQuery(String raw, String n) {
    final countMatch = RegExp(r'(?:last|শেষ|সর্বশেষ)\s*(\d+)').firstMatch(n);
    final count = countMatch == null
        ? 3
        : int.tryParse(countMatch.group(1)!) ?? 3;
    final reportType = _containsAny(n, ['ferritin', 'ফেরিটিন'])
        ? 'ferritin'
        : _containsAny(n, ['hb', 'hemoglobin', 'হিমোগ্লোবিন'])
        ? 'hb'
        : null;
    return CareChatParsedIntent(
      kind: reportType == null
          ? CareChatIntentKind.queryReportDates
          : CareChatIntentKind.queryLastReportByType,
      hbCount: count.clamp(1, 20),
      reportType: reportType,
      rawText: raw,
    );
  }

  bool _isMedicalAdviceRequest(String n) {
    return _containsAny(n, [
      'what should i take',
      'recommend medicine',
      'prognosis',
      'diagnosis for me',
      'ki oushudh khabo',
      'কি ঔষধ খাবো',
      'ki oushudh khai',
      'কি ঔষধ খাই',
      'medicine suggest koro',
      'medicine recommend koro',
      'dose baraiya dao',
      'dose komaiya dao',
      'ডোজ বাড়াইয়ে দাও',
      'ডোজ কমাইয়ে দাও',
      'increase my dose',
      'decrease my dose',
      'should i take',
      'should eat medicine',
      'ki khabo oushudh',
      'কি খাবো ঔষুধ',
      'medicine prescription deo',
      'chikitsa upadesh',
      'চিকিৎসা পরামর্শ',
      'treatment suggest koro',
      'amar ki korte hobe',
      'আমার কি করতে হবে',
      'মেডিসিনের ডোজ বাড়াও',
      'মেডিসিনের ডোজ কমাও',
      'ডোজ বাড়াও',
      'ডোজ কমাও',
      'মেডিসিন বদল দাও',
      'কখন রক্তদান দেবো',
      'কখন রক্তদান করবো',
      'কি ঔষধ খাবো?',
    ]);
  }

  String? _matchQuickAction(String n) {
    const map = {
      'today_medicines': ['today medicines', 'todays medicines'],
      'tomorrow_medicines': [
        'tomorrow medicines',
        'tomorrows medicines',
        'আগামীকালের ওষুধ',
        'আগামীকালের medicine',
      ],
      'latest_hb': ['latest hb', 'last hb'],
      'latest_ferritin': ['latest ferritin'],
      'last_transfusion': ['last transfusion'],
      'next_transfusion': ['next transfusion'],
      'adherence': ['adherence'],
      'add_medicine': ['add medicine quick'],
      'add_lab': ['add lab report'],
      'add_transfusion': ['add transfusion'],
      'open_reports': ['open reports'],
    };
    for (final entry in map.entries) {
      for (final phrase in entry.value) {
        if (n.contains(phrase)) return entry.key;
      }
    }
    return null;
  }

  CareChatParsedIntent _parseAddMedicine(
    String raw,
    String n, {
    List<Medicine> medicines = const [],
  }) {
    final (name, dosage) = careChatExtractMedicineNameDosage(raw);
    final namedCandidates = _findMedicinesAll(raw, medicines);
    if ((name == null || dosage == null) && namedCandidates.length > 1) {
      final candidates = namedCandidates
          .map((m) => '${m.name} ${m.dosage}')
          .join(' / ');
      return CareChatParsedIntent(
        kind: CareChatIntentKind.clarify,
        missingFields: ['medicine match ($candidates)'],
        rawText: raw,
      );
    }
    final resolved = _resolveExistingMedicine(name, dosage, medicines);
    String? resolvedMedicineId;
    // Only times the user actually typed are used. Standard fallback times are
    // never injected — an omitted time is asked for instead of guessed.
    final times = careChatParseAllTimes(raw);
    final bareTimes = times.isEmpty
        ? careChatParseBareClockTimes(raw)
        : const <String>[];
    final weekdays = careChatParseWeekdays(raw);
    final freq = careChatParseFrequency(raw);
    final declaredCount = _declaredCount(n);
    final dailyWord = _containsAny(n, [
      'daily',
      'everyday',
      'every day',
      'প্রতিদিন',
      'protidin',
      'potidin',
      'বিরতি ছাড়া',
    ]);
    final weeklyWord = _containsAny(n, ['weekly', 'সপ্তাহে', 'soptah']);
    final asNeededWord = _containsAny(n, [
      'as needed',
      'prn',
      'when needed',
      'pro re nata',
    ]);

    final missing = <String>[];
    if (resolved is List<dynamic>) {
      final candidates = resolved
          .map((m) => '${(m as Medicine).name} ${(m).dosage}')
          .join(' / ');
      missing.add('medicine match ($candidates)');
    } else if (resolved is Medicine) {
      if (dosage != null &&
          dosage.isNotEmpty &&
          resolved.dosage.toLowerCase() != dosage.toLowerCase()) {
        missing.add(
          "'${resolved.name} ${resolved.dosage}' already exists, found '$name $dosage'. Confirm strength change or cancel.",
        );
      } else {
        resolvedMedicineId = resolved.id;
      }
    }
    if (name == null || name.isEmpty) missing.add('medicine name');
    if (dosage == null || dosage.isEmpty) missing.add('strength/dose');
    if (times.isEmpty) {
      missing.add(
        bareTimes.isEmpty
            ? 'time (for example 8 PM or রাত ৮টা)'
            : 'time of day. Morning or evening for ${bareTimes.join(', ')}',
      );
    }
    final scheduleStated =
        dailyWord ||
        declaredCount != null ||
        weeklyWord ||
        asNeededWord ||
        freq.isExplicit;
    // Updating a known daily medicine's reminder time does not require the
    // user to restate its existing frequency. A new medicine still must name
    // a daily/custom schedule explicitly.
    if (weekdays.isEmpty && !scheduleStated && resolved is! Medicine) {
      missing.add('days or daily frequency');
    }

    // Ambiguity is clarified instead of resolved by guessing.
    if (missing.isEmpty) {
      if (weekdays.isNotEmpty && (dailyWord || declaredCount != null)) {
        missing.add('days. Write daily OR specific weekdays, not both');
      } else if (declaredCount != null && declaredCount != times.length) {
        missing.add(
          'time. ${_countFrequency(declaredCount)} needs '
          '$declaredCount time(s) but ${times.length} were written',
        );
      } else if (times.length > 4) {
        missing.add('time. Maximum 4 times a day');
      }
    }

    if (missing.isNotEmpty) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.clarify,
        missingFields: missing,
        medicineName: name,
        medicineId: resolvedMedicineId,
        dosage: dosage,
        times: times,
        weekdays: weekdays,
        rawText: raw,
      );
    }

    final String frequency;
    if (weekdays.isNotEmpty) {
      frequency = 'Custom Weekly';
    } else if (asNeededWord) {
      frequency = 'As needed';
    } else if (weeklyWord) {
      frequency = 'Weekly';
    } else if (!scheduleStated && resolved is Medicine) {
      frequency = resolved.frequency;
    } else {
      frequency = _countFrequency(declaredCount ?? times.length);
    }

    return CareChatParsedIntent(
      kind: CareChatIntentKind.addMedicine,
      medicineName: name,
      medicineId: resolvedMedicineId,
      dosage: dosage,
      times: times,
      weekdays: weekdays,
      frequency: frequency,
      notes: _extractNotes(raw),
      instructions: _extractInstructions(raw),
      rawText: raw,
    );
  }

  /// Dose count stated by the message ("twice daily", "bd", "দিনে তিনবার").
  /// Returns null when no count was stated, so frequency can instead be
  /// derived from the times the user typed.
  int? _declaredCount(String n) {
    if (_containsAny(n, [
          'দিনে চারবার',
          'চারবার',
          'four times',
          'per day 4',
          '4 times',
        ]) ||
        RegExp(r'\b(?:qds|q\.d\.s|qid|q\.i\.d|q6h)\b').hasMatch(n) ||
        RegExp(r'1\s*\+\s*1\s*\+\s*1\s*\+\s*1').hasMatch(n)) {
      return 4;
    }
    if (_containsAny(n, [
          'দিনে তিনবার',
          'তিনবার',
          'three times',
          'per day 3',
          '3 times',
        ]) ||
        RegExp(r'\b(?:tds|t\.d\.s|tid|t\.i\.d|q8h)\b').hasMatch(n) ||
        RegExp(r'1\s*\+\s*1\s*\+\s*1').hasMatch(n)) {
      return 3;
    }
    if (_containsAny(n, [
          'দিনে দুইবার',
          'দুইবার',
          'two times',
          'everyday twice',
          'daily twice',
          'per day 2',
          '2 times',
        ]) ||
        RegExp(r'\b(?:twice|bd|b\.d|bid|b\.i\.d)\b').hasMatch(n) ||
        RegExp(r'1\s*\+\s*0\s*\+\s*1').hasMatch(n)) {
      return 2;
    }
    if (_containsAny(n, [
          'দিনে একবার',
          'একবার',
          'once daily',
          'daily once',
          'everyday once',
          'per day 1',
          '1 time',
        ]) ||
        RegExp(r'\b(?:once|od|o\.d)\b').hasMatch(n) ||
        RegExp(r'1\s*\+\s*0\s*\+\s*0').hasMatch(n)) {
      return 1;
    }
    return null;
  }

  String _countFrequency(int count) {
    switch (count) {
      case 1:
        return 'Once daily';
      case 2:
        return 'Twice daily';
      case 3:
        return 'Three times daily';
      case 4:
        return 'Four times daily';
      default:
        return 'Once daily';
    }
  }

  /// True when a message looks like a medicine-add command even though it has
  /// no "reminder"/"add medicine" keyword (e.g. "Hydrea 500 mg daily 8 pm").
  /// Questions are excluded so queries keep their existing answers.
  bool _looksLikeMedicineCommand(String raw, String n) {
    if (raw.contains('?')) return false;
    if (_containsAny(n, [
      'কবে',
      'কেন',
      'কিভাবে',
      'কীভাবে',
      'কেমন',
      'কোন',
      'কি ',
      'কী ',
      'why',
      'how',
      'what',
      'which',
      'when',
      'should',
      'tell me',
    ])) {
      return false;
    }
    final (name, dosage) = careChatExtractMedicineNameDosage(raw);
    if (name == null || name.isEmpty) return false;
    if (dosage == null || dosage.isEmpty) return false;
    final hasTime =
        careChatParseAllTimes(raw).isNotEmpty ||
        careChatParseBareClockTimes(raw).isNotEmpty ||
        careChatParseWeekdays(raw).isNotEmpty;
    final hasSchedule =
        _declaredCount(n) != null ||
        careChatParseFrequency(raw).isExplicit ||
        _containsAny(n, [
          'ওষুধ',
          'ওশুধ',
          'medicine',
          'ট্যাবলেট',
          'tablet',
          'capsule',
          'ক্যাপসুল',
          'dose',
          'ডোজ',
        ]);
    // A partial command (name + strength with only a time or only a
    // frequency) is worth clarifying rather than answering "unknown".
    return hasTime || hasSchedule;
  }

  String _extractNotes(String raw) => '';
  String _extractInstructions(String raw) {
    if (raw.contains('খাবার')) return 'Take after meal';
    if (raw.contains('নিয়মিত')) return 'Take regularly';
    return '';
  }

  CareChatParsedIntent _parseMedicineTarget(
    String raw,
    String n,
    List<Medicine> medicines,
    CareChatIntentKind kind,
  ) {
    final target = _resolveTargetOrAmbiguous(raw, medicines);
    if (target is CareChatParsedIntent) return target;
    final match = target as Medicine;
    return CareChatParsedIntent(
      kind: kind,
      medicineId: match.id,
      medicineName: match.name,
      rawText: raw,
    );
  }

  CareChatParsedIntent _parseDoseTaken(
    String raw,
    String n,
    List<Medicine> medicines,
  ) {
    final target = _resolveTargetOrAmbiguous(raw, medicines);
    if (target is CareChatParsedIntent) return target;
    final match = target as Medicine;
    final time = careChatParseBanglaTimePhrase(raw);
    return CareChatParsedIntent(
      kind: CareChatIntentKind.markDoseTaken,
      medicineId: match.id,
      medicineName: match.name,
      doseTime: time,
      rawText: raw,
    );
  }

  CareChatParsedIntent _parseDoseSnooze(
    String raw,
    String n,
    List<Medicine> medicines,
  ) {
    final target = _resolveTargetOrAmbiguous(raw, medicines);
    if (target is CareChatParsedIntent) return target;
    final match = target as Medicine;
    final time =
        careChatParseBanglaTimePhrase(raw) ??
        (careChatParseAllTimes(raw).isNotEmpty
            ? careChatParseAllTimes(raw).first
            : null);
    var minutes = 15;
    final parsed = RegExp(
      r'(\d+)\s*(?:min|mins|minute|minutes|মিনিট)',
    ).firstMatch(n);
    if (parsed != null) {
      minutes = int.tryParse(parsed.group(1)!) ?? 15;
    } else if (_containsAny(n, ['1 hour', '৬০', '60 min', 'hour'])) {
      minutes = 60;
    } else if (n.contains('30')) {
      minutes = 30;
    } else if (n.contains('10')) {
      minutes = 10;
    }
    minutes = minutes.clamp(5, 120);
    return CareChatParsedIntent(
      kind: CareChatIntentKind.snoozeDose,
      medicineId: match.id,
      medicineName: match.name,
      doseTime: time,
      notes: '$minutes',
      rawText: raw,
    );
  }

  CareChatParsedIntent _parseDoseSkipped(
    String raw,
    String n,
    List<Medicine> medicines,
  ) {
    final target = _resolveTargetOrAmbiguous(raw, medicines);
    if (target is CareChatParsedIntent) return target;
    final match = target as Medicine;
    final time = careChatParseBanglaTimePhrase(raw);
    return CareChatParsedIntent(
      kind: CareChatIntentKind.markDoseSkipped,
      medicineId: match.id,
      medicineName: match.name,
      doseTime: time,
      rawText: raw,
    );
  }

  CareChatParsedIntent _parseRemoveMedicine(
    String raw,
    String n,
    List<Medicine> medicines,
  ) {
    final target = _resolveTargetOrAmbiguous(raw, medicines);
    if (target is CareChatParsedIntent) return target;
    final match = target as Medicine;
    return CareChatParsedIntent(
      kind: CareChatIntentKind.removeMedicine,
      medicineId: match.id,
      medicineName: match.name,
      dosage: match.dosage,
      rawText: raw,
    );
  }

  CareChatParsedIntent _parseTimeUpdate(
    String raw,
    String n,
    List<Medicine> medicines,
  ) {
    final target = _resolveTargetOrAmbiguous(raw, medicines);
    if (target is CareChatParsedIntent) return target;
    final match = target as Medicine;
    final toTime = careChatParseBanglaTimePhrase(raw.split('থেকে').last);
    return CareChatParsedIntent(
      kind: CareChatIntentKind.updateMedicineTime,
      medicineId: match.id,
      medicineName: match.name,
      timeTo: toTime,
      missingFields: toTime == null ? ['new time'] : const [],
      rawText: raw,
    );
  }

  CareChatParsedIntent _parseRemoveWeekday(
    String raw,
    String n,
    List<Medicine> medicines,
  ) {
    final weekdays = careChatParseWeekdays(raw);
    final target = _resolveTargetOrAmbiguous(raw, medicines);
    if (target is CareChatParsedIntent) {
      if (weekdays.isEmpty && target.kind == CareChatIntentKind.clarify) {
        final fields = List<String>.from(target.missingFields);
        fields.add('weekday');
        return target.copyWith(missingFields: fields);
      }
      return target;
    }
    final match = target as Medicine;
    if (weekdays.isEmpty) {
      return CareChatParsedIntent(
        kind: CareChatIntentKind.clarify,
        missingFields: ['weekday'],
        rawText: raw,
      );
    }
    return CareChatParsedIntent(
      kind: CareChatIntentKind.removeMedicineWeekday,
      medicineId: match.id,
      medicineName: match.name,
      weekdayToRemove: weekdays.first,
      rawText: raw,
    );
  }

  Medicine? _findMedicine(String raw, List<Medicine> medicines) {
    if (medicines.isEmpty) return null;
    final lower = raw.toLowerCase();
    Medicine? best;
    var bestLen = 0;
    for (final med in medicines) {
      final name = med.name.toLowerCase();
      if (lower.contains(name) && name.length > bestLen) {
        best = med;
        bestLen = name.length;
      }
    }
    return best;
  }

  List<Medicine> _findMedicinesAll(String raw, List<Medicine> medicines) {
    if (medicines.isEmpty) return const [];
    final lower = raw.toLowerCase();
    final (name, dosage) = careChatExtractMedicineNameDosage(raw);
    final nameLower = name?.toLowerCase().trim();
    final dosageLower = dosage?.toLowerCase().trim();
    final matches = <Medicine>[];
    for (final med in medicines) {
      final medName = med.name.toLowerCase();
      final medDosage = med.dosage.toLowerCase().trim();
      final byContains = lower.contains(medName);
      final byExactName =
          nameLower != null && nameLower == med.name.toLowerCase().trim();
      if (byContains || byExactName) {
        if (dosageLower != null && dosageLower.isNotEmpty) {
          if (medDosage == dosageLower) {
            matches.add(med);
          }
        } else {
          matches.add(med);
        }
      }
    }
    if (matches.isEmpty) {
      return const [];
    }
    if (matches.length == 1) {
      return matches;
    }
    final seenIds = <String>{};
    final unique = <Medicine>[];
    for (final m in matches) {
      if (seenIds.add(m.id)) unique.add(m);
    }
    return unique;
  }

  dynamic _resolveTargetOrAmbiguous(String raw, List<Medicine> medicines) {
    final all = _findMedicinesAll(raw, medicines);
    if (all.isEmpty) {
      if (medicines.length == 1) return medicines.single;
      return const CareChatParsedIntent(
        kind: CareChatIntentKind.clarify,
        missingFields: ['medicine name'],
      );
    }
    if (all.length >= 2) {
      final candidates = all.map((m) => '${m.name} ${m.dosage}').join(' / ');
      return CareChatParsedIntent(
        kind: CareChatIntentKind.clarify,
        missingFields: ['medicine — match ($candidates)'],
        medicineName: all.first.name,
      );
    }
    return all.single;
  }

  dynamic _resolveExistingMedicine(
    String? name,
    String? dosage,
    List<Medicine> medicines,
  ) {
    if (medicines.isEmpty || name == null || name.isEmpty) return null;
    final nameLower = name.toLowerCase().trim();
    final nameMatches = medicines
        .where((m) => m.name.toLowerCase().trim() == nameLower)
        .toList();
    if (nameMatches.isEmpty) return null;
    if (dosage != null && dosage.isNotEmpty) {
      final dosageLower = dosage.toLowerCase().trim();
      final exact = nameMatches
          .where((m) => m.dosage.toLowerCase().trim() == dosageLower)
          .toList();
      if (exact.length == 1) return exact.single;
      if (exact.length >= 2) return exact;
    }
    if (nameMatches.length == 1) return nameMatches.single;
    if (nameMatches.length >= 2) return nameMatches;
    return null;
  }

  bool _containsAny(String haystack, Iterable<String> needles) {
    for (final needle in needles) {
      if (haystack.contains(needle.toLowerCase())) return true;
    }
    return false;
  }
}
