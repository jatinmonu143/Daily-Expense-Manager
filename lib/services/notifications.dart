import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/queries.dart';
import '../domain/ledger.dart';
import '../domain/schedules.dart';

const channels = {
  'daily': 'Daily Expense Reminders',
  'bill': 'Bills and Recurring Expenses',
  'budget': 'Budget Alerts',
  'custom': 'Custom Reminders',
};

abstract interface class Alerts {
  Future<bool> request();
  Future<bool> sync(
    LedgerView view,
    List<RowData> outgoing, {
    bool clear = false,
  });
}

class AndroidAlerts implements Alerts {
  final plugin = FlutterLocalNotificationsPlugin();
  AndroidFlutterLocalNotificationsPlugin get android => plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()!;
  void Function(String)? onTap;
  String? initial;
  bool ready = false;
  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('wallet'),
        ),
        onDidReceiveNotificationResponse: (response) {
          if (response.payload != null) onTap?.call(response.payload!);
        },
      );
      for (final c in channels.entries) {
        await android.createNotificationChannel(
          AndroidNotificationChannel(c.key, c.value),
        );
      }
      final launch = await plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        initial = launch?.notificationResponse?.payload;
      }
      ready = true;
    } catch (_) {
      ready = false;
    }
  }

  @override
  Future<bool> request() async {
    try {
      return ready && (await android.requestNotificationsPermission() ?? false);
    } catch (_) {
      return false;
    }
  }

  NotificationDetails details(String kind) => NotificationDetails(
    android: AndroidNotificationDetails(
      kind,
      channels[kind]!,
      visibility: NotificationVisibility.private,
    ),
  );
  List<Alarm>? _last;
  String? _zone;
  @override
  Future<bool> sync(
    LedgerView view,
    List<RowData> outgoing, {
    bool clear = false,
  }) async {
    if (!ready) return false;
    try {
      if (clear) {
        await plugin.cancelAll();
        _last = null;
      }
      if (await android.areNotificationsEnabled() != true) {
        await plugin.cancelAllPendingNotifications();
        _last = null;
        return false;
      }
      final zone = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(zone));
      final pending = alarms(
        view.reminders,
        view.bills,
        view.prefs,
        DateTime.now(),
      );
      if (_zone != zone ||
          _last?.length != pending.length ||
          pending.indexed.any((pair) => _last![pair.$1] != pair.$2)) {
        await plugin.cancelAllPendingNotifications();
        for (final a in pending) {
          await plugin.zonedSchedule(
            id: a.id,
            title: a.title,
            body: a.message,
            scheduledDate: tz.TZDateTime.from(a.time, tz.local),
            notificationDetails: details(a.kind),
            payload: a.target,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: switch (a.repeat) {
              'Daily' => DateTimeComponents.time,
              'Weekly' => DateTimeComponents.dayOfWeekAndTime,
              _ => null,
            },
          );
        }
        _zone = zone;
        _last = pending;
      }
      if (view.prefs['budget'] == 'yes') {
        for (final r in outgoing) {
          await plugin.show(
            id: stableId(r.id),
            title: r.title,
            body: r.str('message'),
            notificationDetails: details('budget'),
            payload: '/budget/${r.str('related_entity_id')}',
          );
        }
      }
      return true;
    } catch (_) {
      _last = null;
      return false;
    }
  }
}
