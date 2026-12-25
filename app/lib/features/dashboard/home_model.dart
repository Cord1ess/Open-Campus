// Home summary model — mirrors the backend GET /student/home response
// (parsed from StudentHome.aspx). Null-tolerant, like the other models.

import '../../core/json/json_read.dart';

class Term {
  final String? code;
  final String? name;
  const Term({this.code, this.name});

  factory Term.fromJson(Map<String, dynamic> j) =>
      Term(code: readString(j['code']), name: readString(j['name']));
}

class Advisor {
  final String? name, initial, room, email, phone;
  const Advisor({this.name, this.initial, this.room, this.email, this.phone});

  factory Advisor.fromJson(Map<String, dynamic> j) => Advisor(
        name: readString(j['name']),
        initial: readString(j['initial']),
        room: readString(j['room']),
        email: readString(j['email']),
        phone: readString(j['phone']),
      );
}

class ClassSession {
  final String day;
  final String courseCode;
  final String? title, section, start, end;

  /// Known a moment later than the rest, see `routineProvider`.
  final String? room;
  const ClassSession({
    required this.day,
    required this.courseCode,
    this.title,
    this.section,
    this.start,
    this.end,
    this.room,
  });

  ClassSession inRoom(String? room) => ClassSession(
      day: day,
      courseCode: courseCode,
      title: title,
      section: section,
      start: start,
      end: end,
      room: room);

  factory ClassSession.fromJson(Map<String, dynamic> j) => ClassSession(
        day: readString(j['day']) ?? '',
        courseCode: readString(j['course_code']) ?? '',
        title: readText(j['title']),
        section: readString(j['section']),
        start: readString(j['start']),
        end: readString(j['end']),
      );
}

class HomeSummary {
  final String? name;
  final String? roll;
  final String? photoUrl;
  final String? dob;
  final String? bloodGroup;
  final String? phone;
  final String? fatherName;
  final String? motherName;
  final Term? currentTerm;
  final List<Term> nextTerms;
  final double? cgpa;
  final double? completedCredits;
  final double? currentBalance; // negative => advance (no due)
  final double? totalBilled;
  final double? totalPaid;
  final double? totalWaived;
  final Advisor? advisor;
  final List<ClassSession> routine;

  const HomeSummary({
    this.name,
    this.roll,
    this.photoUrl,
    this.dob,
    this.bloodGroup,
    this.phone,
    this.fatherName,
    this.motherName,
    this.currentTerm,
    this.nextTerms = const [],
    this.cgpa,
    this.completedCredits,
    this.currentBalance,
    this.totalBilled,
    this.totalPaid,
    this.totalWaived,
    this.advisor,
    this.routine = const [],
  });

  /// Amount still owed: a positive balance is a due; negative means advance.
  double get dueAmount =>
      (currentBalance != null && currentBalance! > 0) ? currentBalance! : 0;

  bool get hasDue => dueAmount > 0;

  /// Total waivers as a positive amount (UCAM reports them negative).
  double? get waived => totalWaived?.abs();

  factory HomeSummary.fromJson(Map<String, dynamic> j) => HomeSummary(
        name: readString(j['name']),
        roll: readString(j['roll']),
        photoUrl: readString(j['photo_url']),
        dob: readString(j['dob']),
        bloodGroup: readString(j['blood_group']),
        phone: readString(j['phone']),
        fatherName: readString(j['father_name']),
        motherName: readString(j['mother_name']),
        currentTerm: readObject(j['current_term'], Term.fromJson),
        nextTerms: readList(j['next_terms'], Term.fromJson),
        cgpa: readDouble(j['cgpa']),
        completedCredits: readDouble(j['completed_credits']),
        currentBalance: readDouble(j['current_balance']),
        totalBilled: readDouble(j['total_billed']),
        totalPaid: readDouble(j['total_paid']),
        totalWaived: readDouble(j['total_waived']),
        advisor: readObject(j['advisor'], Advisor.fromJson),
        routine: readList(j['routine'], ClassSession.fromJson),
      );
}
