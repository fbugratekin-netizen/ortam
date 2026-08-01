import 'dart:convert';

import 'package:ortam_app/features/calls/domain/call_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalCallStore {
  static const _storageKey = 'call_history_v1';

  static Future<List<OrtamCallSession>> loadHistory() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      final result = decoded
          .whereType<Map>()
          .map(
            (item) => OrtamCallSession.fromJson(
              Map<String, Object?>.from(item),
            ),
          )
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
      result.sort((a, b) => b.createdAtEpoch.compareTo(a.createdAtEpoch));
      return result;
    } on FormatException {
      return const [];
    }
  }

  static Future<void> upsert(OrtamCallSession session) async {
    final current = await loadHistory();
    final updated = <OrtamCallSession>[
      session,
      ...current.where((item) => item.id != session.id),
    ].take(100).toList(growable: false);
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      _storageKey,
      jsonEncode(updated.map((item) => item.toJson()).toList(growable: false)),
    );
    if (!saved) throw StateError('Arama geçmişi kaydedilemedi.');
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(_storageKey);
  }
}
