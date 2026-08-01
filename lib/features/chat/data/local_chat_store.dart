import 'dart:async';
import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/chat/data/live_chat_store.dart';
import 'package:ortam_app/features/chat/data/offline_message_queue.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalChatStore {
  /// v3 deliberately does not migrate the old fake/demo v2 rooms. Rooms are
  /// created by a user action, except the official ORTAM information room.
  static const storageKey = 'chat_rooms_v3';
  static const _legacyStorageKey = 'chat_rooms_v2';
  static const _liveCachePrefix = 'chat_rooms_live_cache_v1_';
  static const officialRoomId = 'ortam_official';

  static final StreamController<int> _changes =
      StreamController<int>.broadcast();
  static int _revision = 0;

  static Stream<int> get changes => _changes.stream;

  static void _notify() {
    _revision += 1;
    _changes.add(_revision);
  }

  static void notifyExternalChange() => _notify();

  static Future<List<ChatRoomRecord>> loadAll() async {
    if (await BackendMode.isLive()) return LiveChatStore.loadAll();
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(storageKey);
    if (encoded == null || encoded.isEmpty) return const [];

    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      final rooms = decoded
          .whereType<Map>()
          .map(
            (item) => ChatRoomRecord.fromJson(
              Map<String, Object?>.from(item),
            ),
          )
          .where((item) => item.id.isNotEmpty)
          .toList();
      _sortRooms(rooms);
      return rooms;
    } on FormatException {
      return const [];
    }
  }

  static Future<List<ChatRoomRecord>> loadVisible() async {
    if (await BackendMode.isLive()) {
      List<ChatRoomRecord> liveRooms;
      try {
        liveRooms = await LiveChatStore.loadAll();
        await _saveLiveCache(liveRooms);
      } catch (error) {
        if (!OfflineMessageQueue.isTransient(error)) rethrow;
        liveRooms = await _loadLiveCache();
      }
      final rooms = [...liveRooms, _officialRoom()];
      final visible = rooms.where((item) => !item.isDeleted).toList();
      _sortRooms(visible);
      return visible;
    }
    var rooms = [...await loadAll()];
    final officialIndex = rooms.indexWhere((item) => item.id == officialRoomId);
    if (officialIndex == -1) {
      rooms.add(_officialRoom());
      await saveAll(rooms);
    } else {
      final official = rooms[officialIndex];
      if (official.isDeleted || official.isArchived) {
        rooms[officialIndex] = official.copyWith(
          isDeleted: false,
          isArchived: false,
          isMember: true,
          isActive: false,
          presenceVisible: false,
        );
        await saveAll(rooms);
      }
    }
    final visible = rooms.where((item) => !item.isDeleted).toList();
    _sortRooms(visible);
    return visible;
  }

  static Future<ChatRoomRecord?> loadById(String id) async {
    if (await BackendMode.isLive()) {
      if (id == officialRoomId) return _officialRoom();
      ChatRoomRecord? room;
      try {
        room = await LiveChatStore.loadById(id);
        if (room != null) await _cacheRoom(room);
      } catch (error) {
        if (!OfflineMessageQueue.isTransient(error)) rethrow;
        room = (await _loadLiveCache()).firstWhereOrNull(
          (item) => item.id == id,
        );
      }
      if (room == null) return null;
      final pending = await OfflineMessageQueue.messagesForRoom(id);
      final syncedClientIds = room.messages
          .map((message) => message.clientMessageId)
          .whereType<String>()
          .toSet();
      final visiblePending = pending
          .where((message) => !syncedClientIds.contains(message.id))
          .toList(growable: false);
      if (visiblePending.isEmpty) return room;
      final messages = [...room.messages, ...visiblePending]
        ..sort((a, b) => a.sentAtEpoch.compareTo(b.sentAtEpoch));
      return room.copyWith(messages: messages);
    }
    final rooms = await loadAll();
    for (final room in rooms) {
      if (room.id == id && !room.isDeleted) return room;
    }
    return null;
  }

  static Future<void> saveAll(List<ChatRoomRecord> rooms) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      storageKey,
      jsonEncode(rooms.map((item) => item.toJson()).toList()),
    );
    if (!saved) {
      throw StateError('Sohbetler yerel depolamaya yazılamadı.');
    }
    await storage.remove(_legacyStorageKey);
    await storage.reload();
    _notify();
  }

  static Future<ChatRoomRecord> upsert(ChatRoomRecord room) async {
    final rooms = [...await loadAll()];
    final index = rooms.indexWhere((item) => item.id == room.id);
    if (index == -1) {
      rooms.add(room);
    } else {
      rooms[index] = room;
    }
    await saveAll(rooms);
    return room;
  }

  static Future<ChatRoomRecord> ensureSingleRoom({
    String participantName = 'Lara',
    String participantId = 'lara',
    String? matchId,
    String? conversationId,
  }) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.ensureSingleRoom(
        participantId: participantId,
        matchId: matchId,
        conversationId: conversationId,
      );
      _notify();
      return room;
    }
    final existing = await loadById('single_match');
    final now = DateTime.now().millisecondsSinceEpoch;
    final room = existing ??
        ChatRoomRecord(
          id: 'single_match',
          title: participantName,
          mode: 'Tekli',
          kind: ChatRoomKind.single,
          sourceId: participantId,
          isMember: true,
          isActive: true,
          isDeleted: false,
          isArchived: false,
          participantNames: ['Sen', participantName],
          messages: const [],
          updatedAtEpoch: now,
        );
    return upsert(
      room.copyWith(
        title: participantName,
        sourceId: participantId,
        isMember: true,
        isActive: true,
        isDeleted: false,
        isArchived: false,
        presenceVisible: true,
        participantNames: ['Sen', participantName],
        updatedAtEpoch: now,
      ),
    );
  }

  static Future<ChatRoomRecord> ensureDuoRoom({
    List<String> participantNames = const ['Sen', 'Arkadaşın'],
    String? conversationId,
  }) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.ensureDuoRoom(
        conversationId: conversationId,
      );
      _notify();
      return room;
    }
    final existing = await loadById('duo_match');
    final now = DateTime.now().millisecondsSinceEpoch;
    final names = participantNames
        .where((item) => item.trim().isNotEmpty)
        .toSet()
        .toList(growable: false);
    final room = existing ??
        ChatRoomRecord(
          id: 'duo_match',
          title: 'Duo eşleşmesi',
          mode: 'Duo',
          kind: ChatRoomKind.duo,
          sourceId: 'duo_match',
          isMember: true,
          isActive: true,
          isDeleted: false,
          isArchived: false,
          participantNames: names,
          messages: const [],
          updatedAtEpoch: now,
        );
    return upsert(
      room.copyWith(
        isMember: true,
        isActive: true,
        isDeleted: false,
        isArchived: false,
        presenceVisible: true,
        participantNames: names,
        updatedAtEpoch: now,
      ),
    );
  }

  static Future<ChatRoomRecord> ensurePlanRoom(
    PlanInfo plan, {
    bool forceMembership = false,
  }) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.ensurePlanRoom(plan);
      _notify();
      return room;
    }
    final roomId = 'plan_${plan.id}';
    final existing = await loadById(roomId);
    final names = plan.participantProfiles
        .map((item) => item.isCurrentUser ? 'Sen' : item.displayName)
        .where((item) => item.trim().isNotEmpty)
        .toSet()
        .toList(growable: false);
    final now = DateTime.now().millisecondsSinceEpoch;
    final membership = !plan.joined
        ? false
        : forceMembership
            ? true
            : existing?.isMember ?? true;
    final room = existing ??
        ChatRoomRecord(
          id: roomId,
          title: plan.title,
          mode: 'Semt',
          kind: ChatRoomKind.plan,
          sourceId: plan.id,
          isMember: membership,
          isActive: membership,
          isDeleted: false,
          isArchived: false,
          presenceVisible: membership,
          participantNames: names,
          messages: const [],
          updatedAtEpoch: now,
        );
    return upsert(
      room.copyWith(
        title: plan.title,
        isMember: membership,
        isActive: membership,
        isDeleted: false,
        isArchived: false,
        presenceVisible: membership,
        participantNames: names,
        updatedAtEpoch: now,
      ),
    );
  }

  static Future<ChatRoomRecord> joinUniversityRoom({
    required String groupId,
    required String title,
    required ChatRoomKind kind,
  }) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.joinUniversityRoom(
        groupId: groupId,
        title: title,
        kind: kind,
      );
      _notify();
      return room;
    }
    final roomId = 'uni_$groupId';
    final existing = await loadById(roomId);
    final now = DateTime.now().millisecondsSinceEpoch;
    final room = existing ??
        ChatRoomRecord(
          id: roomId,
          title: title,
          mode: 'Uni',
          kind: kind,
          sourceId: groupId,
          isMember: true,
          isActive: true,
          isDeleted: false,
          isArchived: false,
          participantNames: const ['Sen'],
          messages: const [],
          updatedAtEpoch: now,
        );
    return upsert(
      room.copyWith(
        title: title,
        isMember: true,
        isActive: true,
        isDeleted: false,
        isArchived: false,
        presenceVisible: true,
        updatedAtEpoch: now,
      ),
    );
  }

  static Future<ChatRoomRecord> appendMessage(
    String roomId,
    ChatMessage message, {
    ChatRoomRecord? fallbackRoom,
  }
  ) async {
    if (await BackendMode.isLive()) {
      try {
        final room = await LiveChatStore.appendMessage(roomId, message);
        await OfflineMessageQueue.remove(message.id);
        _notify();
        return room;
      } catch (error) {
        if (!OfflineMessageQueue.isTransient(error)) rethrow;
        await OfflineMessageQueue.enqueue(roomId, message);
        final room = fallbackRoom ?? await LiveChatStore.loadById(roomId);
        if (room == null) rethrow;
        _notify();
        return room.copyWith(messages: [
          ...room.messages,
          message.copyWith(deliveryStatus: MessageDeliveryStatus.queued),
        ]);
      }
    }
    final room = await loadById(roomId);
    if (room == null) throw StateError('Sohbet bulunamadı.');
    if (!room.isMember && message.mine) {
      throw StateError('Bu odada değilsin.');
    }
    if (room.kind == ChatRoomKind.system && message.mine) {
      throw StateError('Resmî bilgilendirme sohbetine mesaj gönderilemez.');
    }
    final updated = room.copyWith(
      messages: [...room.messages, message],
      updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await upsert(updated);
    return updated;
  }

  static Future<ChatRoomRecord> updateMessageDelivery(
    String roomId,
    String messageId, {
    required MessageDeliveryStatus status,
  }) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.updateMessageDelivery(
        roomId,
        messageId,
        status: status,
      );
      _notify();
      return room;
    }
    final room = await loadById(roomId);
    if (room == null) throw StateError('Sohbet bulunamadı.');
    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = room.copyWith(
      messages: room.messages.map((item) {
        if (item.id != messageId) return item;
        return item.copyWith(
          deliveryStatus: status,
          deliveredAtEpoch: status == MessageDeliveryStatus.delivered ||
                  status == MessageDeliveryStatus.read
              ? item.deliveredAtEpoch ?? now
              : item.deliveredAtEpoch,
          readAtEpoch: status == MessageDeliveryStatus.read
              ? item.readAtEpoch ?? now
              : item.readAtEpoch,
        );
      }).toList(growable: false),
    );
    await upsert(updated);
    return updated;
  }

  static Future<ChatRoomRecord> reportMessage(
    String roomId,
    String messageId,
  ) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.reportMessage(roomId, messageId);
      _notify();
      return room;
    }
    final room = await loadById(roomId);
    if (room == null) throw StateError('Sohbet bulunamadı.');
    final updated = room.copyWith(
      messages: room.messages
          .map(
            (item) =>
                item.id == messageId ? item.copyWith(reported: true) : item,
          )
          .toList(growable: false),
    );
    await upsert(updated);
    return updated;
  }

  static Future<ChatRoomRecord> deleteMessageForSelf(
    String roomId,
    String messageId,
  ) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.deleteMessageForSelf(roomId, messageId);
      _notify();
      return room;
    }
    final room = await loadById(roomId);
    if (room == null) throw StateError('Sohbet bulunamadı.');
    final updated = room.copyWith(
      messages: room.messages.map((item) {
        if (item.id != messageId) return item;
        return item.copyWith(deletedForCurrentUser: true);
      }).toList(growable: false),
      updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await upsert(updated);
    return updated;
  }

  static Future<ChatRoomRecord> deleteMessageForEveryone(
    String roomId,
    String messageId,
  ) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.deleteMessageForEveryone(
        roomId,
        messageId,
      );
      _notify();
      return room;
    }
    final room = await loadById(roomId);
    if (room == null) throw StateError('Sohbet bulunamadı.');
    final message = room.messages.firstWhere(
      (item) => item.id == messageId,
      orElse: () => const ChatMessage(
        id: '',
        senderId: '',
        senderName: '',
        body: '',
        time: '',
        mine: false,
      ),
    );
    if (message.id.isEmpty || !message.mine) {
      throw StateError('Yalnızca kendi mesajını herkesten silebilirsin.');
    }
    final updated = room.copyWith(
      messages: room.messages.map((item) {
        if (item.id != messageId) return item;
        return item.copyWith(
          body: '',
          deletedForEveryone: true,
        );
      }).toList(growable: false),
      updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await upsert(updated);
    return updated;
  }

  static Future<ChatRoomRecord> leaveRoom(String roomId) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.leaveRoom(roomId);
      _notify();
      return room;
    }
    final room = await loadById(roomId);
    if (room == null) throw StateError('Sohbet bulunamadı.');
    if (room.kind == ChatRoomKind.system) {
      throw StateError('Resmî bilgilendirme odasından ayrılamazsın.');
    }
    final updated = room.copyWith(
      isMember: false,
      isActive: false,
      presenceVisible: false,
      updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await upsert(updated);
    return updated;
  }

  static Future<ChatRoomRecord> rejoinRoom(String roomId) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.rejoinRoom(roomId);
      _notify();
      return room;
    }
    final room = await loadById(roomId);
    if (room == null) throw StateError('Sohbet bulunamadı.');
    if (room.kind == ChatRoomKind.system) return room;
    final updated = room.copyWith(
      isMember: true,
      isActive: true,
      presenceVisible: true,
      isDeleted: false,
      isArchived: false,
      updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await upsert(updated);
    return updated;
  }

  static Future<ChatRoomRecord> archiveRoom(String roomId) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.archiveRoom(roomId);
      _notify();
      return room;
    }
    final room = await loadById(roomId);
    if (room == null) throw StateError('Sohbet bulunamadı.');
    if (room.kind == ChatRoomKind.system) {
      throw StateError('Resmî ORTAM sohbeti arşivlenemez.');
    }
    final updated = room.copyWith(
      isArchived: true,
      updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await upsert(updated);
    return updated;
  }

  static Future<ChatRoomRecord> unarchiveRoom(String roomId) async {
    if (await BackendMode.isLive()) {
      final room = await LiveChatStore.unarchiveRoom(roomId);
      _notify();
      return room;
    }
    final room = await loadById(roomId);
    if (room == null) throw StateError('Sohbet bulunamadı.');
    if (room.kind == ChatRoomKind.system) {
      throw StateError('Resmî ORTAM sohbeti arşivden yönetilemez.');
    }
    final updated = room.copyWith(
      isArchived: false,
      updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await upsert(updated);
    return updated;
  }

  static Future<void> deleteRoom(String roomId) async {
    if (await BackendMode.isLive()) {
      await LiveChatStore.deleteRoom(roomId);
      _notify();
      return;
    }
    final rooms = [...await loadAll()];
    final index = rooms.indexWhere((item) => item.id == roomId);
    if (index == -1) return;
    if (rooms[index].kind == ChatRoomKind.system) {
      throw StateError('Resmî ORTAM sohbeti silinemez.');
    }
    rooms[index] = rooms[index].copyWith(
      isDeleted: true,
      isActive: false,
      presenceVisible: false,
      updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await saveAll(rooms);
  }

  static Future<void> deleteRoomsForSource({
    required ChatRoomKind kind,
    required String sourceId,
  }) async {
    if (await BackendMode.isLive()) {
      await LiveChatStore.deleteRoomsForSource(kind: kind, sourceId: sourceId);
      _notify();
      return;
    }
    final rooms = [...await loadAll()];
    var changed = false;
    for (var index = 0; index < rooms.length; index += 1) {
      final room = rooms[index];
      if (room.kind == kind && room.sourceId == sourceId) {
        rooms[index] = room.copyWith(
          isDeleted: true,
          isActive: false,
          presenceVisible: false,
          updatedAtEpoch: DateTime.now().millisecondsSinceEpoch,
        );
        changed = true;
      }
    }
    if (changed) await saveAll(rooms);
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(storageKey);
    await storage.remove(_legacyStorageKey);
    _notify();
  }

  static String get _liveCacheKey =>
      '$_liveCachePrefix${BackendMode.currentUserId ?? 'anonymous'}';

  static Future<List<ChatRoomRecord>> _loadLiveCache() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_liveCacheKey);
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => ChatRoomRecord.fromJson(
                Map<String, Object?>.from(item),
              ))
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _saveLiveCache(List<ChatRoomRecord> rooms) async {
    final storage = await SharedPreferences.getInstance();
    await storage.setString(
      _liveCacheKey,
      jsonEncode(rooms.map((item) => item.toJson()).toList()),
    );
  }

  static Future<void> _cacheRoom(ChatRoomRecord room) async {
    final rooms = [...await _loadLiveCache()];
    final index = rooms.indexWhere((item) => item.id == room.id);
    if (index < 0) {
      rooms.add(room);
    } else {
      rooms[index] = room;
    }
    await _saveLiveCache(rooms);
  }

  static ChatRoomRecord _officialRoom() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return ChatRoomRecord(
      id: officialRoomId,
      title: 'ORTAM',
      mode: 'Sistem',
      kind: ChatRoomKind.system,
      sourceId: officialRoomId,
      isMember: true,
      isActive: false,
      isDeleted: false,
      isArchived: false,
      presenceVisible: false,
      participantNames: const ['ORTAM'],
      messages: [
        ChatMessage(
          id: 'welcome_message',
          senderId: 'ortam_official',
          senderName: 'ORTAM',
          body:
              'Hoş geldin. Güvenlik, plan ve topluluk bildirimleriyle ilgili önemli bilgilendirmeler burada görünür.',
          time: 'Şimdi',
          mine: false,
          sentAtEpoch: now,
          deliveryStatus: MessageDeliveryStatus.read,
        ),
      ],
      updatedAtEpoch: 1,
    );
  }

  static void _sortRooms(List<ChatRoomRecord> rooms) {
    rooms.sort((a, b) {
      if (a.kind == ChatRoomKind.system && b.kind != ChatRoomKind.system) {
        return 1;
      }
      if (b.kind == ChatRoomKind.system && a.kind != ChatRoomKind.system) {
        return -1;
      }
      return b.updatedAtEpoch.compareTo(a.updatedAtEpoch);
    });
  }
}
