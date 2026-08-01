import 'dart:convert';

import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/features/profile/domain/user_profile_data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LocalProfileStore {
  static const storageKey = 'user_profile_v1';
  static const _liveStoragePrefix = 'user_profile_live_v1_';

  static Future<UserProfileData> load() async {
    if (!await LocalSessionStore.isDemoMode() &&
        SupabaseBootstrap.isInitialized) {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user != null) {
        final cacheKey = '$_liveStoragePrefix${user.id}';
        final cached = await _loadLocal(
          key: cacheKey,
          fallback: UserProfileData.empty,
        );
        try {
          final row = await client
              .from('profiles')
              .select(
                'display_name,bio,age,university_label,interests,avatar_url,verification_status',
              )
              .eq('id', user.id)
              .maybeSingle();
          if (row != null) {
            final profile = UserProfileData(
              displayName:
                  (row['display_name'] as String?)?.trim().isNotEmpty == true
                      ? (row['display_name'] as String).trim()
                      : cached.displayName,
              bio: row['bio'] as String? ?? cached.bio,
              interests: (row['interests'] as List?)
                      ?.whereType<String>()
                      .toList(growable: false) ??
                  cached.interests,
              age: ((row['age'] as num?)?.toInt() ?? cached.age)
                  .clamp(18, 99)
                  .toInt(),
              university:
                  row['university_label'] as String? ?? cached.university,
              avatarUrl: row['avatar_url'] as String? ?? cached.avatarUrl,
              verificationStatus: row['verification_status'] as String? ??
                  cached.verificationStatus,
            );
            await _saveLocal(profile, key: cacheKey);
            return profile;
          }
        } catch (_) {
          // Çevrimdışı durumda son yerel profil gösterilir.
        }
        return cached;
      }
      return UserProfileData.empty;
    }

    return _loadLocal();
  }

  static Future<void> save(UserProfileData value) async {
    if (!await LocalSessionStore.isDemoMode() &&
        SupabaseBootstrap.isInitialized) {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        throw StateError('Profil kaydetmek için oturum gerekli.');
      }
      await client.from('profiles').upsert({
        'id': user.id,
        'display_name': value.displayName,
        'bio': value.bio,
        'age': value.age,
        'university_label': value.university,
        'interests': value.interests,
        'avatar_url': value.avatarUrl,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    }

    final userId = SupabaseBootstrap.isInitialized
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    final key = !await LocalSessionStore.isDemoMode() && userId != null
        ? '$_liveStoragePrefix$userId'
        : storageKey;
    await _saveLocal(value, key: key);
  }

  static Future<UserProfileData> _loadLocal({
    String key = storageKey,
    UserProfileData fallback = UserProfileData.defaults,
  }) async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(key);
    if (encoded == null || encoded.isEmpty) return fallback;

    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map<String, dynamic>) return fallback;
      return UserProfileData.fromJson(decoded);
    } on FormatException {
      return fallback;
    }
  }

  static Future<void> _saveLocal(
    UserProfileData value, {
    String key = storageKey,
  }) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(key, jsonEncode(value.toJson()));
    if (!saved) throw StateError('Profil yerel depolamaya yazılamadı.');
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(storageKey);
    for (final key in storage.getKeys().where(
          (value) => value.startsWith(_liveStoragePrefix),
        )) {
      await storage.remove(key);
    }
  }
}
