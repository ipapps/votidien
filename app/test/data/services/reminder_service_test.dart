import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/timezone.dart';
import 'package:votidien/data/services/reminder_service.dart';
import 'package:votidien/domain/models/reminder.dart';

class MockPlugin extends Mock implements FlutterLocalNotificationsPlugin {}

class MockIos extends Mock implements IOSFlutterLocalNotificationsPlugin {}

class MockAndroid extends Mock
    implements AndroidFlutterLocalNotificationsPlugin {}

void main() {
  late MockPlugin plugin;
  late MockIos ios;
  late MockAndroid android;
  late ReminderService service;

  final reminder = Reminder(
    at: DateTime.utc(2027, 1, 13, 7),
    kind: ReminderKind.voteOpens,
  );

  setUpAll(() {
    registerFallbackValue(const InitializationSettings());
    registerFallbackValue(const NotificationDetails());
    registerFallbackValue(TZDateTime.utc(2027));
    registerFallbackValue(AndroidScheduleMode.inexact);
  });

  void onlyIos() {
    when(
      () => plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >(),
    ).thenReturn(ios);
    when(
      () => plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >(),
    ).thenReturn(null);
  }

  void onlyAndroid() {
    when(
      () => plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >(),
    ).thenReturn(null);
    when(
      () => plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >(),
    ).thenReturn(android);
  }

  setUp(() {
    plugin = MockPlugin();
    ios = MockIos();
    android = MockAndroid();
    service = ReminderService(
      plugin: plugin,
      now: () => DateTime.utc(2027, 1, 12, 20),
    );
    when(
      () => plugin.initialize(settings: any(named: 'settings')),
    ).thenAnswer((_) async => true);
    when(plugin.cancelAll).thenAnswer((_) async {});
    when(
      () => plugin.zonedSchedule(
        id: any(named: 'id'),
        scheduledDate: any(named: 'scheduledDate'),
        notificationDetails: any(named: 'notificationDetails'),
        androidScheduleMode: any(named: 'androidScheduleMode'),
        title: any(named: 'title'),
        body: any(named: 'body'),
      ),
    ).thenAnswer((_) async {});
  });

  test('the system is not asked anything at startup', () async {
    await service.cancelAll();

    final settings =
        verify(
              () => plugin.initialize(settings: captureAny(named: 'settings')),
            ).captured.single
            as InitializationSettings;
    expect(settings.iOS?.requestAlertPermission, isFalse);
    expect(settings.iOS?.requestBadgePermission, isFalse);
    expect(settings.iOS?.requestSoundPermission, isFalse);
  });

  test('initializes only once', () async {
    await service.cancelAll();
    await service.cancelAll();

    verify(
      () => plugin.initialize(settings: any(named: 'settings')),
    ).called(1);
  });

  group('permission', () {
    test('asks iOS for alerts and sounds', () async {
      onlyIos();
      when(
        () => ios.requestPermissions(alert: true, sound: true),
      ).thenAnswer((_) async => true);

      expect(await service.requestPermission(), isTrue);
    });

    test('initializes before asking', () async {
      onlyIos();
      final initialized = Completer<bool>();
      when(
        () => plugin.initialize(settings: any(named: 'settings')),
      ).thenAnswer((_) => initialized.future);
      when(
        () => ios.requestPermissions(alert: true, sound: true),
      ).thenAnswer((_) async => true);

      final granted = service.requestPermission();
      await pumpEventQueue();
      verifyNever(() => ios.requestPermissions(alert: true, sound: true));

      initialized.complete(true);
      expect(await granted, isTrue);
      verify(() => ios.requestPermissions(alert: true, sound: true)).called(1);
    });

    test('keeps the refusal of iOS', () async {
      onlyIos();
      when(
        () => ios.requestPermissions(alert: true, sound: true),
      ).thenAnswer((_) async => false);

      expect(await service.requestPermission(), isFalse);
    });

    test('asks Android', () async {
      onlyAndroid();
      when(
        android.requestNotificationsPermission,
      ).thenAnswer((_) async => true);

      expect(await service.requestPermission(), isTrue);
    });

    test('no answer means no', () async {
      onlyAndroid();
      when(
        android.requestNotificationsPermission,
      ).thenAnswer((_) async => null);

      expect(await service.requestPermission(), isFalse);
    });
  });

  test('replaces every reminder, with its time and its text', () async {
    await service.replaceAll([reminder, reminder]);

    verifyInOrder([
      plugin.cancelAll,
      () => plugin.zonedSchedule(
        id: 0,
        title: ReminderKind.voteOpens.title,
        body: ReminderKind.voteOpens.body,
        scheduledDate: TZDateTime.utc(2027, 1, 13, 7),
        notificationDetails: any(named: 'notificationDetails'),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      ),
      () => plugin.zonedSchedule(
        id: 1,
        title: ReminderKind.voteOpens.title,
        body: ReminderKind.voteOpens.body,
        scheduledDate: TZDateTime.utc(2027, 1, 13, 7),
        notificationDetails: any(named: 'notificationDetails'),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      ),
    ]);
  });

  test('the last reminder rings with its own text', () async {
    final last = Reminder(
      at: DateTime.utc(2027, 1, 13, 7),
      kind: ReminderKind.voteOpens,
      last: true,
    );

    await service.replaceAll([last]);

    verify(
      () => plugin.zonedSchedule(
        id: 0,
        title: last.title,
        body: last.body,
        scheduledDate: TZDateTime.utc(2027, 1, 13, 7),
        notificationDetails: any(named: 'notificationDetails'),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      ),
    ).called(1);
  });

  test('a reminder due within seconds is left out, not refused', () async {
    final soon = Reminder(
      at: DateTime.utc(2027, 1, 12, 20, 0, 30),
      kind: ReminderKind.dayResults,
    );
    final past = Reminder(
      at: DateTime.utc(2027, 1, 12, 19),
      kind: ReminderKind.dayResults,
    );

    await service.replaceAll([soon, past, reminder]);

    final dates = verify(
      () => plugin.zonedSchedule(
        id: any(named: 'id'),
        title: any(named: 'title'),
        body: any(named: 'body'),
        scheduledDate: captureAny(named: 'scheduledDate'),
        notificationDetails: any(named: 'notificationDetails'),
        androidScheduleMode: any(named: 'androidScheduleMode'),
      ),
    ).captured;
    expect(dates, [TZDateTime.utc(2027, 1, 13, 7)]);
  });

  test('a reminder 31 seconds away is kept', () async {
    final soon = Reminder(
      at: DateTime.utc(2027, 1, 12, 20, 0, 31),
      kind: ReminderKind.dayResults,
    );

    await service.replaceAll([soon]);

    verify(
      () => plugin.zonedSchedule(
        id: 0,
        title: any(named: 'title'),
        body: any(named: 'body'),
        scheduledDate: TZDateTime.utc(2027, 1, 12, 20, 0, 31),
        notificationDetails: any(named: 'notificationDetails'),
        androidScheduleMode: any(named: 'androidScheduleMode'),
      ),
    ).called(1);
  });
}
