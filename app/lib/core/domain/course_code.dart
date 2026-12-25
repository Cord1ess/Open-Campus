final _notCodeChar = RegExp(r'[^A-Z0-9]');

/// Canonical form of a course code for matching across sources, which differ in
/// spacing, case and punctuation ("cse 2217", "CSE-2217", "CSE2217").
String normalizeCourseCode(String code) =>
    code.toUpperCase().replaceAll(_notCodeChar, '');
