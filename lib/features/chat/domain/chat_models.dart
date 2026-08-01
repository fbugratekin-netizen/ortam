import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';

enum ChatRoomKind { single, duo, plan, faculty, community, system }

enum MessageDeliveryStatus { queued, sent, delivered, read, failed }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.body,
    required this.time,
    required this.mine,
    this.sentAtEpoch = 0,
    this.clientMessageId,
    this.deliveredAtEpoch,
    this.readAtEpoch,
    this.deliveryStatus = MessageDeliveryStatus.sent,
    this.reported = false,
    this.deletedForEveryone = false,
    this.deletedForCurrentUser = false,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String body;
  final String time;
  final bool mine;
  final int sentAtEpoch;
  final String? clientMessageId;
  final int? deliveredAtEpoch;
  final int? readAtEpoch;
  final MessageDeliveryStatus deliveryStatus;
  final bool reported;
  final bool deletedForEveryone;
  final bool deletedForCurrentUser;

  String get visibleBody => body;

  ChatMessage copyWith({
    String? body,
    int? sentAtEpoch,
    String? clientMessageId,
    int? deliveredAtEpoch,
    int? readAtEpoch,
    MessageDeliveryStatus? deliveryStatus,
    bool? reported,
    bool? deletedForEveryone,
    bool? deletedForCurrentUser,
  }) {
    return ChatMessage(
      id: id,
      senderId: senderId,
      senderName: senderName,
      body: body ?? this.body,
      time: time,
      mine: mine,
      sentAtEpoch: sentAtEpoch ?? this.sentAtEpoch,
      clientMessageId: clientMessageId ?? this.clientMessageId,
      deliveredAtEpoch: deliveredAtEpoch ?? this.deliveredAtEpoch,
      readAtEpoch: readAtEpoch ?? this.readAtEpoch,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
      reported: reported ?? this.reported,
      deletedForEveryone: deletedForEveryone ?? this.deletedForEveryone,
      deletedForCurrentUser:
          deletedForCurrentUser ?? this.deletedForCurrentUser,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'senderId': senderId,
        'senderName': senderName,
        'body': body,
        'time': time,
        'mine': mine,
        'sentAtEpoch': sentAtEpoch,
        'clientMessageId': clientMessageId,
        'deliveredAtEpoch': deliveredAtEpoch,
        'readAtEpoch': readAtEpoch,
        'deliveryStatus': deliveryStatus.name,
        'reported': reported,
        'deletedForEveryone': deletedForEveryone,
        'deletedForCurrentUser': deletedForCurrentUser,
      };

  factory ChatMessage.fromJson(Map<String, Object?> json) {
    final statusName =
        json['deliveryStatus'] as String? ?? MessageDeliveryStatus.sent.name;
    final status = MessageDeliveryStatus.values.firstWhere(
      (item) => item.name == statusName,
      orElse: () => MessageDeliveryStatus.sent,
    );
    return ChatMessage(
      id: json['id'] as String? ?? '',
      senderId: json['senderId'] as String? ?? '',
      senderName: json['senderName'] as String? ?? 'Kullanıcı',
      body: json['body'] as String? ?? '',
      time: json['time'] as String? ?? '',
      mine: json['mine'] as bool? ?? false,
      sentAtEpoch: (json['sentAtEpoch'] as num?)?.toInt() ?? 0,
      clientMessageId: json['clientMessageId'] as String?,
      deliveredAtEpoch: (json['deliveredAtEpoch'] as num?)?.toInt(),
      readAtEpoch: (json['readAtEpoch'] as num?)?.toInt(),
      deliveryStatus: status,
      reported: json['reported'] as bool? ?? false,
      deletedForEveryone: json['deletedForEveryone'] as bool? ?? false,
      deletedForCurrentUser: json['deletedForCurrentUser'] as bool? ?? false,
    );
  }
}

class ChatRoomRecord {
  const ChatRoomRecord({
    required this.id,
    required this.title,
    required this.mode,
    required this.kind,
    required this.sourceId,
    required this.isMember,
    required this.isActive,
    required this.isDeleted,
    required this.isArchived,
    required this.participantNames,
    required this.messages,
    required this.updatedAtEpoch,
    this.participantIds = const [],
    this.presenceVisible = true,
  });

  final String id;
  final String title;
  final String mode;
  final ChatRoomKind kind;
  final String sourceId;
  final bool isMember;
  final bool isActive;
  final bool isDeleted;
  final bool isArchived;
  final bool presenceVisible;
  final List<String> participantNames;
  final List<String> participantIds;
  final List<ChatMessage> messages;
  final int updatedAtEpoch;

  bool get canSend => isMember && kind != ChatRoomKind.system;

  Color get color {
    return switch (mode) {
      'Tekli' => OrtamColors.single,
      'Duo' => OrtamColors.duo,
      'Uni' => OrtamColors.uni,
      'Sistem' => OrtamColors.brand,
      _ => OrtamColors.neighborhood,
    };
  }

  IconData get icon {
    return switch (kind) {
      ChatRoomKind.single => Icons.person_rounded,
      ChatRoomKind.duo => Icons.groups_rounded,
      ChatRoomKind.plan => Icons.event_available_rounded,
      ChatRoomKind.faculty => Icons.school_rounded,
      ChatRoomKind.community => Icons.groups_2_rounded,
      ChatRoomKind.system => Icons.verified_rounded,
    };
  }

  List<ChatMessage> get visibleMessages => messages
      .where(
        (message) =>
            !message.deletedForCurrentUser && !message.deletedForEveryone,
      )
      .toList(growable: false);

  String get lastMessage {
    final visible = visibleMessages;
    if (visible.isEmpty) return 'Henüz mesaj yok';
    return visible.last.visibleBody;
  }

  String get lastMessageTime {
    final visible = visibleMessages;
    if (visible.isEmpty) return '';
    return visible.last.time;
  }

  ChatRoomRecord copyWith({
    String? title,
    String? mode,
    ChatRoomKind? kind,
    String? sourceId,
    bool? isMember,
    bool? isActive,
    bool? isDeleted,
    bool? isArchived,
    bool? presenceVisible,
    List<String>? participantNames,
    List<String>? participantIds,
    List<ChatMessage>? messages,
    int? updatedAtEpoch,
  }) {
    return ChatRoomRecord(
      id: id,
      title: title ?? this.title,
      mode: mode ?? this.mode,
      kind: kind ?? this.kind,
      sourceId: sourceId ?? this.sourceId,
      isMember: isMember ?? this.isMember,
      isActive: isActive ?? this.isActive,
      isDeleted: isDeleted ?? this.isDeleted,
      isArchived: isArchived ?? this.isArchived,
      presenceVisible: presenceVisible ?? this.presenceVisible,
      participantNames: participantNames ?? this.participantNames,
      participantIds: participantIds ?? this.participantIds,
      messages: messages ?? this.messages,
      updatedAtEpoch: updatedAtEpoch ?? this.updatedAtEpoch,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'mode': mode,
        'kind': kind.name,
        'sourceId': sourceId,
        'isMember': isMember,
        'isActive': isActive,
        'isDeleted': isDeleted,
        'isArchived': isArchived,
        'presenceVisible': presenceVisible,
        'participantNames': participantNames,
        'participantIds': participantIds,
        'messages': messages.map((item) => item.toJson()).toList(),
        'updatedAtEpoch': updatedAtEpoch,
      };

  factory ChatRoomRecord.fromJson(Map<String, Object?> json) {
    final rawMessages = json['messages'];
    final rawParticipants = json['participantNames'];
    final rawParticipantIds = json['participantIds'];
    final kindName = json['kind'] as String? ?? ChatRoomKind.plan.name;
    final kind = ChatRoomKind.values.firstWhere(
      (item) => item.name == kindName,
      orElse: () => ChatRoomKind.plan,
    );
    return ChatRoomRecord(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Sohbet',
      mode: json['mode'] as String? ?? 'Semt',
      kind: kind,
      sourceId: json['sourceId'] as String? ?? '',
      isMember: json['isMember'] as bool? ?? true,
      isActive: json['isActive'] as bool? ?? true,
      isDeleted: json['isDeleted'] as bool? ?? false,
      isArchived: json['isArchived'] as bool? ?? false,
      presenceVisible: json['presenceVisible'] as bool? ?? true,
      participantNames: rawParticipants is List
          ? rawParticipants.whereType<String>().toList(growable: false)
          : const [],
      participantIds: rawParticipantIds is List
          ? rawParticipantIds.whereType<String>().toList(growable: false)
          : const [],
      messages: rawMessages is List
          ? rawMessages
              .whereType<Map>()
              .map(
                (item) => ChatMessage.fromJson(
                  Map<String, Object?>.from(item),
                ),
              )
              .where((item) => item.id.isNotEmpty)
              .toList(growable: false)
          : const [],
      updatedAtEpoch: (json['updatedAtEpoch'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}
