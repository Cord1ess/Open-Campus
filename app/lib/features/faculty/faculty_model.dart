import '../../core/json/json_read.dart';
import '../academics/marks_model.dart';

class FacultyMember {
  final String id;
  final String name;
  final String? initials;
  const FacultyMember({required this.id, required this.name, this.initials});

  /// [query] in any case; matches the initials too.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return name.toLowerCase().contains(q) ||
        (initials?.toLowerCase().contains(q) ?? false);
  }
}

/// The teachers of the current trimester, by name.
class FacultyData {
  final String? trimester; // "Fall 2026"
  final List<FacultyMember> teachers;
  const FacultyData({this.trimester, this.teachers = const []});

  factory FacultyData.fromJson(Map<String, dynamic> j) => FacultyData(
        trimester: readText(j['trimester']),
        teachers: readList(
            j['teachers'],
            (t) => FacultyMember(
                  id: readString(t['id']) ?? '',
                  name: readString(t['name']) ?? '',
                  initials: readText(t['initials']),
                )),
      );
}

/// A teacher's week, each list in the order of the week.
class FacultyWeek {
  final List<WeeklySlot> counselling;
  final List<WeeklySlot> classes;
  final List<WeeklySlot> office; // office hours and anything else
  const FacultyWeek({
    this.counselling = const [],
    this.classes = const [],
    this.office = const [],
  });

  bool get isEmpty => counselling.isEmpty && classes.isEmpty && office.isEmpty;

  factory FacultyWeek.fromJson(Map<String, dynamic> j) {
    final slots = readList(
        j['slots'],
        (s) => (
              kind: readString(s['kind']),
              slot: WeeklySlot(
                day: readString(s['day']) ?? '',
                time: readString(s['time']) ?? '',
                note: readText(s['title']),
                room: readText(s['room']),
              ),
            ));
    List<WeeklySlot> of(bool Function(String? kind) wanted) => [
          for (final s in slots)
            if (wanted(s.kind)) s.slot
        ];
    return FacultyWeek(
      counselling: of((kind) => kind == 'counselling'),
      classes: of((kind) => kind == 'class'),
      office: of((kind) => kind != 'counselling' && kind != 'class'),
    );
  }
}
