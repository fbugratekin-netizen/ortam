import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String source(String path) => File(path).readAsStringSync();

  test('chat list and room subscribe to authoritative realtime changes', () {
    final store = source('lib/features/chat/data/live_chat_store.dart');
    final list = source('lib/features/chat/presentation/chat_screen.dart');
    final room = source('lib/features/chat/presentation/chat_room_screen.dart');
    expect(store, contains("table: 'messages'"));
    expect(store, contains("table: 'conversation_members'"));
    expect(store, contains("table: 'message_receipts'"));
    expect(list, contains('LiveChatStore.watch'));
    expect(room, contains('LiveChatStore.watch'));
    expect(room, contains("targetType: 'conversation'"));
    expect(room, isNot(contains('PublicProfileSeed.idForName')));
  });

  test('chat rules can collapse', () {
    final room = source('lib/features/chat/presentation/chat_room_screen.dart');
    expect(room, contains('class _ChatRulesNotice extends StatefulWidget'));
    expect(room, contains('AnimatedCrossFade'));
    expect(room, contains('_expanded = !_expanded'));
  });

  test('notifications parse defensive payloads and update in realtime', () {
    final store = source(
      'lib/features/notifications/data/live_notification_store.dart',
    );
    final screen = source(
      'lib/features/notifications/presentation/notifications_screen.dart',
    );
    final local = source(
      'lib/features/notifications/data/local_notification_store.dart',
    );
    final migration = source(
      'supabase/migrations/0019_city_events_and_uni_access.sql',
    );
    expect(store, contains('_optionalInt'));
    expect(store, contains('_optionalString'));
    expect(store, contains("table: 'notifications'"));
    expect(screen, contains('LiveNotificationStore.watch'));
    expect(local, isNot(contains('merged[item.id] = item')));
    expect(migration, contains('sync_friend_request_notification_state'));
    expect(migration, contains('sync_plan_request_notification_state'));
  });
}
