import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/events/data/live_city_event_store.dart';
import 'package:ortam_app/features/events/domain/city_event.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalCityEventStore {
  static const _savedEventIdsKey = 'saved_city_event_ids_v1';

  static Future<List<CityEvent>> loadEvents() async {
    if (await BackendMode.isLive()) return LiveCityEventStore.loadEvents();
    return CityEventSeed.events;
  }

  static Future<Set<String>> loadSavedEventIds() async {
    if (await BackendMode.isLive()) return LiveCityEventStore.loadSavedIds();
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_savedEventIdsKey);
    if (encoded == null || encoded.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return <String>{};
      return decoded.whereType<String>().toSet();
    } on FormatException {
      return <String>{};
    }
  }

  static Future<bool> toggleSaved(String eventId) async {
    if (await BackendMode.isLive()) {
      return LiveCityEventStore.toggleSaved(eventId);
    }
    final ids = await loadSavedEventIds();
    final isNowSaved = !ids.contains(eventId);
    if (isNowSaved) {
      ids.add(eventId);
    } else {
      ids.remove(eventId);
    }
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      _savedEventIdsKey,
      jsonEncode(ids.toList(growable: false)),
    );
    if (!saved) throw StateError('Etkinlik kaydı saklanamadı.');
    return isNowSaved;
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(_savedEventIdsKey);
  }
}
