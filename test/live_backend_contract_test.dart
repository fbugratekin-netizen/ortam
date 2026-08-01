import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/core/config/link_config.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';

void main() {
  group('0.15 live backend contracts', () {
    test('invite links are token-only public URLs', () {
      final friend = LinkConfig.friendInvite('AB C/12');
      final duo = LinkConfig.duoInvite('DUO 44');

      expect(friend, contains('/friend-invite/AB%20C%2F12'));
      expect(duo, contains('/join/duo/DUO%2044'));
      expect(friend, isNot(contains('?inviter=')));
      expect(duo, isNot(contains('?inviter=')));
      expect(friend, isNot(contains('/#/')));
      expect(duo, isNot(contains('/#/')));
    });

    test('chat participant ids survive local serialization', () {
      final room = ChatRoomRecord(
        id: 'room-1',
        title: 'Gerçek oda',
        mode: 'Tekli',
        kind: ChatRoomKind.single,
        sourceId: 'source-1',
        isMember: true,
        isActive: true,
        isDeleted: false,
        isArchived: false,
        participantNames: const ['Sen', 'Ayşe'],
        participantIds: const ['user-a', 'user-b'],
        messages: const [],
        updatedAtEpoch: 10,
      );

      final restored = ChatRoomRecord.fromJson(room.toJson());
      expect(restored.participantIds, const ['user-a', 'user-b']);
      expect(restored.participantNames, const ['Sen', 'Ayşe']);
    });

    test('backend parsers normalize Supabase values', () {
      final parsed = BackendParsers.dateTime('2026-07-31T18:00:00Z');
      expect(parsed, isNotNull);
      expect(BackendParsers.integer(4.8), 4);
      expect(BackendParsers.string('  ORTAM  '), 'ORTAM');
      expect(BackendParsers.boolean(true), isTrue);
    });

    test('migration keeps request-based friendship and valid upsert indexes',
        () {
      final migration = File(
        'supabase/migrations/0010_live_social_backend.sql',
      ).readAsStringSync();

      expect(migration, contains('request_friendship_from_invite'));
      expect(
        migration,
        contains('revoke execute on function public.accept_friend_invite'),
      );
      expect(
        migration,
        contains('create unique index conversations_conversation_key_unique'),
      );
      expect(
        migration,
        isNot(contains('where conversation_key is not null;')),
      );
      expect(migration, contains('send_friend_request'));
      expect(migration, contains('respond_friend_request'));
      expect(migration, contains('friend_request_blocked'));
      expect(migration, contains('join_public_plan'));
      expect(migration, contains('leave_plan'));
      expect(migration, contains('request_plan_join'));
      expect(migration, contains('moderate_plan_member'));
      expect(migration, contains('send_conversation_message'));
      expect(migration, contains('message_blocked'));
    });
  });
}
