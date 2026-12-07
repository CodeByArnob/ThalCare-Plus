import 'package:intl/intl.dart';

const weekdayNames = <int, String>{
  DateTime.monday: 'Monday',
  DateTime.tuesday: 'Tuesday',
  DateTime.wednesday: 'Wednesday',
  DateTime.thursday: 'Thursday',
  DateTime.friday: 'Friday',
  DateTime.saturday: 'Saturday',
  DateTime.sunday: 'Sunday',
};

String weekdayName(int weekday, {bool short = false}) {
  final name = weekdayNames[weekday] ?? 'Unknown day';
  return short && name.length >= 3 ? name.substring(0, 3) : name;
}

String canonicalTime(String input) {
  final trimmed = input.trim().replaceFirst(
    RegExp(r'^(সকাল|দুপুর|বিকেল|রাত)\s+'),
    '',
  );
  final amPm = RegExp(
    r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])$',
  ).firstMatch(trimmed);
  if (amPm != null) {
    var hour = int.parse(amPm.group(1)!);
    final minute = int.parse(amPm.group(2)!);
    final suffix = amPm.group(3)!.toUpperCase();
    if (hour < 1 || hour > 12 || minute > 59) return trimmed;
    if (suffix == 'PM' && hour != 12) hour += 12;
    if (suffix == 'AM' && hour == 12) hour = 0;
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  final parts = trimmed.split(':');
  if (parts.length != 2) return trimmed;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null ||
      minute == null ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59) {
    return trimmed;
  }
  return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

String formatReminderTime(String canonical) {
  final normalized = canonicalTime(canonical);
  final parts = normalized.split(':');
  if (parts.length != 2) return canonical;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return canonical;
  final date = DateTime(2000, 1, 1, hour, minute);
  return '${localizedDayPeriod(hour)} ${DateFormat('h:mm a').format(date)}';
}

String formatReminderMoment(String canonical) {
  final normalized = canonicalTime(canonical);
  final parts = normalized.split(':');
  if (parts.length != 2) return canonical;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return canonical;
  final displayHour = hour % 12 == 0 ? 12 : hour % 12;
  final time = minute == 0
      ? '${formatBanglaNumber(displayHour)}টায়'
      : '${formatBanglaNumber(displayHour)}:${formatBanglaNumber(minute.toString().padLeft(2, '0'))}টায়';
  return '${localizedDayPeriod(hour)} $time';
}

String localizedDayPeriod(int hour) {
  if (hour >= 4 && hour < 12) return 'সকাল';
  if (hour >= 12 && hour < 16) return 'দুপুর';
  if (hour >= 16 && hour < 19) return 'বিকেল';
  return 'রাত';
}

String formatReminderSchedule(Iterable<String> times) {
  return times.map(formatReminderTime).join(', ');
}

String formatBanglaNumber(Object input) {
  const digits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  return input.toString().replaceAllMapped(
    RegExp(r'\d'),
    (m) => digits[int.parse(m[0]!)],
  );
}
