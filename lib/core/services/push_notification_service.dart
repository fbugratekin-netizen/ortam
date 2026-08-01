import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/config/app_environment.dart';
import 'package:ortam_app/features/notifications/data/local_notification_store.dart';

@pragma('vm:entry-point')
Future<void> ortamFirebaseBackgroundHandler(RemoteMessage message) async {
  if (!AppEnvironment.hasFirebaseConfig) return;
  try {
    await Firebase.initializeApp(options: _firebaseOptions());
  } catch (_) {
    // Zaten başlatılmış veya cihaz yapılandırması geçici olarak kullanılamıyor.
  }
}

abstract final class PushNotificationService {
  static bool _initialized = false;
  static String? _registeredUserId;
  static StreamSubscription<String>? _tokenSubscription;
  static StreamSubscription<RemoteMessage>? _messageSubscription;

  static Future<void> initialize() async {
    if (!await BackendMode.isLive()) return;
    if (!AppEnvironment.hasFirebaseConfig) return;
    final userId = BackendMode.currentUserId;
    if (_initialized && _registeredUserId == userId) return;
    await dispose();
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: _firebaseOptions());
      }
      FirebaseMessaging.onBackgroundMessage(ortamFirebaseBackgroundHandler);
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final vapidKey = AppEnvironment.firebaseWebVapidKey.trim();
      final token = await messaging.getToken(
        vapidKey: kIsWeb && vapidKey.isNotEmpty ? vapidKey : null,
      );
      if (token != null && token.isNotEmpty) {
        await _saveToken(token);
      }
      _tokenSubscription = messaging.onTokenRefresh.listen(_saveToken);
      _messageSubscription = FirebaseMessaging.onMessage.listen((_) {
        LocalNotificationStore.notifyExternalChange();
      });
      _registeredUserId = userId;
      _initialized = true;
    } catch (_) {
      // Firebase bilgileri yanlışsa sosyal uygulama çalışmaya devam eder.
    }
  }

  static Future<void> _saveToken(String token) async {
    if (!await BackendMode.isLive()) return;
    final platform = kIsWeb
        ? 'web'
        : switch (defaultTargetPlatform) {
            TargetPlatform.android => 'android',
            TargetPlatform.iOS => 'ios',
            TargetPlatform.macOS => 'macos',
            TargetPlatform.windows => 'windows',
            TargetPlatform.linux => 'linux',
            TargetPlatform.fuchsia => 'fuchsia',
          };
    await BackendMode.client.rpc(
      'register_device_token',
      params: {
        'target_token': token,
        'target_platform': platform,
      },
    );
  }

  static Future<void> dispose() async {
    await _tokenSubscription?.cancel();
    await _messageSubscription?.cancel();
    _tokenSubscription = null;
    _messageSubscription = null;
    _registeredUserId = null;
    _initialized = false;
  }
}

FirebaseOptions _firebaseOptions() {
  return FirebaseOptions(
    apiKey: AppEnvironment.firebaseApiKey,
    appId: AppEnvironment.firebaseAppId,
    messagingSenderId: AppEnvironment.firebaseMessagingSenderId,
    projectId: AppEnvironment.firebaseProjectId,
    authDomain: AppEnvironment.firebaseAuthDomain.trim().isEmpty
        ? null
        : AppEnvironment.firebaseAuthDomain,
    storageBucket: AppEnvironment.firebaseStorageBucket.trim().isEmpty
        ? null
        : AppEnvironment.firebaseStorageBucket,
  );
}
