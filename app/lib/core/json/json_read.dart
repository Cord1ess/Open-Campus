/// Tolerant readers for backend / cached JSON. UCAM data has gaps and odd types,
/// so a wrong or missing value becomes null instead of throwing.
library;

double? readDouble(dynamic v) => switch (v) {
      num n => n.toDouble(),
      String s => double.tryParse(s.replaceAll(',', '').trim()),
      _ => null,
    };

int? readInt(dynamic v) => switch (v) {
      num n when n.isFinite => n.toInt(),
      String s => int.tryParse(s.replaceAll(',', '').trim()),
      _ => null,
    };

String? readString(dynamic v) => v?.toString();

/// Like [readString], but trimmed and with blank strings treated as missing.
String? readText(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

/// The object elements of a JSON list, parsed; anything else is skipped.
List<T> readList<T>(dynamic v, T Function(Map<String, dynamic>) parse) => [
      if (v is List)
        for (final e in v)
          if (e is Map) parse(e.cast<String, dynamic>()),
    ];

T? readObject<T>(dynamic v, T Function(Map<String, dynamic>) parse) =>
    v is Map ? parse(v.cast<String, dynamic>()) : null;
