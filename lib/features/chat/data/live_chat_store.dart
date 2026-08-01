import 'package:intl/intl.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LiveChatStore {
  static RealtimeChannel watch(void Function() onChange) => BackendMode.client
      .channel('chat-${BackendMode.currentUserId}')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'messages',
        callback: (_) => onChange(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'conversation_members',
        callback: (_) => onChange(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'message_receipts',
        callback: (_) => onChange(),
      )
      .subscribe();

  static Future<List<ChatRoomRecord>> loadAll() async {
    final userId = BackendMode.currentUserId;
    final membershipRows = BackendParsers.rows(
      await BackendMode.client
          .from('conversation_members')
          .select(
            'conversation_id,left_at,hidden_at,archived_at,presence_visible,joined_at,rejoined_at',
          )
          .eq('user_id', userId),
    );
    if (membershipRows.isEmpty) return const [];

    final conversationIds = membershipRows
        .map((row) => BackendParsers.string(row['conversation_id']))
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (conversationIds.isEmpty) return const [];

    final conversations = BackendParsers.rows(
      await BackendMode.client
          .from('conversations')
          .select(
            'id,type,title,source_type,source_id,is_system,created_at,closed_at',
          )
          .inFilter('id', conversationIds),
    );
    final allMembers = BackendParsers.rows(
      await BackendMode.client
          .from('conversation_members')
          .select('conversation_id,user_id,left_at,presence_visible')
          .inFilter('conversation_id', conversationIds),
    );
    final messageRows = BackendParsers.rows(
      await BackendMode.client
          .from('messages')
          .select(
            'id,client_message_id,conversation_id,sender_id,body,created_at,delivered_at,read_at,deleted_at,deleted_for_everyone_at',
          )
          .inFilter('conversation_id', conversationIds)
          .order('created_at', ascending: true),
    );

    final messageIds = messageRows
        .map((row) => BackendParsers.string(row['id']))
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    final hiddenMessageIds = <String>{};
    final reportedMessageIds = <String>{};
    final receiptsByMessage = <String, List<Map<String, dynamic>>>{};
    if (messageIds.isNotEmpty) {
      final hides = BackendParsers.rows(
        await BackendMode.client
            .from('message_user_hides')
            .select('message_id')
            .eq('user_id', userId)
            .inFilter('message_id', messageIds),
      );
      hiddenMessageIds.addAll(
        hides.map((row) => BackendParsers.string(row['message_id'])),
      );
      final reports = BackendParsers.rows(
        await BackendMode.client
            .from('message_reports')
            .select('message_id')
            .eq('reporter_id', userId)
            .inFilter('message_id', messageIds),
      );
      reportedMessageIds.addAll(
        reports.map((row) => BackendParsers.string(row['message_id'])),
      );
      final receipts = BackendParsers.rows(
        await BackendMode.client
            .from('message_receipts')
            .select('message_id,user_id,delivered_at,read_at')
            .inFilter('message_id', messageIds),
      );
      for (final receipt in receipts) {
        final messageId = BackendParsers.string(receipt['message_id']);
        receiptsByMessage.putIfAbsent(messageId, () => []).add(receipt);
      }
    }

    final profileIds = <String>{};
    for (final member in allMembers) {
      profileIds.add(BackendParsers.string(member['user_id']));
    }
    for (final message in messageRows) {
      profileIds.add(BackendParsers.string(message['sender_id']));
    }
    final profileNames = await _profileNames(profileIds);

    final membershipsByConversation = {
      for (final row in membershipRows)
        BackendParsers.string(row['conversation_id']): row,
    };
    final membersByConversation = <String, List<Map<String, dynamic>>>{};
    for (final member in allMembers) {
      final conversationId = BackendParsers.string(member['conversation_id']);
      membersByConversation.putIfAbsent(conversationId, () => []).add(member);
    }
    final messagesByConversation = <String, List<Map<String, dynamic>>>{};
    for (final message in messageRows) {
      final conversationId = BackendParsers.string(message['conversation_id']);
      messagesByConversation.putIfAbsent(conversationId, () => []).add(message);
    }

    final rooms = <ChatRoomRecord>[];
    for (final conversation in conversations) {
      final id = BackendParsers.string(conversation['id']);
      final membership = membershipsByConversation[id];
      if (membership == null) continue;
      final roomMembers = membersByConversation[id] ?? const [];
      final participantIds = roomMembers
          .map((member) => BackendParsers.string(member['user_id']))
          .where((memberId) => memberId.isNotEmpty)
          .toSet()
          .toList(growable: false);
      final participantNames = participantIds.map((memberId) {
        if (memberId == userId) return 'Sen';
        return profileNames[memberId] ?? 'ORTAM kullanıcısı';
      }).toList(growable: false);
      final roomMessages = (messagesByConversation[id] ?? const []).map((row) {
        final messageId = BackendParsers.string(row['id']);
        final senderId = BackendParsers.string(row['sender_id']);
        final mine = senderId == userId;
        final receipts = receiptsByMessage[messageId] ?? const [];
        final readReceipt = receipts.firstWhereOrNull(
          (receipt) => receipt['read_at'] != null,
        );
        final deliveredReceipt = receipts.firstWhereOrNull(
          (receipt) => receipt['delivered_at'] != null,
        );
        final directRead = BackendParsers.dateTime(row['read_at']);
        final directDelivered = BackendParsers.dateTime(row['delivered_at']);
        final readAt =
            BackendParsers.dateTime(readReceipt?['read_at']) ?? directRead;
        final deliveredAt =
            BackendParsers.dateTime(deliveredReceipt?['delivered_at']) ??
                directDelivered;
        final created =
            BackendParsers.dateTime(row['created_at']) ?? DateTime.now();
        final deletedForEveryone =
            row['deleted_for_everyone_at'] != null || row['deleted_at'] != null;
        return ChatMessage(
          id: messageId,
          senderId: senderId,
          senderName:
              mine ? 'Sen' : profileNames[senderId] ?? 'ORTAM kullanıcısı',
          body: deletedForEveryone ? '' : BackendParsers.string(row['body']),
          time: DateFormat('HH:mm').format(created),
          mine: mine,
          sentAtEpoch: created.millisecondsSinceEpoch,
          clientMessageId: BackendParsers.string(row['client_message_id']).isEmpty
              ? null
              : BackendParsers.string(row['client_message_id']),
          deliveredAtEpoch: deliveredAt?.millisecondsSinceEpoch,
          readAtEpoch: readAt?.millisecondsSinceEpoch,
          deliveryStatus: readAt != null
              ? MessageDeliveryStatus.read
              : deliveredAt != null
                  ? MessageDeliveryStatus.delivered
                  : MessageDeliveryStatus.sent,
          reported: reportedMessageIds.contains(messageId),
          deletedForEveryone: deletedForEveryone,
          deletedForCurrentUser: hiddenMessageIds.contains(messageId),
        );
      }).toList(growable: false);
      final updatedAt = roomMessages.isEmpty
          ? BackendParsers.epoch(conversation['created_at'])
          : roomMessages.last.sentAtEpoch;
      final kind = _kind(
        BackendParsers.string(conversation['source_type']),
        BackendParsers.string(conversation['type']),
        BackendParsers.boolean(conversation['is_system']),
      );
      rooms.add(
        ChatRoomRecord(
          id: id,
          title: BackendParsers.string(
            conversation['title'],
            kind == ChatRoomKind.system ? 'ORTAM' : 'Sohbet',
          ),
          mode: _mode(kind),
          kind: kind,
          sourceId: BackendParsers.string(conversation['source_id'], id),
          isMember: membership['left_at'] == null,
          isActive: membership['left_at'] == null &&
              conversation['closed_at'] == null,
          isDeleted: membership['hidden_at'] != null,
          isArchived: membership['archived_at'] != null,
          presenceVisible:
              BackendParsers.boolean(membership['presence_visible'], true),
          participantNames: participantNames,
          participantIds: participantIds,
          messages: roomMessages,
          updatedAtEpoch: updatedAt,
        ),
      );
    }
    rooms.sort((a, b) => b.updatedAtEpoch.compareTo(a.updatedAtEpoch));
    return rooms;
  }

  static Future<ChatRoomRecord?> loadById(String id) async {
    final rooms = await loadAll();
    for (final room in rooms) {
      if (room.id == id && !room.isDeleted) return room;
    }
    return null;
  }

  static Future<ChatRoomRecord> ensureSingleRoom({
    required String participantId,
    String? matchId,
    String? conversationId,
  }) async {
    var resolvedConversationId = conversationId ?? '';
    Map<String, Object?> row = const {};
    if (resolvedConversationId.isEmpty) {
      if (matchId == null || !_isUuid(matchId)) {
        throw StateError('Karşılıklı onay tamamlanmadan sohbet açılamaz.');
      }
      final raw = await BackendMode.client.rpc(
        'open_approved_single_conversation',
        params: {'target_match_id': matchId},
      );
      row = _firstRow(raw);
      resolvedConversationId = BackendParsers.string(row['conversation_id']);
    }
    if (resolvedConversationId.isEmpty) {
      throw StateError('İki tarafın sohbet onayı henüz tamamlanmadı.');
    }
    return await loadById(resolvedConversationId) ??
        _minimalRoom(
          id: resolvedConversationId,
          title:
              BackendParsers.string(row['participant_name'], 'Tekli eşleşme'),
          kind: ChatRoomKind.single,
          sourceId: BackendParsers.string(row['participant_id'], participantId),
        );
  }

  static Future<ChatRoomRecord> ensureDuoRoom({String? conversationId}) async {
    final supplied = conversationId?.trim() ?? '';
    if (supplied.isNotEmpty) {
      final existing = await loadById(supplied);
      if (existing == null) {
        throw StateError('Duo sohbet üyeliği doğrulanamadı.');
      }
      return existing;
    }
    final raw = await BackendMode.client.rpc('ensure_latest_duo_conversation');
    final row = _firstRow(raw);
    final resolvedConversationId =
        BackendParsers.string(row['conversation_id']);
    if (resolvedConversationId.isEmpty) {
      throw StateError('Kabul edilmiş bir Duo daveti bulunamadı.');
    }
    return await loadById(resolvedConversationId) ??
        _minimalRoom(
          id: resolvedConversationId,
          title: 'Duo eşleşmesi',
          kind: ChatRoomKind.duo,
          sourceId: BackendParsers.string(row['lobby_id']),
        );
  }

  static Future<ChatRoomRecord> ensurePlanRoom(PlanInfo plan) async {
    final raw = await BackendMode.client.rpc(
      'ensure_source_conversation',
      params: {
        'target_source_type': 'plan',
        'target_source_id': plan.id,
        'target_title': plan.title,
        'target_conversation_type': 'neighborhood',
      },
    );
    final conversationId = _scalarString(raw);
    return await loadById(conversationId) ??
        _minimalRoom(
          id: conversationId,
          title: plan.title,
          kind: ChatRoomKind.plan,
          sourceId: plan.id,
        );
  }

  static Future<ChatRoomRecord> joinUniversityRoom({
    required String groupId,
    required String title,
    required ChatRoomKind kind,
  }) async {
    final raw = await BackendMode.client.rpc(
      'join_campus_group_conversation',
      params: {
        'target_group_key': groupId,
        'target_title': title,
        'target_group_type':
            kind == ChatRoomKind.faculty ? 'faculty' : 'community',
      },
    );
    final conversationId = _scalarString(raw);
    return await loadById(conversationId) ??
        _minimalRoom(
          id: conversationId,
          title: title,
          kind: kind,
          sourceId: groupId,
        );
  }

  static Future<ChatRoomRecord> appendMessage(
    String roomId,
    ChatMessage message,
  ) async {
    await BackendMode.client.rpc(
      'send_conversation_message_v2',
      params: {
        'target_conversation_id': roomId,
        'target_client_message_id': message.clientMessageId ?? message.id,
        'message_body': message.body,
      },
    );
    return await loadById(roomId) ??
        (throw StateError('Mesaj gönderildi ancak sohbet yenilenemedi.'));
  }

  static Future<ChatRoomRecord> updateMessageDelivery(
    String roomId,
    String messageId, {
    required MessageDeliveryStatus status,
  }) async {
    final function = status == MessageDeliveryStatus.read
        ? 'mark_message_read'
        : 'mark_message_delivered';
    await BackendMode.client.rpc(
      function,
      params: {'target_message_id': messageId},
    );
    return await loadById(roomId) ?? (throw StateError('Sohbet yenilenemedi.'));
  }

  static Future<ChatRoomRecord> reportMessage(
    String roomId,
    String messageId,
  ) async {
    await BackendMode.client.from('message_reports').insert({
      'reporter_id': BackendMode.currentUserId,
      'message_id': messageId,
      'conversation_id': roomId,
      'reason': 'inappropriate',
    });
    return await loadById(roomId) ?? (throw StateError('Sohbet yenilenemedi.'));
  }

  static Future<ChatRoomRecord> deleteMessageForSelf(
    String roomId,
    String messageId,
  ) async {
    await BackendMode.client.from('message_user_hides').upsert({
      'message_id': messageId,
      'user_id': BackendMode.currentUserId,
    });
    return await loadById(roomId) ?? (throw StateError('Sohbet yenilenemedi.'));
  }

  static Future<ChatRoomRecord> deleteMessageForEveryone(
    String roomId,
    String messageId,
  ) async {
    await BackendMode.client.from('messages').delete().eq('id', messageId);
    return await loadById(roomId) ?? (throw StateError('Sohbet yenilenemedi.'));
  }

  static Future<ChatRoomRecord> leaveRoom(String roomId) async {
    await BackendMode.client.rpc(
      'leave_conversation',
      params: {'target_conversation_id': roomId},
    );
    return await loadById(roomId) ?? (throw StateError('Sohbet yenilenemedi.'));
  }

  static Future<ChatRoomRecord> rejoinRoom(String roomId) async {
    await BackendMode.client.rpc(
      'rejoin_conversation',
      params: {'target_conversation_id': roomId},
    );
    return await loadById(roomId) ?? (throw StateError('Sohbet yenilenemedi.'));
  }

  static Future<ChatRoomRecord> archiveRoom(String roomId) async {
    await BackendMode.client.rpc(
      'archive_conversation',
      params: {'target_conversation_id': roomId},
    );
    return await loadById(roomId) ?? (throw StateError('Sohbet yenilenemedi.'));
  }

  static Future<ChatRoomRecord> unarchiveRoom(String roomId) async {
    await BackendMode.client.rpc(
      'unarchive_conversation',
      params: {'target_conversation_id': roomId},
    );
    return await loadById(roomId) ?? (throw StateError('Sohbet yenilenemedi.'));
  }

  static Future<void> deleteRoom(String roomId) async {
    await BackendMode.client.rpc(
      'hide_conversation',
      params: {'target_conversation_id': roomId},
    );
  }

  static Future<void> deleteRoomsForSource({
    required ChatRoomKind kind,
    required String sourceId,
  }) async {
    final sourceType = switch (kind) {
      ChatRoomKind.plan => 'plan',
      ChatRoomKind.faculty => 'faculty',
      ChatRoomKind.community => 'community',
      _ => null,
    };
    if (sourceType == null) return;
    final row = await BackendMode.client
        .from('conversations')
        .select('id')
        .eq('source_type', sourceType)
        .eq('source_id', sourceId)
        .maybeSingle();
    if (row == null) return;
    await deleteRoom(BackendParsers.string(row['id']));
  }

  static Future<Map<String, String>> _profileNames(Set<String> ids) async {
    ids.removeWhere((id) => id.isEmpty);
    if (ids.isEmpty) return const {};
    final rows = BackendParsers.rows(
      await BackendMode.client
          .from('profiles')
          .select('id,display_name')
          .inFilter('id', ids.toList(growable: false)),
    );
    return {
      for (final row in rows)
        BackendParsers.string(row['id']):
            BackendParsers.string(row['display_name'], 'ORTAM kullanıcısı'),
    };
  }

  static ChatRoomKind _kind(String sourceType, String type, bool isSystem) {
    if (isSystem) return ChatRoomKind.system;
    return switch (sourceType) {
      'plan' => ChatRoomKind.plan,
      'faculty' => ChatRoomKind.faculty,
      'community' => ChatRoomKind.community,
      _ => switch (type) {
          'single' => ChatRoomKind.single,
          'duo' => ChatRoomKind.duo,
          'university' => ChatRoomKind.community,
          _ => ChatRoomKind.plan,
        },
    };
  }

  static String _mode(ChatRoomKind kind) {
    return switch (kind) {
      ChatRoomKind.single => 'Tekli',
      ChatRoomKind.duo => 'Duo',
      ChatRoomKind.faculty || ChatRoomKind.community => 'Uni',
      ChatRoomKind.system => 'Sistem',
      ChatRoomKind.plan => 'Semt',
    };
  }

  static ChatRoomRecord _minimalRoom({
    required String id,
    required String title,
    required ChatRoomKind kind,
    required String sourceId,
  }) {
    return ChatRoomRecord(
      id: id,
      title: title,
      mode: _mode(kind),
      kind: kind,
      sourceId: sourceId,
      isMember: true,
      isActive: true,
      isDeleted: false,
      isArchived: false,
      participantNames: const ['Sen'],
      participantIds: [BackendMode.currentUserId],
      messages: const [],
      updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
  }

  static bool _isUuid(String value) => RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
      ).hasMatch(value);

  static Map<String, dynamic> _firstRow(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    final rows = BackendParsers.rows(value);
    return rows.isEmpty ? const {} : rows.first;
  }

  static String _scalarString(Object? value) {
    if (value is String) return value;
    if (value is Map) {
      final map = Map<String, dynamic>.from(value);
      return BackendParsers.string(
        map['conversation_id'] ?? map.values.firstOrNull,
      );
    }
    final rows = BackendParsers.rows(value);
    if (rows.isEmpty) return '';
    return BackendParsers.string(
      rows.first['conversation_id'] ?? rows.first.values.firstOrNull,
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;

  T? firstWhereOrNull(bool Function(T value) test) {
    for (final item in this) {
      if (test(item)) return item;
    }
    return null;
  }
}
