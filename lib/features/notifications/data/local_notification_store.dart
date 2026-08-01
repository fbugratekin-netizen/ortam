import 'dart:async';
import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/notifications/data/live_notification_store.dart';
import 'package:ortam_app/features/notifications/domain/app_notification.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalNotificationStore {
  static final StreamController<void> _changes =
      StreamController<void>.broadcast();

  static Stream<void> get changes => _changes.stream;

  static void notifyExternalChange() => _changes.add(null);

  static const storageKey = 'app_notifications_v3';
  static const initializedKey = 'app_notifications_initialized_v3';
  static const _legacyStorageKeys = [
    'app_notifications_v2',
    'app_notifications_v1',
  ];

  static List<AppNotification> _welcomeSeed() => [
        AppNotification(
          id: 'welcome',
          title: 'ORTAM’a hoş geldin',
          body:
              'Tekli, Duo, Uni ve Semt alanlarını keşfedebilir; güvenli bir şekilde yeni insanlarla tanışabilirsin.',
          createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
          kind: AppNotificationKind.system,
          isPersistent: true,
        ),
      ];

  static Future<List<AppNotification>> load() async {
    if (await BackendMode.isLive()) {
      return _sort(
        (await LiveNotificationStore.load()).map(_normalize).toList(),
      );
    }
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final initialized = storage.getBool(initializedKey) ?? false;
    final encoded = storage.getString(storageKey);
    if (!initialized && encoded == null) {
      final migrated = <AppNotification>[];
      for (final key in _legacyStorageKeys) {
        migrated.addAll(_decode(storage.getString(key)));
      }
      final unique = <String, AppNotification>{};
      for (final item in migrated) {
        if (item.id == 'welcome') continue;
        unique[item.id] = _normalize(item);
      }
      final initial = [...unique.values, ..._welcomeSeed()];
      await save(initial);
      return _sort(initial);
    }
    if (encoded == null || encoded.isEmpty) return const [];
    final normalized = _decode(encoded).map(_normalize).toList();
    return _sort(normalized);
  }

  static AppNotification _normalize(AppNotification item) {
    if (item.id == 'welcome' || item.kind == AppNotificationKind.system) {
      return item.copyWith(
        kind: AppNotificationKind.system,
        isPersistent: true,
        clearActionRoute: true,
        actionState: NotificationActionState.none,
      );
    }
    return item;
  }

  static List<AppNotification> _decode(String? encoded) {
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (item) => AppNotification.fromJson(
              Map<String, Object?>.from(item),
            ),
          )
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Future<int> unreadCount() async {
    if (await BackendMode.isLive()) {
      return (await load()).where((item) => !item.isRead).length;
    }
    final items = await load();
    return items.where((item) => !item.isRead).length;
  }

  static Future<void> markAllRead() async {
    if (await BackendMode.isLive()) {
      await LiveNotificationStore.markAllRead();
      notifyExternalChange();
      return;
    }
    final items = await load();
    await save(items.map((item) => item.copyWith(isRead: true)).toList());
  }

  static Future<void> deleteById(String id) async {
    if (await BackendMode.isLive()) {
      if (id == 'welcome') return;
      await LiveNotificationStore.deleteById(id);
      notifyExternalChange();
      return;
    }
    final items = [...await load()];
    final target = items.where((item) => item.id == id).firstOrNull;
    if (target?.isPersistent == true) return;
    items.removeWhere((item) => item.id == id);
    await save(items);
  }

  static Future<void> clearAllForCurrentUser() async {
    if (await BackendMode.isLive()) {
      await LiveNotificationStore.clearAllForCurrentUser();
      notifyExternalChange();
      return;
    }
    final persistent = (await load())
        .where((item) => item.isPersistent)
        .toList(growable: false);
    await save(persistent);
  }

  static Future<void> upsertFriendRequest({
    required String requestId,
    required String actorUserId,
    required String actorName,
  }) async {
    final items = [...await load()]
      ..removeWhere((item) => item.id == 'friend_request_$requestId');
    items.add(
      AppNotification(
        id: 'friend_request_$requestId',
        title: 'Arkadaşlık isteği',
        body: '$actorName sana arkadaşlık isteği gönderdi.',
        createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
        kind: AppNotificationKind.friendRequest,
        requestId: requestId,
        actorUserId: actorUserId,
        actorName: actorName,
        actionState: NotificationActionState.pending,
      ),
    );
    await save(items);
  }

  static Future<void> upsertPlanJoinRequest({
    required String requestId,
    required String planId,
    required String planTitle,
    required String actorUserId,
    required String actorName,
  }) async {
    final items = [...await load()]
      ..removeWhere((item) => item.id == 'plan_request_$requestId');
    items.add(
      AppNotification(
        id: 'plan_request_$requestId',
        title: 'Planına katılmak istiyor',
        body: '$actorName, “$planTitle” planına katılmak için istek gönderdi.',
        createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
        kind: AppNotificationKind.planJoinRequest,
        requestId: requestId,
        actorUserId: actorUserId,
        actorName: actorName,
        referenceId: planId,
        actionState: NotificationActionState.pending,
      ),
    );
    await save(items);
  }

  static Future<void> resolveAction({
    required String notificationId,
    required bool accepted,
    required String acceptedTitle,
    required String acceptedBody,
    required String declinedTitle,
    required String declinedBody,
  }) async {
    if (await BackendMode.isLive()) {
      await LiveNotificationStore.resolveAction(
        notificationId: notificationId,
        accepted: accepted,
      );
      notifyExternalChange();
      return;
    }
    final items = [...await load()];
    final index = items.indexWhere((item) => item.id == notificationId);
    if (index == -1) return;
    items[index] = items[index].copyWith(
      title: accepted ? acceptedTitle : declinedTitle,
      body: accepted ? acceptedBody : declinedBody,
      isRead: true,
      actionState: accepted
          ? NotificationActionState.accepted
          : NotificationActionState.declined,
    );
    await save(items);
  }

  static Future<void> upsertEventReminder({
    required String eventId,
    required String title,
    required String body,
    required int startsAtEpoch,
  }) async {
    if (await BackendMode.isLive()) {
      await LiveNotificationStore.upsertEventReminder(
        eventId: eventId,
        title: title,
        startsAtEpoch: startsAtEpoch,
        route: '/events',
      );
      notifyExternalChange();
      return;
    }
    final items = [...await load()]
      ..removeWhere((item) => item.id == 'event_$eventId');
    items.add(
      AppNotification(
        id: 'event_$eventId',
        title: title,
        body: body,
        createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
        kind: AppNotificationKind.eventReminder,
        isPersistent: true,
        countdownTargetEpoch: startsAtEpoch,
        actionRoute: '/events',
      ),
    );
    await save(items);
  }

  static Future<void> removeEventReminder(String eventId) async {
    if (await BackendMode.isLive()) {
      await LiveNotificationStore.removeEventReminder(eventId);
      notifyExternalChange();
      return;
    }
    final items = [...await load()]
      ..removeWhere((item) => item.id == 'event_$eventId');
    await save(items);
  }

  static Future<void> save(List<AppNotification> items) async {
    final storage = await SharedPreferences.getInstance();
    final normalized = items.map(_normalize).toList(growable: false);
    final saved = await storage.setString(
      storageKey,
      jsonEncode(_sort(normalized).map((item) => item.toJson()).toList()),
    );
    if (!saved) throw StateError('Bildirimler kaydedilemedi.');
    await storage.setBool(initializedKey, true);
    for (final key in _legacyStorageKeys) {
      await storage.remove(key);
    }
    notifyExternalChange();
  }

  static List<AppNotification> _sort(List<AppNotification> source) {
    final items = [...source];
    items.sort((a, b) {
      final aHasAction = a.hasPendingAction;
      final bHasAction = b.hasPendingAction;
      if (aHasAction && !bHasAction) return -1;
      if (bHasAction && !aHasAction) return 1;
      final aIsEvent = a.kind == AppNotificationKind.eventReminder;
      final bIsEvent = b.kind == AppNotificationKind.eventReminder;
      if (aIsEvent && !bIsEvent) return -1;
      if (bIsEvent && !aIsEvent) return 1;
      if (aIsEvent && bIsEvent) {
        final aTarget = a.countdownTargetEpoch ?? 0;
        final bTarget = b.countdownTargetEpoch ?? 0;
        final byStart = aTarget.compareTo(bTarget);
        if (byStart != 0) return byStart;
      }
      if (a.isPersistent && !b.isPersistent) return -1;
      if (b.isPersistent && !a.isPersistent) return 1;
      return b.createdAtEpoch.compareTo(a.createdAtEpoch);
    });
    return items;
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(storageKey);
    await storage.remove(initializedKey);
    for (final key in _legacyStorageKeys) {
      await storage.remove(key);
    }
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    if (!iterator.moveNext()) return null;
    return iterator.current;
  }
}
