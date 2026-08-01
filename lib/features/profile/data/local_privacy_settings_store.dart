import 'dart:convert';

import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/features/profile/domain/privacy_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LocalPrivacySettingsStore {
  static const storageKey = 'privacy_settings_v1';

  static Future<PrivacySettings> load() async {
    if (!await LocalSessionStore.isDemoMode() &&
        SupabaseBootstrap.isInitialized) {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) {
        throw StateError('Gizlilik ayarları için oturum gerekli.');
      }
      final response = await client.rpc('get_my_privacy_settings');
      if (response is! Map) {
        throw StateError('Gizlilik ayarları sunucudan doğrulanamadı.');
      }
      final settings = PrivacySettings.fromJson(
        Map<String, Object?>.from(response),
      );
      await _saveLocal(settings);
      return settings;
    }
    return _loadLocal();
  }

  static Future<PrivacySettings> _loadLocal() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(storageKey);
    if (encoded == null || encoded.isEmpty) return PrivacySettings.defaults;

    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map<String, dynamic>) return PrivacySettings.defaults;
      return PrivacySettings.fromJson(decoded);
    } on FormatException {
      return PrivacySettings.defaults;
    }
  }

  static Future<void> save(PrivacySettings value) async {
    var verified = value;
    if (!await LocalSessionStore.isDemoMode() &&
        SupabaseBootstrap.isInitialized) {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) {
        throw StateError('Gizlilik ayarları için oturum gerekli.');
      }
      final response = await client.rpc(
        'update_my_privacy_settings',
        params: {
          'target_allow_discovery': value.allowDiscovery,
          'target_show_distance': value.showDistance,
          'target_show_online': value.showOnline,
          'target_anonymous_mode': value.anonymousMode,
          'target_location_enabled': value.locationEnabled,
        },
      );
      if (response is! Map) {
        throw StateError('Gizlilik ayarı sunucuda doğrulanamadı.');
      }
      verified = PrivacySettings.fromJson(Map<String, Object?>.from(response));
    }
    await _saveLocal(verified);
  }

  static Future<void> _saveLocal(PrivacySettings value) async {
    final storage = await SharedPreferences.getInstance();
    final saved =
        await storage.setString(storageKey, jsonEncode(value.toJson()));
    if (!saved) {
      throw StateError('Gizlilik ayarları yerel depolamaya yazılamadı.');
    }
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(storageKey);
  }
}
