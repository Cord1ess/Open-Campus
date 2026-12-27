// UCAM names a trimester by a numeric code ("261" = first trimester of 2026),
// a bracketed code plus name ("[261] Spring 2026"), or just the name
// ("2026 Spring", "Spring 2026").

final _bracketCode = RegExp(r'\[(\d{2,4})\]');
final _codePrefix = RegExp(r'^\[\d+\]\s*');
final _year = RegExp(r'\b20(\d{2})\b');
final _digits = RegExp(r'\d+');

const _seasons = {'spring': 1, 'summer': 2, 'fall': 3, 'autumn': 3};

/// The trimester's ordinal code (261, 262, 263, 271...), whichever way it is
/// written, so terms from any page sort together. -1 when there is none.
int termCode(String? term) {
  if (term == null) return -1;
  final t = term.toLowerCase();
  final bracket = _bracketCode.firstMatch(t);
  if (bracket != null) return int.parse(bracket.group(1)!);

  final year = _year.firstMatch(t);
  if (year != null) {
    var season = 0;
    for (final e in _seasons.entries) {
      if (t.contains(e.key)) season = e.value;
    }
    return int.parse(year.group(1)!) * 10 + season;
  }
  final digits = _digits.firstMatch(t);
  return digits == null ? -1 : int.tryParse(digits.group(0)!) ?? -1;
}

/// The label without its leading "[261] " code.
String stripTermCode(String label) => label.replaceFirst(_codePrefix, '');

/// "Fall 2025" for 253; null when [code] is not such a code.
String? termName(int code) {
  final season = switch (code % 10) {
    1 => 'Spring',
    2 => 'Summer',
    3 => 'Fall',
    _ => null,
  };
  return season == null || code < 100 || code > 999
      ? null
      : '$season ${2000 + code ~/ 10}';
}

/// The trimester [n] after [code]: 271 after 263.
int termAfter(int code, [int n = 1]) {
  final count = code ~/ 10 * 3 + code % 10 - 1 + n;
  return count ~/ 3 * 10 + count % 3 + 1;
}

/// A trimester by name, however UCAM wrote it.
String termLabel(String label) => termName(termCode(label)) ?? stripTermCode(label);
