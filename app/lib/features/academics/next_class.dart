import '../../core/domain/clock.dart';
import '../../shared/dates.dart';
import '../dashboard/home_model.dart';
import 'class_days.dart';
import 'routine_schedule.dart';

/// "Section A".
String? sessionSection(ClassSession s) =>
    s.section == null ? null : 'Section ${s.section}';

/// "Section A · Room 328", as far as it is known. An [online] class has no room.
String sessionPlace(ClassSession s, {bool online = false}) => [
      if (sessionSection(s) case final section?) section,
      if (online) 'Online' else if (s.room != null) 'Room ${s.room}',
    ].join(' · ');

/// The classes of a weekday ([weekIndex]), earliest first; those without a
/// readable time come last.
List<ClassSession> sessionsOn(List<ClassSession> routine, int day) {
  int start(ClassSession s) => clockMinutes(s.start) ?? 24 * 60;
  return routine.where((s) => weekIndexOf(s.day) == day).toList()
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

  /// [days] tells when classes are held; without it, every week is alike.
  static ClassNow? of(List<ClassSession> routine, DateTime now,
      {ClassDays? days}) {
    for (final s in routine) {
      if (!isOngoing(s, now, days: days)) continue;
      final (hour, minute) = parseClock(s.end)!; // or it wouldn't be ongoing
      return ClassNow(s,
          live: true,
          target: DateTime(now.year, now.month, now.day, hour, minute));
    }
    final next = nextClass(routine, now, days: days);
    return next == null
        ? null
        : ClassNow(next.session, live: false, target: next.start);
  }
}
