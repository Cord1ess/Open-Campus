import '../../core/domain/clock.dart';
import '../dashboard/home_model.dart';
import 'routine_schedule.dart';

/// "08:30 AM – 09:50 AM", or null when either end is unknown.
String? sessionTime(ClassSession s) =>
    s.start != null && s.end != null ? '${s.start} – ${s.end}' : null;

/// "Section A".
String? sessionSection(ClassSession s) =>
    s.section == null ? null : 'Section ${s.section}';

/// "Section A · Room 328", as far as it is known.
String sessionPlace(ClassSession s) => [
      if (sessionSection(s) case final section?) section,
      if (s.room != null) 'Room ${s.room}',
    ].join(' · ');

/// The classes on [day] ("Monday"), earliest first; those without a readable
/// time come last.
List<ClassSession> sessionsOn(List<ClassSession> routine, String day) {
  int start(ClassSession s) => clockMinutes(s.start) ?? 24 * 60;
  return routine.where((s) => s.day == day).toList()
    ..sort((a, b) => start(a).compareTo(start(b)));
}

/// The class to lead with: the one in progress, else the next one.
class ClassNow {
  final ClassSession session;

  /// In progress.
  final bool live;

  /// When it ends if [live], else when it starts.
  final DateTime target;
  const ClassNow(this.session, {required this.live, required this.target});

  /// There are no classes on a day [off].
  static ClassNow? of(List<ClassSession> routine, DateTime now, {DayOff? off}) {
    final today = !(off?.call(now) ?? false);
    for (final s in routine) {
      if (!today || !isOngoing(s, now)) continue;
      final (hour, minute) = parseClock(s.end)!; // or it wouldn't be ongoing
      return ClassNow(s,
          live: true,
          target: DateTime(now.year, now.month, now.day, hour, minute));
    }
    final next = nextClass(routine, now, off: off);
    return next == null
        ? null
        : ClassNow(next.session, live: false, target: next.start);
  }
}
