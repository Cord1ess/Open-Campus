final _graduate = RegExp(
    r'\b(m\.?\s?sc|m\.?\s?s|m\.?\s?a|e?mba|m\.?\s?b\.?\s?a|mds|masters?)\b',
    caseSensitive: false);

/// Whether a programme as UCAM names it ("M.Sc. in CSE") is a graduate one. One
/// that isn't known is taken as undergraduate.
bool isGraduateProgramme(String? name) => _graduate.hasMatch(name ?? '');
