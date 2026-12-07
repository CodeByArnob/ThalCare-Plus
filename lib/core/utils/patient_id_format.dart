/// Compact presentation for long, permanent patient identifiers.
///
/// The stored ID is never transformed or replaced; callers that copy/share an
/// ID must always use the original value.
String compactPatientId(String patientId) {
  final normalized = patientId.trim();
  if (normalized.isEmpty || normalized.toLowerCase() == 'default') {
    return 'Not assigned';
  }
  if (normalized.length <= 16) return normalized;

  final prefix = normalized.substring(0, 9);
  final suffix = normalized.substring(normalized.length - 6);
  return '$prefix…$suffix';
}
