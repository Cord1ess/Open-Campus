import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session_state.dart';
import '../../core/cache/local_cache.dart';
import '../../core/json/json_read.dart';
import '../../core/providers.dart';
import '../../shared/widgets.dart';
import '../academics/advising_model.dart';
import '../academics/calendar_model.dart';
import '../academics/course_history_model.dart';
import '../academics/exam_routine_model.dart';
import '../academics/exam_slots_model.dart';
import '../academics/marks_model.dart';
import '../academics/uiu_notices_model.dart';
import '../faculty/faculty_model.dart';
import '../finance/bill_model.dart';
import '../sections/section_catalog_model.dart';
import 'home_model.dart';
import 'models.dart';
import 'notices_model.dart';

/// A resource's parsed data and where it came from.
class Loaded<T> {
  final T data;
  final Freshness freshness;
  final DateTime? syncedAt;
  const Loaded(this.data, this.freshness, this.syncedAt);
}

/// One screen-state for a resource.
sealed class ResourceState<T> {
  const ResourceState();

  T? get dataOrNull => switch (this) {
        ResData<T>(:final loaded) => loaded.data,
        _ => null,
      };
}

class ResLoading<T> extends ResourceState<T> {
  const ResLoading();
}

class ResData<T> extends ResourceState<T> {
  final Loaded<T> loaded;

  /// The live fetch failed because the UCAM session expired; this is the
  /// on-device copy.
  final bool sessionExpired;

  /// Why a live refresh failed, when the on-device copy is shown instead. Null
  /// for live data and for a copy that is still fresh.
  final String? staleReason;
  const ResData(this.loaded, {this.sessionExpired = false, this.staleReason});
}

class ResError<T> extends ResourceState<T> {
  final String message;

  /// "Your token died, go to login", as opposed to a transient error.
  final bool unauthorized;
  const ResError(this.message, {this.unauthorized = false});
}

/// Loads one resource: the on-device copy first, then the live version unless
/// that copy is still fresh. If the live fetch fails the copy stays on screen.
class ResourceController<T> extends StateNotifier<ResourceState<T>> {
  ResourceController(
    this._ref, {
    required this.resource,
    required this.path,
    required this.parse,
    this.freshFor = const Duration(minutes: 15),
    this.shared = false,
    this.siteFile,
  }) : super(ResLoading<T>());

  final Ref _ref;
  final String resource;
  final String path;
  final T Function(Map<String, dynamic>) parse;

  /// How long a copy counts as fresh. Within this window opening the app or a
  /// tab doesn't touch the network, which keeps scrape load off UCAM;
  /// pull-to-refresh (force) always does.
  final Duration freshFor;

  /// Public data, the same for every student: needs no session and survives
  /// logout.
  final bool shared;

  /// The same data as a file on the app's website. Tried first: it is there even
  /// while the server sleeps.
  final String? siteFile;

  static const _retryDelay = Duration(milliseconds: 600);

  /// After a failure, merely opening a screen again doesn't retry for this long.
  static const _failureCooldown = Duration(seconds: 30);

  Future<void>? _inFlight;
  bool _inFlightForced = false;
  DateTime? _failedAt;

  /// Load unless that already happened or just failed. For screens, on mount.
  Future<void> ensureLoaded() async {
    if (_inFlight != null) return _inFlight;
    final failedAt = _failedAt;
    if (failedAt != null &&
        DateTime.now().difference(failedAt) < _failureCooldown) {
      return;
    }
    await load();
  }

  /// [force] goes to the network even if the current data is fresh. Concurrent
  /// calls share one load.
  Future<void> load({bool force = false}) async {
    while (_inFlight != null) {
      final joinable = _inFlightForced || !force;
      await _inFlight;
      if (joinable || !mounted) return;
    }
    _inFlightForced = force;
    await (_inFlight = _load(force: force).whenComplete(() {
      _inFlight = null;
    }));
  }

  Future<void> _load({required bool force}) async {
    // Read up front: ref can't be used once this controller is disposed.
    final api = _ref.read(apiClientProvider);
    final cache = _ref.read(localCacheProvider);

    if (state is! ResData<T>) {
      final cached = await _readCache(cache);
      if (!mounted) return;
      state = cached == null ? ResLoading<T>() : ResData(cached);
    }
    if (!force) {
      final current = state;
      final at = current is ResData<T> ? current.loaded.syncedAt : null;
      if (at != null && DateTime.now().difference(at) < freshFor) return;
    }

    var result = await _fetch(api);
    if (!mounted) return;
    if (result case ApiUnavailable(retryable: true)) {
      await Future<void>.delayed(_retryDelay);
      if (!mounted) return;
      result = await _fetch(api);
      if (!mounted) return;
    }

    _failedAt = result is ApiOk ? null : DateTime.now();
    switch (result) {
      case ApiOk(data: (final data, final raw)):
        await _show(cache, data, raw);
      case ApiUnauthorized():
        state = ResError<T>('Session ended. Please log in again.',
            unauthorized: true);
      case ApiSessionExpired():
        _keepCopy('Your UCAM session expired', sessionExpired: true);
      case ApiUnavailable(:final message):
        _keepCopy(message);
    }
  }

  /// Take over live data that arrived another way.
  void seed(Map<String, dynamic> raw) {
    try {
      _show(_ref.read(localCacheProvider), parse(raw), raw);
    } catch (_) {/* unreadable: it is fetched as usual */}
  }

  Future<void> _show(LocalCache cache, T data, Map<String, dynamic> raw) async {
    state = ResData(Loaded(data, Freshness.live, DateTime.now()));
    try {
      await cache.put(resource, raw, shared: shared);
    } catch (_) {/* storage full or blocked: the live data is on screen */}
  }

  Future<ApiResult<(T, Map<String, dynamic>)>> _fetch(ApiClient api) async {
    (T, Map<String, dynamic>) read(dynamic json) {
      final raw = json as Map<String, dynamic>;
      return (parse(raw), raw);
    }

    if (siteFile case final file?) {
      final result = await api.getSiteJson(file, read);
      if (result is ApiOk) return result;
    }
    return api.getJson(path, read, auth: !shared);
  }

  /// The on-device copy, or null. An unreadable one is removed.
  Future<Loaded<T>?> _readCache(LocalCache cache) async {
    try {
      final entry = await cache.get(resource, shared: shared);
      if (entry == null) return null;
      return Loaded(parse(entry.data), Freshness.cached, entry.fetchedAt);
    } catch (_) {
      try {
        await cache.remove(resource, shared: shared);
      } catch (_) {/* it will be overwritten by the next load */}
      return null;
    }
  }

  void _keepCopy(String reason, {bool sessionExpired = false}) {
    final current = state;
    state = current is ResData<T>
        ? ResData(
            Loaded(
                current.loaded.data, Freshness.cached, current.loaded.syncedAt),
            sessionExpired: sessionExpired,
            staleReason: reason,
          )
        : ResError<T>(reason);
  }
}

typedef ResourceProvider<T>
    = StateNotifierProvider<ResourceController<T>, ResourceState<T>>;

/// A resource of the signed-in student; starts over when the session changes.
ResourceProvider<T> _studentResource<T>(
  String resource,
  String path,
  T Function(Map<String, dynamic>) parse, {
  Duration freshFor = const Duration(minutes: 15),
}) =>
    StateNotifierProvider((ref) {
      ref.watch(sessionEpochProvider);
      return ResourceController<T>(ref,
          resource: resource, path: path, parse: parse, freshFor: freshFor);
    });

final homeProvider = _studentResource(
    'home', '/student/home', HomeSummary.fromJson,
    freshFor: const Duration(minutes: 30));

// Published grades change at most a few times a trimester.
final resultsProvider = _studentResource(
    'results', '/student/results', ResultsData.fromJson,
    freshFor: const Duration(minutes: 30));

// Updated after every class.
final attendanceProvider = _studentResource(
    'attendance', '/student/attendance', AttendanceData.fromJson,
    freshFor: const Duration(minutes: 10));

final noticesProvider =
    _studentResource('notices', '/student/notices', NoticesData.fromJson);

// Changes only at the end of a trimester.
final courseHistoryProvider = _studentResource(
    'course_history', '/student/course-history', CourseHistoryData.fromJson,
    freshFor: const Duration(hours: 1));

final billProvider =
    _studentResource('bill', '/student/bill', BillData.fromJson);

final advisingProvider =
    _studentResource('advising', '/student/advising', AdvisingData.fromJson);

/// This trimester's teachers.
final facultyProvider = _studentResource(
    'faculty', '/student/faculty', FacultyData.fromJson,
    freshFor: const Duration(hours: 12));

/// Every course and section on offer. Rebuilt once per trimester, and ~0.5 MB,
/// so the copy is kept for a long time.
final sectionCatalogProvider = StateNotifierProvider<
    ResourceController<SectionCatalogData>,
    ResourceState<SectionCatalogData>>((ref) {
  return ResourceController(ref,
      resource: 'section_catalog',
      path: '/catalog/sections',
      parse: SectionCatalogData.fromJson,
      freshFor: const Duration(hours: 12),
      shared: true,
      siteFile: 'data/section_catalog.json');
});

/// UIU's academic calendar. Loads itself as soon as anything watches it.
final academicCalendarProvider = StateNotifierProvider<
    ResourceController<AcademicCalendarData>,
    ResourceState<AcademicCalendarData>>((ref) {
  return ResourceController(ref,
      resource: 'academic_calendar',
      path: '/calendar/academic',
      parse: AcademicCalendarData.fromJson,
      freshFor: const Duration(hours: 12),
      shared: true)
    ..ensureLoaded();
});

/// Something of the signed-in student that is loaded once per session. It goes
/// with the session: watching the epoch would not do, since Riverpod hands out the
/// old value, here another student's, until the new one has arrived.
AutoDisposeFutureProvider<T> studentFuture<T>(
        Future<T> Function(Ref ref) load) =>
    FutureProvider.autoDispose((ref) {
      _keepForSession(ref);
      return load(ref);
    });

/// The same for things that have a key.
AutoDisposeFutureProviderFamily<T, Key> studentFutureFamily<T, Key>(
        Future<T> Function(Ref ref, Key key) load) =>
    FutureProvider.autoDispose.family((ref, key) {
      _keepForSession(ref);
      return load(ref, key);
    });

void _keepForSession(Ref ref) {
  if (ref.read(tokenProvider) == null) return;
  final link = ref.keepAlive();
  ref.listen(sessionEpochProvider, (_, __) => link.close());
}

/// GET for the providers below: throws an [ApiException] whose message can be
/// shown as is.
Future<T> _get<T>(Ref ref, String path, T Function(dynamic json) parse,
    {bool auth = true}) async {
  final result =
      await ref.read(apiClientProvider).getJson(path, parse, auth: auth);
  return result.orThrow;
}

List<TrimesterOption> _options(dynamic json) =>
    readList(json as List, TrimesterOption.fromJson);

/// Published exam-routine links (Google Sheets) by program.
final examRoutineProvider = studentFuture((ref) => _get(
    ref,
    '/student/exam-routine',
    (j) => ExamRoutineData.fromJson(j as Map<String, dynamic>)));

/// What those sheets say: the exam day and slot of each course.
final examSlotsProvider = studentFuture((ref) => _get(
    ref,
    '/student/exam-slots',
    (j) => ExamSlotsData.fromJson(j as Map<String, dynamic>)));

/// Public UIU notices, by page number.
final uiuNoticesProvider = FutureProvider.family<UiuNoticesData, int>(
    (ref, page) => _get(ref, '/calendar/notices/uiu?page=$page',
        (j) => UiuNoticesData.fromJson(j as Map<String, dynamic>),
        auth: false));

// Marks load in steps — trimesters with the courses of the latest, then each
// course's marks, then what its own page shows — and stay loaded for the session.

final marksOverviewProvider = studentFuture((ref) => _get(ref, '/student/marks',
    (j) => MarksOverview.fromJson(j as Map<String, dynamic>)));

final markCoursesProvider =
    studentFutureFamily<List<TrimesterOption>, String>((ref, trimester) async {
  final overview = await ref.watch(marksOverviewProvider.future);
  if (trimester == overview.selected) return overview.courses;
  return _get(
      ref,
      '/student/marks/courses'
      '?trimester=${Uri.encodeQueryComponent(trimester)}',
      _options);
});

typedef MarkCourseKey = ({String trimester, String course});

/// One course's marks. Null = none entered yet.
final markCourseProvider = studentFutureFamily<CourseMarks?, MarkCourseKey>(
    (ref, key) => _get(
        ref,
        '/student/marks/course'
        '?trimester=${Uri.encodeQueryComponent(key.trimester)}'
        '&course=${Uri.encodeQueryComponent(key.course)}',
        (j) => j == null
            ? null
            : CourseMarks.fromJson(j as Map<String, dynamic>)));

/// One course's class standing, attendance dates, class times and teacher.
final courseDetailsProvider =
    studentFutureFamily<CourseDetails, MarkCourseKey>((ref, key) => _get(
        ref,
        '/student/marks/details'
        '?trimester=${Uri.encodeQueryComponent(key.trimester)}'
        '&course=${Uri.encodeQueryComponent(key.course)}',
        (j) => CourseDetails.fromJson(j as Map<String, dynamic>)));

/// The rooms and teachers of this trimester's courses.
final classTimesProvider = studentFuture((ref) => _get(ref,
    '/student/class-times', (j) => readList(j as List, CourseTimes.fromJson)));

/// A teacher's classes, counselling hours and rooms, by their id.
final facultyWeekProvider = studentFutureFamily<FacultyWeek, String>(
    (ref, id) => _get(ref, '/student/faculty/${Uri.encodeComponent(id)}',
        (j) => FacultyWeek.fromJson(j as Map<String, dynamic>)));

/// The student's profile photo, proxied through the backend. Null while loading
/// or when there is none.
///
/// Watches only whether a photo exists, so refreshing the home data doesn't
/// reload the image.
final avatarProvider = studentFuture<List<int>?>((ref) async {
  final hasPhoto =
      ref.watch(homeProvider.select((s) => s.dataOrNull?.photoUrl != null));
  if (!hasPhoto) return null;
  return ref.read(apiClientProvider).getBytes('/student/avatar');
});
