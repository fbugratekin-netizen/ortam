import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/notifications/domain/app_notification.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LiveNotificationStore {
  static RealtimeChannel watch(void Function() onChange) => BackendMode.client
      .channel('notifications-${BackendMode.currentUserId}')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'notifications',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: BackendMode.currentUserId,
        ),
        callback: (_) => onChange(),
      )
      .subscribe();

  static Future<List<AppNotification>> load() async {
    final rows = BackendParsers.rows(
      await BackendMode.client
          .from('notifications')
          .select('id,title,body,type,data,read_at,created_at')
          .eq('user_id', BackendMode.currentUserId)
          .order('created_at', ascending: false),
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  static Future<int> unreadCount() async {
    final rows = BackendParsers.rows(
      await BackendMode.client
          .from('notifications')
          .select('id')
          .eq('user_id', BackendMode.currentUserId)
          .isFilter('read_at', null),
    );
    return rows.length;
  }

  static Future<void> markAllRead() async {
    await BackendMode.client
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('user_id', BackendMode.currentUserId)
        .isFilter('read_at', null);
  }

  static Future<void> deleteById(String id) async {
    final row = await BackendMode.client
        .from('notifications')
        .select('data')
        .eq('id', id)
        .eq('user_id', BackendMode.currentUserId)
        .maybeSingle();
    final data = row?['data'];
    if (data is Map && data['is_persistent'] == true) return;
    await BackendMode.client
        .from('notifications')
        .delete()
        .eq('id', id)
        .eq('user_id', BackendMode.currentUserId);
  }

  static Future<void> clearAllForCurrentUser() async {
    final rows = await BackendMode.client
        .from('notifications')
        .select('id,data')
        .eq('user_id', BackendMode.currentUserId);
    final ids = BackendParsers.rows(rows)
        .where((row) {
          final data = row['data'];
          return data is! Map || data['is_persistent'] != true;
        })
        .map((row) => BackendParsers.string(row['id']))
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    if (ids.isEmpty) return;
    await BackendMode.client.from('notifications').delete().inFilter('id', ids);
  }

  static Future<void> resolveAction({
    required String notificationId,
    required bool accepted,
  }) async {
    final row = await BackendMode.client
        .from('notifications')
        .select('data')
        .eq('id', notificationId)
        .eq('user_id', BackendMode.currentUserId)
        .maybeSingle();
    if (row == null) return;
    final currentData = row['data'];
    final data = currentData is Map
        ? Map<String, dynamic>.from(currentData)
        : <String, dynamic>{};
    data['action_state'] = accepted ? 'accepted' : 'declined';
    await BackendMode.client
        .from('notifications')
        .update({
          'data': data,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', notificationId)
        .eq('user_id', BackendMode.currentUserId);
  }

  static Future<void> upsertEventReminder({
    required String eventId,
    required String title,
    required int startsAtEpoch,
    required String route,
  }) async {
    final existing = await BackendMode.client
        .from('notifications')
        .select('id')
        .eq('user_id', BackendMode.currentUserId)
        .eq('type', 'event_reminder')
        .eq('data->>reference_id', eventId)
        .maybeSingle();
    final payload = {
      'user_id': BackendMode.currentUserId,
      'title': title,
      'body': 'Etkinlik yaklaşınca burada geri sayım görünecek.',
      'type': 'event_reminder',
      'data': {
        'reference_id': eventId,
        'action_route': route,
        'countdown_target_epoch': startsAtEpoch,
        'is_persistent': true,
      },
      'read_at': null,
    };
    if (existing == null) {
      await BackendMode.client.from('notifications').insert(payload);
    } else {
      await BackendMode.client
          .from('notifications')
          .update(payload)
          .eq('id', BackendParsers.string(existing['id']));
    }
  }

  static Future<void> removeEventReminder(String eventId) async {
    await BackendMode.client
        .from('notifications')
        .delete()
        .eq('user_id', BackendMode.currentUserId)
        .eq('type', 'event_reminder')
        .eq('data->>reference_id', eventId);
  }

  static AppNotification _fromRow(Map<String, dynamic> row) {
    final rawData = row['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : const <String, dynamic>{};
    final type = BackendParsers.string(row['type'], 'general');
    return AppNotification(
      id: BackendParsers.string(row['id']),
      title: BackendParsers.string(row['title'], 'Bildirim'),
      body: BackendParsers.string(row['body']),
      createdAtEpoch: BackendParsers.epoch(row['created_at']),
      isRead: row['read_at'] != null,
      kind: _kind(type),
      isPersistent:
          data['is_persistent'] == true || data['isPersistent'] == true,
      countdownTargetEpoch: _optionalInt(
        data['countdown_target_epoch'] ?? data['countdownTargetEpoch'],
      ),
      actionRoute: _safeRoute(
        _optionalString(data['action_route'] ?? data['actionRoute']),
      ),
      requestId: _optionalString(data['request_id'] ?? data['requestId']),
      actorUserId:
          _optionalString(data['actor_user_id'] ?? data['actorUserId']),
      actorName: _optionalString(data['actor_name'] ?? data['actorName']),
      referenceId: _optionalString(data['reference_id'] ?? data['referenceId']),
      actionState: _actionState(
        _optionalString(data['action_state'] ?? data['actionState']),
      ),
    );
  }

  static AppNotificationKind _kind(String type) {
    return switch (type) {
      'system' => AppNotificationKind.system,
      'event_reminder' => AppNotificationKind.eventReminder,
      'friend_request' => AppNotificationKind.friendRequest,
      'plan_join_request' => AppNotificationKind.planJoinRequest,
      _ => AppNotificationKind.general,
    };
  }

  static NotificationActionState _actionState(String? value) {
    return switch (value) {
      'pending' => NotificationActionState.pending,
      'accepted' => NotificationActionState.accepted,
      'declined' => NotificationActionState.declined,
      _ => NotificationActionState.none,
    };
  }

  static int? _optionalInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static String? _optionalString(Object? value) {
    if (value == null || value is Map || value is Iterable) return null;
    final normalized = value.toString().trim();
    return normalized.isEmpty ? null : normalized;
  }

  static String? _safeRoute(String? value) {
    if (value == null || !value.startsWith('/') || value.startsWith('//')) {
      return null;
    }
    const exact = {'/events', '/friends', '/community/open', '/university'};
    const prefixes = {'/plan/', '/chat/room/', '/user/', '/campus-post/'};
    if (exact.contains(value) || prefixes.any(value.startsWith)) return value;
    return null;
  }
}
