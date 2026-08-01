import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/calls/data/local_call_store.dart';
import 'package:ortam_app/features/calls/domain/call_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

abstract final class OrtamCallCoordinator {
  static const _uuid = Uuid();

  static Future<OrtamCallSession> createOutgoing({
    required String roomId,
    required String peerName,
    required OrtamCallType type,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final base = OrtamCallSession(
      id: _uuid.v4(),
      roomId: roomId,
      peerName: peerName,
      type: type,
      status: OrtamCallStatus.creating,
      createdAtEpoch: now,
    );
    await LocalCallStore.upsert(base);

    if (!await BackendMode.isLive()) {
      final demo = base.copyWith(
        status: OrtamCallStatus.ringing,
        isDemo: true,
        providerSessionId: 'demo_${base.id}',
      );
      await LocalCallStore.upsert(demo);
      return demo;
    }

    try {
      final response = await BackendMode.client.functions.invoke(
        'call-gateway',
        body: {
          'call_id': base.id,
          'room_id': roomId,
          'type': type.name,
        },
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(_apiError(response.data));
      }
      final data = response.data;
      if (data is! Map) {
        throw StateError('Arama oturumu oluşturulamadı.');
      }
      final normalized = Map<String, Object?>.from(data);
      final joinToken = _optionalString(normalized['join_token']);
      final joinUrl = _safeJoinUrl(normalized['join_url']);
      final providerSessionId = _optionalString(
        normalized['provider_session_id'],
      );
      if (joinUrl == null) {
        throw StateError('Arama sağlayıcısı yapılandırılmadı.');
      }
      final session = base.copyWith(
        status: OrtamCallStatus.ringing,
        providerSessionId: providerSessionId,
        joinToken: joinToken,
        joinUrl: joinUrl,
      );
      await LocalCallStore.upsert(session);
      return session;
    } on FunctionException catch (error) {
      final failed = base.copyWith(
        status: _failureStatus(error),
        failureMessage: _friendlyCallError(error),
      );
      await LocalCallStore.upsert(failed);
      return failed;
    } catch (error) {
      final failed = base.copyWith(
        status: _failureStatus(error),
        failureMessage: _friendlyCallError(error),
      );
      await LocalCallStore.upsert(failed);
      return failed;
    }
  }

  static Future<OrtamCallSession> acceptIncoming({
    required String callId,
    required String roomId,
    required String peerName,
    required OrtamCallType type,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final base = OrtamCallSession(
      id: callId,
      roomId: roomId,
      peerName: peerName,
      type: type,
      status: OrtamCallStatus.connecting,
      createdAtEpoch: now,
    );
    await LocalCallStore.upsert(base);
    if (!await BackendMode.isLive()) {
      final demo = base.copyWith(
        status: OrtamCallStatus.connected,
        connectedAtEpoch: now,
        isDemo: true,
      );
      await LocalCallStore.upsert(demo);
      return demo;
    }

    try {
      final response = await BackendMode.client.functions.invoke(
        'call-action',
        body: {'call_id': callId, 'action': 'accept'},
      );
      if (response.status < 200 ||
          response.status >= 300 ||
          response.data is! Map) {
        throw StateError('Gelen arama bağlanamadı.');
      }
      final data = Map<String, Object?>.from(response.data as Map);
      final joinUrl = _safeJoinUrl(data['join_url']);
      if (joinUrl == null) {
        throw StateError('Güvenli medya bağlantısı alınamadı.');
      }
      final session = base.copyWith(
        status: OrtamCallStatus.connected,
        connectedAtEpoch: DateTime.now().millisecondsSinceEpoch,
        providerSessionId: _optionalString(data['provider_session_id']),
        joinToken: _optionalString(data['join_token']),
        joinUrl: joinUrl,
      );
      await LocalCallStore.upsert(session);
      return session;
    } catch (error) {
      final failed = base.copyWith(
        status: OrtamCallStatus.failed,
        failureMessage: _friendlyCallError(error),
      );
      await LocalCallStore.upsert(failed);
      return failed;
    }
  }

  static Future<bool> rejectIncoming(String callId) async {
    if (!await BackendMode.isLive()) return true;
    try {
      final response = await BackendMode.client.functions.invoke(
        'call-action',
        body: {'call_id': callId, 'action': 'reject'},
      );
      return response.status >= 200 && response.status < 300;
    } catch (_) {
      return false;
    }
  }

  static Future<OrtamCallSession> updateStatus(
    OrtamCallSession session,
    OrtamCallStatus status,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = session.copyWith(
      status: status,
      connectedAtEpoch: status == OrtamCallStatus.connected
          ? session.connectedAtEpoch ?? now
          : session.connectedAtEpoch,
      endedAtEpoch: status == OrtamCallStatus.ended ||
              status == OrtamCallStatus.cancelled ||
              status == OrtamCallStatus.failed
          ? now
          : session.endedAtEpoch,
    );
    if (await BackendMode.isLive()) {
      if (status == OrtamCallStatus.ended ||
          status == OrtamCallStatus.cancelled) {
        final response = await BackendMode.client.functions.invoke(
          'call-action',
          body: {
            'call_id': session.id,
            'action': status == OrtamCallStatus.cancelled ? 'cancel' : 'end',
          },
        );
        if (response.status < 200 || response.status >= 300) {
          throw StateError(_apiError(response.data));
        }
      } else {
        await BackendMode.client.rpc(
          'update_call_status',
          params: {
            'target_call_id': session.id,
            'target_status': status.name,
          },
        );
      }
    }
    await LocalCallStore.upsert(updated);
    return updated;
  }

  static String _friendlyCallError(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('rate_limited')) {
      return 'Kısa sürede çok fazla arama denedin. Biraz bekleyip tekrar dene.';
    }
    if (text.contains('participant_busy') || text.contains('busy')) {
      return 'Kullanıcı şu anda başka bir aramada.';
    }
    if (text.contains('blocked')) {
      return 'Bu sohbet için arama başlatılamıyor.';
    }
    if (text.contains('expired')) {
      return 'Arama süresi doldu.';
    }
    if (text.contains('not_configured') ||
        text.contains('kullanılamıyor') ||
        text.contains('provider')) {
      return 'Arama altyapısı şu anda hazır değil.';
    }
    if (error is StateError) {
      return error.message.toString();
    }
    return 'Arama bağlantısı kurulamadı. Tekrar dene.';
  }

  static String? _optionalString(Object? value) {
    if (value == null || value is Map || value is Iterable) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static String? _safeJoinUrl(Object? value) {
    final text = _optionalString(value);
    final uri = Uri.tryParse(text ?? '');
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return text;
  }

  static OrtamCallStatus _failureStatus(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('participant_busy') || text.contains('busy')
        ? OrtamCallStatus.busy
        : OrtamCallStatus.failed;
  }

  static String _apiError(Object? data) {
    if (data is Map) {
      final code = _optionalString(data['error']);
      if (code != null) return code;
    }
    return 'call_provider_failed';
  }
}
