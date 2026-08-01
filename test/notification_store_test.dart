import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/notifications/data/local_notification_store.dart';
import 'package:ortam_app/features/notifications/domain/app_notification.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('welcome notification is persistent and can be marked read', () async {
    SharedPreferences.setMockInitialValues({});

    final notifications = await LocalNotificationStore.load();
    expect(notifications, hasLength(1));
    expect(notifications.single.title, contains('hoş geldin'));
    expect(notifications.single.isPersistent, isTrue);
    expect(notifications.single.kind, AppNotificationKind.system);
    expect(notifications.single.actionRoute, isNull);
    expect(await LocalNotificationStore.unreadCount(), 1);

    await LocalNotificationStore.markAllRead();
    expect(await LocalNotificationStore.unreadCount(), 0);
  });

  test('persistent notifications survive delete and clear all', () async {
    SharedPreferences.setMockInitialValues({});

    final welcome = (await LocalNotificationStore.load()).single;
    await LocalNotificationStore.deleteById(welcome.id);
    expect(await LocalNotificationStore.load(), hasLength(1));

    await LocalNotificationStore.save([
      welcome,
      AppNotification(
        id: 'temporary',
        title: 'Geçici',
        body: 'Silinebilir',
        createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
      ),
    ]);
    await LocalNotificationStore.clearAllForCurrentUser();
    final afterClear = await LocalNotificationStore.load();
    expect(afterClear, hasLength(1));
    expect(afterClear.single.id, 'welcome');
  });

  test('saved event reminder is pinned above welcome and has countdown',
      () async {
    SharedPreferences.setMockInitialValues({});
    await LocalNotificationStore.load();

    final target = DateTime.now().add(const Duration(hours: 2));
    await LocalNotificationStore.upsertEventReminder(
      eventId: 'event_1',
      title: 'Etkinlik',
      body: 'Beach Park',
      startsAtEpoch: target.millisecondsSinceEpoch,
    );

    final items = await LocalNotificationStore.load();
    expect(items.first.kind, AppNotificationKind.eventReminder);
    expect(items.first.isPersistent, isTrue);
    expect(items.first.countdownTargetEpoch, target.millisecondsSinceEpoch);

    await LocalNotificationStore.removeEventReminder('event_1');
    final afterRemove = await LocalNotificationStore.load();
    expect(afterRemove.any((item) => item.id == 'event_event_1'), isFalse);
    expect(afterRemove.single.id, 'welcome');
  });

  test('event reminders are ordered by nearest start time', () async {
    SharedPreferences.setMockInitialValues({});
    await LocalNotificationStore.load();

    final now = DateTime.now();
    await LocalNotificationStore.upsertEventReminder(
      eventId: 'later',
      title: 'Daha sonra',
      body: 'Lara',
      startsAtEpoch: now.add(const Duration(hours: 5)).millisecondsSinceEpoch,
    );
    await LocalNotificationStore.upsertEventReminder(
      eventId: 'sooner',
      title: 'Daha yakın',
      body: 'Konyaaltı',
      startsAtEpoch: now.add(const Duration(hours: 1)).millisecondsSinceEpoch,
    );

    final items = await LocalNotificationStore.load();
    expect(items[0].id, 'event_sooner');
    expect(items[1].id, 'event_later');
    expect(items.last.id, 'welcome');
  });

  test('legacy notifications migrate without duplicating welcome', () async {
    SharedPreferences.setMockInitialValues({
      'app_notifications_v1': jsonEncode([
        {
          'id': 'welcome',
          'title': 'Eski hoş geldin',
          'body': 'Eski',
          'createdAtEpoch': 1,
          'isRead': true,
        },
        {
          'id': 'real_activity',
          'title': 'Plan güncellendi',
          'body': 'Gerçek kullanıcı bildirimi',
          'createdAtEpoch': 2,
          'isRead': false,
        },
      ]),
    });

    final items = await LocalNotificationStore.load();
    expect(items.where((item) => item.id == 'welcome'), hasLength(1));
    expect(items.any((item) => item.id == 'real_activity'), isTrue);
  });
}
