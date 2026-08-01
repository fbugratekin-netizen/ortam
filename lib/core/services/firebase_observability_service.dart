import 'dart:async';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ortam_app/core/config/app_environment.dart';

abstract final class AppFeatureFlags {
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static bool tasteMatching = true;
  static bool calls = true;
  static bool duo = true;
  static bool cityEvents = true;
  static bool maintenanceMode = false;
  static String maintenanceMessage =
      'ORTAM kısa bir bakım çalışmasında. Biraz sonra tekrar dene.';

  static void apply(FirebaseRemoteConfig config) {
    tasteMatching = config.getBool('taste_matching_enabled');
    calls = config.getBool('calls_enabled');
    duo = config.getBool('duo_enabled');
    cityEvents = config.getBool('city_events_enabled');
    maintenanceMode = config.getBool('maintenance_mode');
    final message = config.getString('maintenance_message').trim();
    if (message.isNotEmpty) maintenanceMessage = message;
    changes.value++;
  }
}

abstract final class FirebaseObservabilityService {
  static bool _initialized = false;
  static StreamSubscription<RemoteConfigUpdate>? _configSubscription;

  static bool get isInitialized => _initialized;

  static List<NavigatorObserver> get navigatorObservers => _initialized
      ? [FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance)]
      : const [];

  static Future<void> initialize() async {
    if (!AppEnvironment.hasFirebaseConfig || _initialized) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: _options());
      }
      _initialized = true;

      await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(true);
      await _initializeRemoteConfig();

      if (_supportsCrashlytics) {
        await FirebaseCrashlytics.instance
            .setCrashlyticsCollectionEnabled(!kDebugMode);
      }
    } catch (error, stack) {
      debugPrint('Firebase gözlemlenebilirlik başlatılamadı: $error\n$stack');
      _initialized = false;
    }
  }

  static Future<void> _initializeRemoteConfig() async {
    final config = FirebaseRemoteConfig.instance;
    await config.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 20),
        minimumFetchInterval:
            kDebugMode ? const Duration(minutes: 5) : const Duration(hours: 1),
      ),
    );
    await config.setDefaults(const {
      'taste_matching_enabled': true,
      'calls_enabled': true,
      'duo_enabled': true,
      'city_events_enabled': true,
      'maintenance_mode': false,
      'maintenance_message':
          'ORTAM kısa bir bakım çalışmasında. Biraz sonra tekrar dene.',
    });
    try {
      await config.fetchAndActivate();
    } catch (error, stack) {
      await recordError(error, stack, reason: 'remote_config_fetch');
    }
    AppFeatureFlags.apply(config);
    if (!kIsWeb) {
      await _configSubscription?.cancel();
      _configSubscription = config.onConfigUpdated.listen((_) async {
        await config.activate();
        AppFeatureFlags.apply(config);
      });
    }
  }

  static void recordFlutterError(FlutterErrorDetails details) {
    if (_initialized && _supportsCrashlytics) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(details);
    } else {
      FlutterError.presentError(details);
    }
  }

  static bool recordPlatformError(Object error, StackTrace stack) {
    unawaited(recordError(error, stack, fatal: true));
    return true;
  }

  static Future<void> recordError(
    Object error,
    StackTrace stack, {
    String? reason,
    bool fatal = false,
  }) async {
    if (_initialized && _supportsCrashlytics) {
      await FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: reason,
        fatal: fatal,
      );
      return;
    }
    debugPrint(
        'ORTAM hata${reason == null ? '' : ' [$reason]'}: $error\n$stack');
  }

  static Future<void> logEvent(
    String name, [
    Map<String, Object>? parameters,
  ]) async {
    if (!_initialized) return;
    await FirebaseAnalytics.instance.logEvent(
      name: name,
      parameters: parameters,
    );
  }

  static bool get _supportsCrashlytics =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);
}

FirebaseOptions _options() => FirebaseOptions(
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
