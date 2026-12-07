/// Static, bundled informational snippets — not patient data.
class CareChatReference {
  static const thalassemiaOverview =
      'ThalCare+ CareChat only reads your stored records and predefined '
      'reference notes. It does not diagnose or prescribe. Thalassemia care '
      'typically involves regular blood transfusions, iron chelation, and '
      'lab monitoring. Track those details in your app records.';

  static String? topic(String normalizedQuery) {
    if (normalizedQuery.contains('thalassemia') ||
        normalizedQuery.contains('thalassaemia') ||
        normalizedQuery.contains('থ্যালাসেমিয়া')) {
      return thalassemiaOverview;
    }
    if (normalizedQuery.contains('chelation') ||
        normalizedQuery.contains('deferasirox') ||
        normalizedQuery.contains('chelator')) {
      return 'Iron chelation medicines should be taken exactly as your care '
          'team prescribed. Use Medicines in ThalCare+ to track doses and '
          'reminders. CareChat cannot recommend changes.';
    }
    return null;
  }
}
