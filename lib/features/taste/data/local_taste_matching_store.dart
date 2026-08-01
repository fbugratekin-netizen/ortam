import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/taste/domain/taste_matching_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalTasteMatchingStore {
  static const _storageKey = 'taste_matching_settings_v1';

  static Future<TasteMatchingSettings> load() async {
    final cached = await _loadLocal();
    if (!await BackendMode.isLive()) return cached;

    try {
      final row = await BackendMode.client
          .from('taste_matching_preferences')
          .select(
            'enabled,spotify_enabled,movies_enabled,games_enabled,minimum_score',
          )
          .eq('user_id', BackendMode.currentUserId)
          .maybeSingle();
      if (row == null) return cached;
      final settings = TasteMatchingSettings(
        enabled: row['enabled'] as bool? ?? false,
        spotifyEnabled: row['spotify_enabled'] as bool? ?? true,
        moviesEnabled: row['movies_enabled'] as bool? ?? true,
        gamesEnabled: row['games_enabled'] as bool? ?? true,
        minimumScore: ((row['minimum_score'] as num?)?.toInt() ?? 60)
            .clamp(40, 95)
            .toInt(),
      );
      await _saveLocal(settings);
      return settings;
    } catch (_) {
      return cached;
    }
  }

  static Future<void> save(TasteMatchingSettings settings) async {
    if (!settings.hasAnySource && settings.enabled) {
      throw StateError('En az bir zevk kaynağı açık olmalı.');
    }
    if (await BackendMode.isLive()) {
      await BackendMode.client.rpc(
        'update_my_taste_matching_preferences',
        params: {
          'new_enabled': settings.enabled,
          'new_spotify_enabled': settings.spotifyEnabled,
          'new_movies_enabled': settings.moviesEnabled,
          'new_games_enabled': settings.gamesEnabled,
          'new_minimum_score': settings.minimumScore,
        },
      );
    }
    await _saveLocal(settings);
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(_storageKey);
  }

  static Future<TasteMatchingSettings> _loadLocal() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) {
      return TasteMatchingSettings.defaults;
    }
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map<String, dynamic>) {
        return TasteMatchingSettings.defaults;
      }
      return TasteMatchingSettings.fromJson(decoded);
    } on FormatException {
      return TasteMatchingSettings.defaults;
    }
  }

  static Future<void> _saveLocal(TasteMatchingSettings settings) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      _storageKey,
      jsonEncode(settings.toJson()),
    );
    if (!saved) {
      throw StateError('Zevk eşleşmesi ayarları kaydedilemedi.');
    }
  }
}
