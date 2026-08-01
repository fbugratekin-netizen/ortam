import 'dart:async';

import 'package:ortam_app/core/backend/live_realtime_service.dart';
import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/services/push_notification_service.dart';
import 'package:ortam_app/features/auth/data/account_session_store.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/chat/data/offline_message_queue.dart';
import 'package:ortam_app/features/profile/data/local_privacy_settings_store.dart';
import 'package:ortam_app/features/profile/data/profile_location_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LiveServicesBootstrap {
  static StreamSubscription<AuthState>? _authSubscription;
  static Timer? _sessionHeartbeat;

  static Future<void> initialize() async {
    if (!SupabaseBootstrap.isInitialized) return;
    await _startForCurrentSession();
    _authSubscription ??=
        Supabase.instance.client.auth.onAuthStateChange.listen((event) async {
      if (event.session == null) {
        await LiveRealtimeService.dispose();
        await PushNotificationService.dispose();
        ProfileLocationService.dispose();
        _sessionHeartbeat?.cancel();
        _sessionHeartbeat = null;
        return;
      }
      await _startForCurrentSession();
    });
  }

  static Future<void> _startForCurrentSession() async {
    if (Supabase.instance.client.auth.currentSession == null) return;
    await LiveRealtimeService.initialize();
    await PushNotificationService.initialize();
    await AccountSessionStore.register();
    var flushed = 0;
    try {
      flushed = await OfflineMessageQueue.flushAll();
    } catch (_) {
      // Kuyruk cihazda kalır ve sonraki heartbeat'te yeniden denenir.
    }
    if (flushed > 0) LocalChatStore.notifyExternalChange();
    _sessionHeartbeat?.cancel();
    _sessionHeartbeat = Timer.periodic(const Duration(minutes: 2), (_) {
      unawaited(AccountSessionStore.register().catchError((_) {}));
      unawaited(OfflineMessageQueue.flushAll().then((sent) {
        if (sent > 0) LocalChatStore.notifyExternalChange();
      }).catchError((_) {}));
    });
    final privacy = await LocalPrivacySettingsStore.load();
    if (privacy.locationEnabled) {
      ProfileLocationService.startPeriodicSync();
      unawaited(ProfileLocationService.syncIfPermitted().catchError((_) {}));
    }
  }
}
