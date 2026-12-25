final _thousands = RegExp(r'(\d)(?=(\d{3})+$)');

/// "৳ 6,500". The sign is dropped unless [signed]: most labels already say
/// which way the money goes.
String bdt(double? amount, {bool signed = false}) {
  if (amount == null) return '—';
  final digits = amount
      .abs()
      .toStringAsFixed(0)
      .replaceAllMapped(_thousands, (m) => '${m[1]},');
  return '${signed && amount < 0 ? '-' : ''}৳ $digits';
}

/// Short form for chart axes: "৳26k", "৳1.2M".
String bdtCompact(double amount) {
  final a = amount.abs();
  if (a >= 1000000) return '৳${(amount / 1000000).toStringAsFixed(1)}M';
  if (a >= 1000) return '৳${(amount / 1000).toStringAsFixed(0)}k';
  return '৳${amount.toStringAsFixed(0)}';
}
