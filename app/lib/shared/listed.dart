/// "A", "A and B", or "A, B and C".
String listed(Iterable<String> items) {
  final all = items.toList();
  return all.length < 2
      ? all.join()
      : '${all.sublist(0, all.length - 1).join(', ')} and ${all.last}';
}
