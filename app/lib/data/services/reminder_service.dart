import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart';
import 'package:votidien/domain/models/reminder.dart';

const _channelId = 'rappels';
const _channelName = 'Rappels';
const _androidIcon = '@drawable/ic_notification';

/// The system refuses a time already gone. Programming a whole list takes a
/// moment, so a reminder due sooner than this is left out.
const _leeway = Duration(seconds: 30);

/// The notifications of this phone. They are programmed here and nowhere else:
/// no token exists, so nothing can be tied to a voter.
class ReminderService {
  ReminderService({
    required this._plugin,
    this._now = DateTime.now,
  });

  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function() _now;

  /// `initialize` only needs to run once.
  Future<void>? _ready;

  /// The system asks later, and only if the person turns the reminders on.
  Future<void> _initialize() {
    return _ready ??= _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_androidIcon),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  /// Shows the question of the system, and gives the answer.
  Future<bool> requestPermission() async {
    await _initialize();
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final granted =
        await ios?.requestPermissions(alert: true, sound: true) ??
        await android?.requestNotificationsPermission();
    return granted ?? false;
  }

  /// Replaces every reminder of the phone. Inexact on Android: exact alarms
  /// need a permission that a daily reminder does not justify.
  Future<void> replaceAll(List<Reminder> reminders) async {
    await cancelAll();
    final earliest = _now().add(_leeway);
    final coming = reminders.where((reminder) => reminder.at.isAfter(earliest));
    for (final (index, reminder) in coming.indexed) {
      await _plugin.zonedSchedule(
        id: index,
        title: reminder.kind.title,
        body: reminder.kind.body,
        scheduledDate: TZDateTime.from(reminder.at, UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(_channelId, _channelName),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  Future<void> cancelAll() async {
    await _initialize();
    await _plugin.cancelAll();
  }
}
