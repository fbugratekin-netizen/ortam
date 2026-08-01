import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PendingChatMessage {
  const PendingChatMessage({
    required this.clientMessageId,
    required this.roomId,
    required this.body,
    required this.createdAtEpoch,
    this.attempts = 0,
    this.nextAttemptEpoch = 0,
    this.failed = false,
  });

  final String clientMessageId;
  final String roomId;
  final String body;
  final int createdAtEpoch;
  final int attempts;
  final int nextAttemptEpoch;
  final bool failed;

  ChatMessage toMessage() => ChatMessage(
        id: clientMessageId,
        clientMessageId: clientMessageId,
        senderId: 'current_user',
        senderName: 'Sen',
        body: body,
        time: _time(createdAtEpoch),
        mine: true,
        sentAtEpoch: createdAtEpoch,
        deliveryStatus: failed
            ? MessageDeliveryStatus.failed
            : MessageDeliveryStatus.queued,
      );

  Map<String, Object?> toJson() => {
        'clientMessageId': clientMessageId,
        'roomId': roomId,
        'body': body,
        'createdAtEpoch': createdAtEpoch,
        'attempts': attempts,
        'nextAttemptEpoch': nextAttemptEpoch,
        'failed': failed,
      };

  factory PendingChatMessage.fromJson(Map<String, Object?> json) =>
      PendingChatMessage(
        clientMessageId: json['clientMessageId'] as String? ?? '',
        roomId: json['roomId'] as String? ?? '',
        body: json['body'] as String? ?? '',
        createdAtEpoch: (json['createdAtEpoch'] as num?)?.toInt() ?? 0,
        attempts: (json['attempts'] as num?)?.toInt() ?? 0,
        nextAttemptEpoch: (json['nextAttemptEpoch'] as num?)?.toInt() ?? 0,
        failed: json['failed'] as bool? ?? false,
      );

  PendingChatMessage copyWith({
    int? attempts,
    int? nextAttemptEpoch,
    bool? failed,
  }) =>
      PendingChatMessage(
        clientMessageId: clientMessageId,
        roomId: roomId,
        body: body,
        createdAtEpoch: createdAtEpoch,
        attempts: attempts ?? this.attempts,
        nextAttemptEpoch: nextAttemptEpoch ?? this.nextAttemptEpoch,
        failed: failed ?? this.failed,
      );
}

abstract final class OfflineMessageQueue {
  static const _storageKey = 'offline_message_queue_v1';

  static Future<List<PendingChatMessage>> load() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((row) => PendingChatMessage.fromJson(
                Map<String, Object?>.from(row),
              ))
          .where((item) =>
              item.clientMessageId.isNotEmpty &&
              item.roomId.isNotEmpty &&
              item.body.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Future<void> enqueue(String roomId, ChatMessage message) async {
    final pending = [...await load()];
    if (pending.any((item) => item.clientMessageId == message.id)) return;
    pending.add(PendingChatMessage(
      clientMessageId: message.id,
      roomId: roomId,
      body: message.body,
      createdAtEpoch: message.sentAtEpoch,
    ));
    await _save(pending);
  }

  static Future<List<ChatMessage>> messagesForRoom(String roomId) async =>
      (await load())
          .where((item) => item.roomId == roomId)
          .map((item) => item.toMessage())
          .toList(growable: false);

  static Future<int> flushAll({bool includeFailed = false}) async {
    if (!await BackendMode.isLive()) return 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    final pending = [...await load()];
    var sent = 0;
    final remaining = <PendingChatMessage>[];
    for (final item in pending) {
      if ((!includeFailed && item.failed) || item.nextAttemptEpoch > now) {
        remaining.add(item);
        continue;
      }
      try {
        await BackendMode.client.rpc(
          'send_conversation_message_v2',
          params: {
            'target_conversation_id': item.roomId,
            'target_client_message_id': item.clientMessageId,
            'message_body': item.body,
          },
        );
        sent++;
      } catch (error) {
        final attempts = item.attempts + 1;
        final transient = isTransient(error);
        final backoffMinutes = 1 << attempts.clamp(0, 6);
        remaining.add(item.copyWith(
          attempts: attempts,
          failed: !transient || attempts >= 6,
          nextAttemptEpoch: transient
              ? DateTime.now()
                  .add(Duration(minutes: backoffMinutes))
                  .millisecondsSinceEpoch
              : 0,
        ));
      }
    }
    await _save(remaining);
    return sent;
  }

  static Future<void> retry(String clientMessageId) async {
    final pending = (await load())
        .map((item) => item.clientMessageId == clientMessageId
            ? item.copyWith(failed: false, attempts: 0, nextAttemptEpoch: 0)
            : item)
        .toList(growable: false);
    await _save(pending);
    await flushAll(includeFailed: true);
  }

  static Future<void> remove(String clientMessageId) async {
    await _save((await load())
        .where((item) => item.clientMessageId != clientMessageId)
        .toList(growable: false));
  }

  static bool isTransient(Object error) {
    final value = error.toString().toLowerCase();
    return value.contains('socket') ||
        value.contains('network') ||
        value.contains('failed host') ||
        value.contains('connection') ||
        value.contains('timeout') ||
        value.contains('clientexception') ||
        value.contains('xmlhttprequest') ||
        value.contains('fetch');
  }

  static Future<void> _save(List<PendingChatMessage> pending) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      _storageKey,
      jsonEncode(pending.map((item) => item.toJson()).toList()),
    );
    if (!saved) throw StateError('Çevrimdışı mesaj kuyruğu kaydedilemedi.');
  }
}

String _time(int epoch) {
  final value = DateTime.fromMillisecondsSinceEpoch(epoch);
  return '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}
