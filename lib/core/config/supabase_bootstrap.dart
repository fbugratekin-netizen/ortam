import 'package:ortam_app/core/config/app_environment.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class SupabaseBootstrap {
  static bool _initialized = false;
  static Object? _initializationError;

  static bool get isInitialized => _initialized;
  static Object? get initializationError => _initializationError;

  static Future<bool> initialize() async {
    if (!AppEnvironment.hasSupabaseConfig) {
      _initialized = false;
      _initializationError = null;
      return false;
    }

    try {
      await Supabase.initialize(
        url: AppEnvironment.supabaseUrl,
        publishableKey: AppEnvironment.supabasePublishableKey,
      );
      _initialized = true;
      _initializationError = null;
      return true;
    } catch (error) {
      _initialized = false;
      _initializationError = error;
      return false;
    }
  }
}
