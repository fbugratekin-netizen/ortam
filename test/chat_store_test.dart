import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('old demo chat storage is not migrated and official room is last',
      () async {
    SharedPreferences.setMockInitialValues({
      'chat_rooms_v2': '[{"id":"old_fake","title":"Demo"}]',
    });

    final rooms = await LocalChatStore.loadVisible();

    expect(rooms, hasLength(1));
    expect(rooms.single.id, LocalChatStore.officialRoomId);
    expect(rooms.any((room) => room.id == 'old_fake'), isFalse);
  });

  test('joined faculty room is created, left, rejoined, and deleted', () async {
    SharedPreferences.setMockInitialValues({});

    final joined = await LocalChatStore.joinUniversityRoom(
      groupId: 'akdeniz_muhendislik',
      title: 'Mühendislik Fakültesi',
      kind: ChatRoomKind.faculty,
    );
    expect(joined.isMember, isTrue);
    expect(joined.presenceVisible, isTrue);

    final visibleAfterJoin = await LocalChatStore.loadVisible();
    expect(visibleAfterJoin.first.id, joined.id);
    expect(visibleAfterJoin.last.id, LocalChatStore.officialRoomId);

    final left = await LocalChatStore.leaveRoom(joined.id);
    expect(left.isMember, isFalse);
    expect(left.presenceVisible, isFalse);

    final rejoined = await LocalChatStore.rejoinRoom(joined.id);
    expect(rejoined.isMember, isTrue);
    expect(rejoined.presenceVisible, isTrue);

    await LocalChatStore.deleteRoom(joined.id);
    final visibleAfterDelete = await LocalChatStore.loadVisible();
    expect(visibleAfterDelete, hasLength(1));
    expect(visibleAfterDelete.single.id, LocalChatStore.officialRoomId);
  });

  test('leaving a plan chat is preserved when plan detail opens it again',
      () async {
    SharedPreferences.setMockInitialValues({});

    const plan = PlanInfo(
      id: 'plan_test',
      neighborhoodId: 'konyaalti',
      title: 'Plan sohbeti',
      category: 'Kahve',
      time: 'Bugün 20:00',
      venue: 'Beach Park',
      participants: 1,
      capacity: 6,
      host: 'Furkan',
      joined: true,
      createdByCurrentUser: true,
      participantProfiles: [
        PlanParticipant(
          id: 'current_user',
          displayName: 'Furkan',
          isHost: true,
          isCurrentUser: true,
        ),
      ],
    );

    final room = await LocalChatStore.ensurePlanRoom(plan);
    await LocalChatStore.leaveRoom(room.id);
    final reopened = await LocalChatStore.ensurePlanRoom(plan);

    expect(reopened.isMember, isFalse);
    expect(reopened.presenceVisible, isFalse);
  });

  test('own message uses real receipt states and both delete modes', () async {
    SharedPreferences.setMockInitialValues({});
    final room = await LocalChatStore.ensureSingleRoom();
    final sentAt = DateTime.now().millisecondsSinceEpoch;

    var updated = await LocalChatStore.appendMessage(
      room.id,
      ChatMessage(
        id: 'message_1',
        senderId: 'current_user',
        senderName: 'Sen',
        body: 'Merhaba',
        time: '12:00',
        mine: true,
        sentAtEpoch: sentAt,
        deliveryStatus: MessageDeliveryStatus.sent,
      ),
    );
    expect(updated.messages.single.deliveryStatus, MessageDeliveryStatus.sent);

    updated = await LocalChatStore.updateMessageDelivery(
      room.id,
      'message_1',
      status: MessageDeliveryStatus.read,
    );
    expect(updated.messages.single.deliveryStatus, MessageDeliveryStatus.read);
    expect(updated.messages.single.readAtEpoch, isNotNull);

    updated = await LocalChatStore.deleteMessageForEveryone(
      room.id,
      'message_1',
    );
    expect(updated.messages.single.deletedForEveryone, isTrue);
    expect(updated.visibleMessages, isEmpty);

    updated = await LocalChatStore.deleteMessageForSelf(
      room.id,
      'message_1',
    );
    expect(updated.visibleMessages, isEmpty);
  });

  test('a left user cannot send but an incoming message can still be stored',
      () async {
    SharedPreferences.setMockInitialValues({});
    final room = await LocalChatStore.ensureSingleRoom();
    await LocalChatStore.leaveRoom(room.id);

    expect(
      () => LocalChatStore.appendMessage(
        room.id,
        const ChatMessage(
          id: 'mine_after_leave',
          senderId: 'current_user',
          senderName: 'Sen',
          body: 'Gönderilemez',
          time: '12:00',
          mine: true,
        ),
      ),
      throwsStateError,
    );

    final updated = await LocalChatStore.appendMessage(
      room.id,
      const ChatMessage(
        id: 'incoming_after_leave',
        senderId: 'lara',
        senderName: 'Lara',
        body: 'Karşı tarafın mesajı',
        time: '12:01',
        mine: false,
      ),
    );
    expect(updated.messages.single.senderName, 'Lara');
    expect(updated.isMember, isFalse);
  });
  test('chat can be archived and restored without deleting it', () async {
    SharedPreferences.setMockInitialValues({});
    final room = await LocalChatStore.ensureSingleRoom();

    final archived = await LocalChatStore.archiveRoom(room.id);
    expect(archived.isArchived, isTrue);
    expect(await LocalChatStore.loadById(room.id), isNotNull);

    final restored = await LocalChatStore.unarchiveRoom(room.id);
    expect(restored.isArchived, isFalse);
  });

  test('new messages default to sent and official room is immutable', () async {
    SharedPreferences.setMockInitialValues({});

    const message = ChatMessage(
      id: 'default_status',
      senderId: 'current_user',
      senderName: 'Sen',
      body: 'Merhaba',
      time: '12:00',
      mine: true,
    );
    expect(message.deliveryStatus, MessageDeliveryStatus.sent);

    await LocalChatStore.loadVisible();
    expect(
      () => LocalChatStore.archiveRoom(LocalChatStore.officialRoomId),
      throwsStateError,
    );
    expect(
      () => LocalChatStore.deleteRoom(LocalChatStore.officialRoomId),
      throwsStateError,
    );
  });
}
