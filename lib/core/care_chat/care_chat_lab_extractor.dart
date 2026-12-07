import 'care_chat_models.dart';
import 'care_chat_text_utils.dart';

class CareChatLabExtractor {
  static CareChatLabDraft extractFromText(
    String raw, {
    DateTime? defaultDate,
  }) {
    final text = careChatAsciiDigits(raw);
    final now = defaultDate ?? DateTime.now();
    final uncertain = <String>{};

    DateTime date = _parseDate(text) ?? now;
    if (_parseDate(text) == null && !text.toLowerCase().contains('today') &&
        !text.contains('আজ')) {
      uncertain.add('date');
    }

    double? hb = _firstDouble(
      text,
      RegExp(
        r'(?:hb|hemoglobin|হিমোগ্লোবিন|হিমোগ্ল\b)[^\d]*(\d+(?:\.\d+)?)',
        caseSensitive: false,
      ),
    );
    hb ??= _firstDouble(
      text,
      RegExp(r'\bhb\s*[=:]?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    );
    if (hb == null && RegExp(r'\bhb\s+\d').hasMatch(text.toLowerCase())) {
      uncertain.add('Hb');
    }

    double? ferritin = _firstDouble(
      text,
      RegExp(
        r'(?:ferritin|ফেরিটিন)[^\d]*(\d+(?:\.\d+)?)',
        caseSensitive: false,
      ),
    );

    double? wbc = _firstDouble(
      text,
      RegExp(r'(?:wbc|white)[^\d]*(\d+(?:\.\d+)?)', caseSensitive: false),
    );

    final platelets = _firstInt(
      text,
      RegExp(
        r'(?:platelet|plt|প্লেটলেট)[^\d]*(\d+)',
        caseSensitive: false,
      ),
    );

    return CareChatLabDraft(
      date: date,
      hemoglobin: hb,
      ferritin: ferritin,
      wbc: wbc,
      platelets: platelets,
      notes: 'Added via CareChat',
      uncertainFields: uncertain,
      source: 'typed',
    );
  }

  static DateTime? _parseDate(String text) {
    final iso = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
    if (iso != null) {
      return DateTime(
        int.parse(iso.group(1)!),
        int.parse(iso.group(2)!),
        int.parse(iso.group(3)!),
      );
    }
    final dmy = RegExp(r'(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})').firstMatch(text);
    if (dmy != null) {
      var year = int.parse(dmy.group(3)!);
      if (year < 100) year += 2000;
      return DateTime(year, int.parse(dmy.group(2)!), int.parse(dmy.group(1)!));
    }
    if (text.toLowerCase().contains('today') || text.contains('আজ')) {
      final now = DateTime.now();
      return DateTime(now.year, now.month, now.day);
    }
    return null;
  }

  static double? _firstDouble(String text, RegExp pattern) {
    final match = pattern.firstMatch(text);
    if (match == null) return null;
    return double.tryParse(match.group(1)!);
  }

  static int? _firstInt(String text, RegExp pattern) {
    final match = pattern.firstMatch(text);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }
}
