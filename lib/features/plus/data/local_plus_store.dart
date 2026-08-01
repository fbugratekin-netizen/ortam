import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/plus/data/live_plus_store.dart';
import 'package:ortam_app/features/plus/domain/plus_entitlement.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalPlusStore {
  static const _storageKey = 'plus_entitlement_v1';

  static Future<PlusEntitlement> load() async {
    if (await BackendMode.isLive()) return LivePlusStore.load();
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) return PlusEntitlement.inactive;
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) return PlusEntitlement.inactive;
      final entitlement = PlusEntitlement.fromJson(
        Map<String, Object?>.from(decoded),
      );
      final expires = entitlement.expiresAtEpoch;
      if (entitlement.isActive &&
          expires != null &&
          expires <= DateTime.now().millisecondsSinceEpoch) {
        await clear();
        return PlusEntitlement.inactive;
      }
      return entitlement;
    } on FormatException {
      return PlusEntitlement.inactive;
    }
  }

  static Future<PlusEntitlement> activatePreview(
    PlusBillingPeriod period,
  ) async {
    if (await BackendMode.isLive()) {
      throw StateError(
        'Canlı hesaplarda Plus yalnız mağaza satın alımı sunucuda doğrulandıktan sonra etkinleşir.',
      );
    }
    final now = DateTime.now();
    final expires = period == PlusBillingPeriod.monthly
        ? now.add(const Duration(days: 30))
        : now.add(const Duration(days: 365));
    final entitlement = PlusEntitlement(
      isActive: true,
      period: period,
      startedAtEpoch: now.millisecondsSinceEpoch,
      expiresAtEpoch: expires.millisecondsSinceEpoch,
      isPreview: true,
    );
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      _storageKey,
      jsonEncode(entitlement.toJson()),
    );
    if (!saved) throw StateError('Plus durumu kaydedilemedi.');
    return entitlement;
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(_storageKey);
  }
}
