import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_state.dart';
import '../../core/domain/course_code.dart';
import '../../core/domain/term_code.dart';
import '../../shared/widgets.dart';
import '../academics/course_history_model.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../dashboard/models.dart';
import '../dashboard/notices_model.dart';

/// What a piece of news is about; the most pressing first.
enum NewsKind { absence, grade, result, classes, money, notice }

/// Something that changed in UCAM.
class News {
  final NewsKind kind;
  final String title;
  final String? detail;

  /// The code of the course it is about.
  final String? course;
  const News(this.kind, this.title, {this.detail, this.course});
}

/// What changed in UCAM since the first copy this app had: on a phone the one
/// saved at the last visit, in a browser what came when the tab was opened. It
/// only looks at what is loaded anyway, asks for nothing and saves nothing.
class NewsController extends StateNotifier<List<News>> {
  NewsController() : super(const []);

  final _before = <Type, Object>{};
  final _now = <Type, Object>{};
  final _news = <Type, List<News>>{};

  /// Compares [now] with the first [T] there was.
  void saw<T extends Object>(T now, List<News> Function(T before, T now) news) {
    final before = _before.putIfAbsent(T, () => now) as T;
    _now[T] = now;
    _news[T] = identical(before, now) ? const [] : news(before, now);
    _show();
  }

  /// Everything was read: from here on only what comes after it is new.
  void clear() {
    _before.addAll(_now);
    _news.clear();
    _show();
  }

  void _show() {
    final all = [
      for (final kind in NewsKind.values)
        for (final news in _news.values)
          for (final n in news)
            if (n.kind == kind) n,
    ];
    if (all.isNotEmpty || state.isNotEmpty) state = all;
  }
}

final newsProvider = StateNotifierProvider<NewsController, List<News>>((ref) {
  ref.watch(sessionEpochProvider);
  final news = NewsController();
  void follow<T extends Object>(
          ResourceProvider<T> provider, List<News> Function(T, T) compare) =>
      ref.listen(provider, (_, state) {
        if (state.dataOrNull case final data?) news.saw<T>(data, compare);
      }, fireImmediately: true);
  follow(attendanceProvider, attendanceNews);
  follow(courseHistoryProvider, gradeNews);
  follow(resultsProvider, resultNews);
  follow(homeProvider, homeNews);
  follow(noticesProvider, noticeNews);
  return news;
});

String _s(int n) => n == 1 ? '' : 's';

List<News> attendanceNews(AttendanceData before, AttendanceData now) {
  String id(CourseAttendance c) => '${courseKey(c.courseCode)} ${c.section}';
  final old = {for (final c in before.courses) id(c): c};
  return [
    for (final c in now.courses)
      // Fewer classes than before is another trimester's course.
      if (old[id(c)] case final was? when c.totalHeld >= was.totalHeld)
        if (c.absent - was.absent case final more when more != 0)
          News(
            NewsKind.absence,
            more > 0
                ? '$more new absence${_s(more)} in ${_name(c)}'
                : '${-more} absence${_s(-more)} taken back in ${_name(c)}',
            detail: 'You missed ${c.absent} of ${c.totalHeld} classes',
            course: c.courseCode,
          ),
  ];
}

String _name(CourseAttendance c) => c.title.isEmpty ? c.courseCode : c.title;

List<News> gradeNews(CourseHistoryData before, CourseHistoryData now) {
  String id(HistoryCourse c) =>
      '${normalizeCourseCode(c.courseCode ?? '')} ${termCode(c.trimester)}';
  final old = {for (final c in before.courses) id(c): c.grade};
  return [
    for (final c in now.courses)
      if ((c.grade?.trim() ?? '', c.courseCode) case (final grade, final code?)
          when grade.isNotEmpty &&
              old.containsKey(id(c)) &&
              old[id(c)] != grade)
        News(
          NewsKind.grade,
          '$grade in ${c.courseName ?? code}',
          detail: switch (old[id(c)]?.trim() ?? '') {
            '' => 'Your final grade',
            final was => 'It was $was before',
          },
          course: code,
        ),
  ];
}

/// Without the figures: the first GPA of all is the CGPA, which is hidden.
List<News> resultNews(ResultsData before, ResultsData now) {
  final old = {for (final s in before.semesters) (s.year, s.semester): s.gpa};
  return [
    for (final s in now.semesters)
      if (old[(s.year, s.semester)] != s.gpa)
        News(
          NewsKind.result,
          old.containsKey((s.year, s.semester))
              ? 'Your GPA of ${s.semester} ${s.year} changed'
              : 'Your result of ${s.semester} ${s.year} is out',
          detail: 'Under Courses, All terms',
        ),
  ];
}

List<News> homeNews(HomeSummary before, HomeSummary now) => [
      ..._classNews(before, now),
      ..._moneyNews(before, now),
    ];

List<News> _classNews(HomeSummary before, HomeSummary now) {
  int term(HomeSummary h) =>
      termCode(h.currentTerm?.code ?? h.currentTerm?.name);
  // Another trimester has other classes, and an empty week may be UCAM's fault.
  if (term(before) != term(now) ||
      before.routine.isEmpty ||
      now.routine.isEmpty) {
    return const [];
  }
  Map<String, List<ClassSession>> byCourse(HomeSummary h) {
    final courses = <String, List<ClassSession>>{};
    for (final s in h.routine) {
      (courses[courseKey(s.courseCode)] ??= []).add(s);
    }
    return courses;
  }

  Set<(String, String?, String?)> times(List<ClassSession> of) =>
      {for (final s in of) (s.day, s.start, s.end)};
  String name(ClassSession s) {
    final (code, title) = splitCourseLabel(s.courseCode);
    return s.title ?? title ?? code;
  }

  final old = byCourse(before), week = byCourse(now);
  News news(ClassSession of, String title, [String? detail]) =>
      News(NewsKind.classes, title, detail: detail, course: of.courseCode);
  return [
    for (final MapEntry(:key, value: classes) in week.entries)
      if (old[key] case final was?) ...[
        if (was.first.section != classes.first.section &&
            classes.first.section != null)
          news(classes.first, 'Another section of ${name(classes.first)}',
              'You are in section ${classes.first.section} now')
        else if (times(was).length != times(classes).length ||
            !times(was).containsAll(times(classes)))
          news(
              classes.first,
              'New class times for ${name(classes.first)}',
              [
                for (final s in classes)
                  '${shortDay(s.day)} ${s.start ?? ''}'.trim(),
              ].join(', ')),
      ] else
        news(classes.first, '${name(classes.first)} is on your week now'),
    for (final MapEntry(:key, value: classes) in old.entries)
      if (!week.containsKey(key))
        News(NewsKind.classes, '${name(classes.first)} left your week'),
  ];
}

List<News> _moneyNews(HomeSummary before, HomeSummary now) {
  /// The difference, unless UCAM left one of the two out or it is small change.
  double change(double? was, double? now) {
    final by = was == null || now == null ? 0.0 : now - was;
    return by.abs() < 1 ? 0 : by;
  }

  final paid = change(before.totalPaid, now.totalPaid);
  final billed = change(before.totalBilled, now.totalBilled);
  final waived = change(before.waived, now.waived);
  News money(String title) => News(NewsKind.money, title,
      detail: now.hasDue
          ? '${bdt(now.dueAmount)} open on your bill'
          : 'Nothing open on your bill');
  return [
    if (paid > 0) money('Your payment of ${bdt(paid)} arrived'),
    if (paid < 0) money('${bdt(-paid)} of your payments taken back'),
    if (billed > 0) money('${bdt(billed)} added to your bill'),
    if (billed < 0) money('${bdt(-billed)} taken off your bill'),
    if (waived > 0) money('A waiver of ${bdt(waived)} was entered'),
    if (waived < 0) money('${bdt(-waived)} of your waiver taken back'),
  ];
}

List<News> noticeNews(NoticesData before, NoticesData now) {
  String id(Notice n) => n.noticeId ?? '${n.title} ${n.postedDate}';
  final old = {for (final n in before.notices) id(n)};
  final fresh = [
    for (final n in now.notices)
      if (!old.contains(id(n))) n.title ?? 'Notice',
  ];
  return [
    if (fresh.length == 1)
      News(NewsKind.notice, fresh.single, detail: 'New notice')
    else if (fresh.length > 1)
      News(NewsKind.notice, '${fresh.length} new notices',
          detail: fresh.take(3).join(' · ')),
  ];
}
