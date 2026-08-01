import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/calls/domain/call_models.dart';

class IncomingCallInvite {
  const IncomingCallInvite({
    required this.id,
    required this.roomId,
    required this.callerName,
    required this.type,
    required this.createdAtEpoch,
  });

  final String id;
  final String roomId;
  final String callerName;
  final OrtamCallType type;
  final int createdAtEpoch;
}

abstract final class LiveCallStore {
  static Future<void> expireStale() async {
    await BackendMode.client.rpc('expire_my_stale_calls');
  }

  static Stream<List<IncomingCallInvite>> watchIncoming() {
    final currentUserId = BackendMode.currentUserId;
    return BackendMode.client
        .from('call_sessions')
        .stream(primaryKey: ['id'])
        .eq('receiver_id', currentUserId)
        .map((rows) {
          final now = DateTime.now().millisecondsSinceEpoch;
          return rows
              .where((row) => row['status'] == 'ringing')
              .map(
                (row) => IncomingCallInvite(
                  id: BackendParsers.string(row['id']),
                  roomId: BackendParsers.string(row['conversation_id']),
                  callerName: BackendParsers.string(
                    row['caller_name'],
                    'ORTAM kullanıcısı',
                  ),
                  type: row['call_type'] == 'video'
                      ? OrtamCallType.video
                      : OrtamCallType.audio,
                  createdAtEpoch: BackendParsers.epoch(row['created_at']),
                ),
              )
              .where(
                (invite) =>
                    invite.id.isNotEmpty &&
                    invite.roomId.isNotEmpty &&
                    now - invite.createdAtEpoch <
                        const Duration(minutes: 2).inMilliseconds,
              )
              .toList(growable: false)
            ..sort((a, b) => b.createdAtEpoch.compareTo(a.createdAtEpoch));
        });
  }

  static Stream<OrtamCallStatus?> watchStatus(String callId) {
    return BackendMode.client
        .from('call_sessions')
        .stream(primaryKey: ['id'])
        .eq('id', callId)
        .map((rows) {
          if (rows.isEmpty) return null;
          final raw = BackendParsers.string(rows.first['status']);
          for (final status in OrtamCallStatus.values) {
            if (status.name == raw) return status;
          }
          return null;
        });
  }
}
