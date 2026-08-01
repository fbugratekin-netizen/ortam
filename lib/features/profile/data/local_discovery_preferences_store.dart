import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/profile/domain/discovery_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalDiscoveryPreferencesStore {
  static const storageKey = 'discovery_preferences_v3';
  static const _previousStorageKey = 'discovery_preferences_v2';

  static const _legacyPurposeKey = 'discovery_purpose';
  static const _legacyMinimumAgeKey = 'discovery_minimum_age';
  static const _legacyMaximumAgeKey = 'discovery_maximum_age';
  static const _legacyMaximumDistanceKey = 'discovery_maximum_distance_km';
  static const _legacyVerifiedOnlyKey = 'discovery_verified_only';

  static Future<DiscoveryPreferences> load() async {
    if (await BackendMode.isLive()) {
      final response =
          await BackendMode.client.rpc('get_my_discovery_preferences');
      final rows = BackendParsers.rows(response);
      if (rows.isEmpty) throw StateError('Tercihler sunucudan doğrulanamadı.');
      final row = rows.first;
      final value = _normalize(DiscoveryPreferences(
        purpose: BackendParsers.string(
            row['purpose'], DiscoveryPreferences.defaults.purpose),
        minimumAge: BackendParsers.integer(
            row['minimum_age'], DiscoveryPreferences.defaults.minimumAge),
        maximumAge: BackendParsers.integer(
            row['maximum_age'], DiscoveryPreferences.defaults.maximumAge),
        maximumDistanceKm: BackendParsers.integer(row['maximum_distance_km'],
            DiscoveryPreferences.defaults.maximumDistanceKm),
        verifiedOnly: BackendParsers.boolean(
            row['verified_only'], DiscoveryPreferences.defaults.verifiedOnly),
        neighborhoodId: BackendParsers.string(row['neighborhood_slug'],
            DiscoveryPreferences.defaults.neighborhoodId),
        gender: BackendParsers.string(row['gender'], 'unspecified'),
        preferredGenders:
            (row['preferred_genders'] as List?)?.whereType<String>().toSet() ??
                const {},
      ));
      await _saveLocal(value);
      return value;
    }
    return _loadLocal();
  }

  static Future<DiscoveryPreferences> _loadLocal() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();

    final encoded =
        storage.getString(storageKey) ?? storage.getString(_previousStorageKey);
    if (encoded != null && encoded.isNotEmpty) {
      try {
        final decoded = jsonDecode(encoded);
        if (decoded is Map<String, dynamic>) {
          final value = _fromJson(decoded);
          await save(value);
          return value;
        }
      } on FormatException {
        // Bozuk yerel veri varsa eski anahtarlar veya varsayılanlar kullanılır.
      }
    }

    final defaults = DiscoveryPreferences.defaults;
    final migrated = DiscoveryPreferences(
      purpose: storage.getString(_legacyPurposeKey) ?? defaults.purpose,
      minimumAge: (storage.getInt(_legacyMinimumAgeKey) ?? defaults.minimumAge)
          .clamp(18, 65)
          .toInt(),
      maximumAge: (storage.getInt(_legacyMaximumAgeKey) ?? defaults.maximumAge)
          .clamp(18, 65)
          .toInt(),
      maximumDistanceKm: (storage.getInt(_legacyMaximumDistanceKey) ??
              defaults.maximumDistanceKm)
          .clamp(1, 50)
          .toInt(),
      verifiedOnly:
          storage.getBool(_legacyVerifiedOnlyKey) ?? defaults.verifiedOnly,
      neighborhoodId: defaults.neighborhoodId,
    );

    final normalized = _normalize(migrated);
    await save(normalized);
    return normalized;
  }

  static Future<void> save(DiscoveryPreferences value) async {
    final normalized = _normalize(value);
    if (await BackendMode.isLive()) {
      await BackendMode.client.rpc('update_my_discovery_preferences', params: {
        'target_purpose': normalized.purpose,
        'target_minimum_age': normalized.minimumAge,
        'target_maximum_age': normalized.maximumAge,
        'target_maximum_distance_km': normalized.maximumDistanceKm,
        'target_verified_only': normalized.verifiedOnly,
        'target_neighborhood_slug': normalized.neighborhoodId,
        'target_gender': normalized.gender,
        'target_preferred_genders': normalized.preferredGenders.toList(),
      });
    }
    await _saveLocal(normalized);
  }

  static Future<void> _saveLocal(DiscoveryPreferences normalized) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      storageKey,
      jsonEncode({
        'purpose': normalized.purpose,
        'minimumAge': normalized.minimumAge,
        'maximumAge': normalized.maximumAge,
        'maximumDistanceKm': normalized.maximumDistanceKm,
        'verifiedOnly': normalized.verifiedOnly,
        'neighborhoodId': normalized.neighborhoodId,
        'gender': normalized.gender,
        'preferredGenders': normalized.preferredGenders.toList(),
      }),
    );
    if (!saved) {
      throw StateError('Tanışma tercihleri yerel depolamaya yazılamadı.');
    }
    await storage.remove(_previousStorageKey);
    await storage.reload();
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(storageKey);
    await storage.remove(_previousStorageKey);
    await storage.remove(_legacyPurposeKey);
    await storage.remove(_legacyMinimumAgeKey);
    await storage.remove(_legacyMaximumAgeKey);
    await storage.remove(_legacyMaximumDistanceKey);
    await storage.remove(_legacyVerifiedOnlyKey);
  }

  static DiscoveryPreferences _fromJson(Map<String, dynamic> json) {
    final defaults = DiscoveryPreferences.defaults;
    return _normalize(
      DiscoveryPreferences(
        purpose: json['purpose'] as String? ?? defaults.purpose,
        minimumAge:
            (json['minimumAge'] as num?)?.toInt() ?? defaults.minimumAge,
        maximumAge:
            (json['maximumAge'] as num?)?.toInt() ?? defaults.maximumAge,
        maximumDistanceKm: (json['maximumDistanceKm'] as num?)?.toInt() ??
            defaults.maximumDistanceKm,
        verifiedOnly: json['verifiedOnly'] as bool? ?? defaults.verifiedOnly,
        neighborhoodId:
            json['neighborhoodId'] as String? ?? defaults.neighborhoodId,
        gender: json['gender'] as String? ?? defaults.gender,
        preferredGenders:
            (json['preferredGenders'] as List?)?.whereType<String>().toSet() ??
                defaults.preferredGenders,
      ),
    );
  }

  static DiscoveryPreferences _normalize(DiscoveryPreferences value) {
    final minimum = value.minimumAge.clamp(18, 65).toInt();
    final maximum = value.maximumAge.clamp(18, 65).toInt();
    final neighborhoodId = value.neighborhoodId.trim();
    return DiscoveryPreferences(
      purpose: value.purpose.trim().isEmpty
          ? DiscoveryPreferences.defaults.purpose
          : value.purpose.trim(),
      minimumAge: minimum <= maximum ? minimum : maximum,
      maximumAge: maximum >= minimum ? maximum : minimum,
      maximumDistanceKm: value.maximumDistanceKm.clamp(1, 50).toInt(),
      verifiedOnly: value.verifiedOnly,
      neighborhoodId: neighborhoodId.isEmpty
          ? DiscoveryPreferences.defaults.neighborhoodId
          : neighborhoodId,
      gender: const {'woman', 'man', 'non_binary', 'unspecified'}
              .contains(value.gender)
          ? value.gender
          : 'unspecified',
      preferredGenders: value.preferredGenders
          .where(const {'woman', 'man', 'non_binary'}.contains)
          .toSet(),
    );
  }
}
