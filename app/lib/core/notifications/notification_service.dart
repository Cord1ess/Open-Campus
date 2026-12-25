import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Schedules on-device reminders. Nothing is sent to a server. The plugin has no
/// web support, so every call is a no-op there.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _initialized;

  /// Calendar times are Dhaka times wherever the device is. Bangladesh has a
  /// fixed UTC+6 offset, which spares loading the whole time zone database.
  static final _campusZone = tz.Location(
      'Asia/Dhaka', const [], const [], const [
    tz.TimeZone(Duration(hours: 6), isDst: false, abbreviation: '+06')
  ]);

  /// Runs once, on first use; a failed attempt can be repeated.
  Future<void> _init() async {
    try {
      await (_initialized ??= _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
      ));
    } catch (_) {
      _initialized = null;
      rethrow;
    }
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await _init();
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      return await ios.requestPermissions(
              alert: true, badge: true, sound: true) ??
          false;
    }
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// Schedule a one-off reminder at the campus wall-clock time [when]. [id] must
  /// be stable per event so it can be cancelled or replaced. Returns false
  /// without scheduling when that time has already passed.
  Future<bool> scheduleAt({
    required int id,
    required String title,
    required String body,
    required DateTime when,
  }) async {
    if (kIsWeb) return false;
    final scheduled = tz.TZDateTime(_campusZone, when.year, when.month,
        when.day, when.hour, when.minute, when.second);
    if (!scheduled.isAfter(tz.TZDateTime.now(_campusZone))) return false;
    await _init();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduled,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'oc_calendar',
          'Academic calendar',
          channelDescription: 'Reminders for academic events and deadlines',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
    return true;
  }

  Future<void> cancel(int id) async {
    if (kIsWeb) return;
    await _init();
    await _plugin.cancel(id: id);
  }

  Future<void> cancelAll() async {
    if (kIsWeb) return;
    await _init();
    await _plugin.cancelAll();
  }
}
