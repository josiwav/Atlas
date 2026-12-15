import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

enum ReminderState {
  pending('Pendiente de programación'),
  scheduled('Programado en el dispositivo'),
  denied('El sistema no permite notificaciones'),
  canceled('Cancelado'),
  error('Error al programar');

  const ReminderState(this.label);
  final String label;
}

class ActivityReminder {
  const ActivityReminder(
    this.activityId,
    this.offset,
    this.instant,
    this.state,
  );
  final int activityId;
  final int offset;
  final DateTime instant;
  final ReminderState state;
}

abstract interface class ReminderGateway {
  Future<bool> hasPermission({required bool request});
  Future<void> schedule(int id, DateTime instant);
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

class DeviceReminders implements ReminderGateway {
  final _notifications = FlutterLocalNotificationsPlugin();
  Future<bool?>? _ready;

  bool get _mobile =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _initialize() async {
    if (!_mobile) return;
    await (_ready ??= _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    ));
  }

  @override
  Future<bool> hasPermission({required bool request}) async {
    await _initialize();
    final android = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null && defaultTargetPlatform == TargetPlatform.android) {
      if (await android.areNotificationsEnabled() == true) return true;
      return request && await android.requestNotificationsPermission() == true;
    }
    final ios = _notifications
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null && defaultTargetPlatform == TargetPlatform.iOS) {
      if ((await ios.checkPermissions())?.isAlertEnabled == true) return true;
      return request &&
          await ios.requestPermissions(alert: true, sound: true) == true;
    }
    return false;
  }

  @override
  Future<void> schedule(int id, DateTime instant) async {
    await _initialize();
    await _notifications.zonedSchedule(
      id: id,
      title: 'ATLAS',
      body: 'Tienes un recordatorio académico.',
      scheduledDate: tz.TZDateTime.from(instant, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'atlas_deadlines',
          'Recordatorios académicos',
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (!_mobile) return;
    await _initialize();
    await _notifications.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    if (!_mobile) return;
    await _initialize();
    await _notifications.cancelAll();
  }
}

class EventReminder {
  const EventReminder(this.id, this.offset, this.instant, this.state);

  final int id;
  final int offset;
  final DateTime instant;
  final ReminderState state;
}
