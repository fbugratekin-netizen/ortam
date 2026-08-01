import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/taste/domain/taste_profile_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalTasteProfileStore {
  static const _storageKey = 'taste_profile_data_v1';

  static Future<TasteProfileData> load() async {
    final cached = await _loadLocal();
    if (!await BackendMode.isLive()) return cached;

    try {
      final rows = await BackendMode.client
          .from('taste_items')
          .select('provider,item_type,external_item_id,weight,metadata')
          .eq('user_id', BackendMode.currentUserId)
          .eq('metadata->>source', 'manual')
          .order('weight', ascending: false);
      final bySource = <TasteProfileSource, List<TasteProfileItem>>{
        for (final source in TasteProfileSource.values) source: [],
      };
      for (final raw in rows.whereType<Map>()) {
        final provider = raw['provider'] as String? ?? '';
        final source = TasteProfileSource.values.where(
          (item) => item.provider == provider,
        );
        if (source.isEmpty) continue;
        final metadata = raw['metadata'];
        final metadataMap = metadata is Map
            ? Map<String, Object?>.from(metadata)
            : const <String, Object?>{};
        final id = raw['external_item_id'] as String? ?? '';
        final label = metadataMap['label'] as String? ?? id;
        if (id.isEmpty || label.isEmpty) continue;
        bySource[source.first]!.add(
          TasteProfileItem(
            id: id,
            label: label,
            weight: (raw['weight'] as num?)?.toDouble() ?? 1,
          ),
        );
      }
      final data = TasteProfileData(
        music: bySource[TasteProfileSource.music]!,
        movies: bySource[TasteProfileSource.movies]!,
        games: bySource[TasteProfileSource.games]!,
      );
      await _saveLocal(data);
      return data;
    } catch (_) {
      return cached;
    }
  }

  static Future<void> save(TasteProfileData data) async {
    final normalized = _normalizeData(data);
    if (await BackendMode.isLive()) {
      final response = await BackendMode.client.functions.invoke(
        'taste-sync',
        body: {
          'sources': {
            for (final source in TasteProfileSource.values)
              source.provider: [
                for (final item in normalized.itemsFor(source))
                  {
                    'item_type': source.itemType,
                    'external_item_id': item.id,
                    'weight': item.weight,
                    'metadata': {
                      'label': item.label,
                      'source': 'manual',
                    },
                  },
              ],
          },
          'source_updated_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError('Zevk verileri sunucuya yazılamadı.');
      }
    }
    await _saveLocal(normalized);
  }

  static TasteProfileItem? createItem(
    String raw,
    int position,
  ) {
    final label = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (label.length < 2 || label.length > 80) return null;
    final id = label.toLowerCase();
    return TasteProfileItem(
      id: id,
      label: label,
      weight: (100 - position * 3).clamp(20, 100).toDouble(),
    );
  }

  static TasteProfileData _normalizeData(TasteProfileData data) {
    List<TasteProfileItem> normalize(List<TasteProfileItem> items) {
      final seen = <String>{};
      final result = <TasteProfileItem>[];
      for (final item in items) {
        final created = createItem(item.label, result.length);
        if (created == null || !seen.add(created.id)) continue;
        result.add(created);
        if (result.length == 20) break;
      }
      return result;
    }

    return TasteProfileData(
      music: normalize(data.music),
      movies: normalize(data.movies),
      games: normalize(data.games),
    );
  }

  static Future<TasteProfileData> _loadLocal() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) return const TasteProfileData();
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) return const TasteProfileData();
      return TasteProfileData.fromJson(Map<String, Object?>.from(decoded));
    } on FormatException {
      return const TasteProfileData();
    }
  }

  static Future<void> _saveLocal(TasteProfileData data) async {
    final storage = await SharedPreferences.getInstance();
    final saved =
        await storage.setString(_storageKey, jsonEncode(data.toJson()));
    if (!saved) throw StateError('Zevk profili yerel depolamaya yazılamadı.');
  }
}
