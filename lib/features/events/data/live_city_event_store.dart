import 'package:flutter/material.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/events/domain/city_event.dart';

abstract final class LiveCityEventStore {
  static Future<List<CityEvent>> loadEvents({String city = 'Antalya'}) async {
    final rows = BackendParsers.rows(await BackendMode.client
        .from('city_events')
        .select(
            'id,title,description,district,venue_name,starts_at,category,is_sponsored,businesses(name,address_text)')
        .eq('city', city)
        .eq('status', 'published')
        .gte('starts_at', DateTime.now().toUtc().toIso8601String())
        .order('starts_at'));
    return rows
        .map((row) {
          final business = row['businesses'];
          final sponsor =
              business is Map ? BackendParsers.string(business['name']) : '';
          final category = BackendParsers.string(row['category'], 'Etkinlik');
          final venue =
              BackendParsers.string(row['venue_name'], 'Mekân açıklanacak');
          final district = BackendParsers.string(row['district'], city);
          final address = business is Map
              ? BackendParsers.string(business['address_text'])
              : '';
          return CityEvent(
            id: BackendParsers.string(row['id']),
            title: BackendParsers.string(row['title'], 'Şehir etkinliği'),
            venue: venue,
            district: district,
            startsAtEpoch: BackendParsers.epoch(row['starts_at']),
            category: category,
            description: BackendParsers.string(row['description']),
            icon: _icon(category),
            mapsQuery: [venue, address, district, city]
                .where((value) => value.isNotEmpty)
                .join(' '),
            isSponsored: BackendParsers.boolean(row['is_sponsored']),
            sponsorName: sponsor.isEmpty ? null : sponsor,
          );
        })
        .where((event) => event.id.isNotEmpty)
        .toList(growable: false);
  }

  static Future<Set<String>> loadSavedIds() async {
    final rows = BackendParsers.rows(await BackendMode.client
        .from('city_event_saves')
        .select('event_id')
        .eq('user_id', BackendMode.currentUserId));
    return rows
        .map((row) => BackendParsers.string(row['event_id']))
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  static Future<bool> toggleSaved(String eventId) async {
    final result = await BackendMode.client.rpc(
      'toggle_my_city_event_save',
      params: {'target_event_id': eventId},
    );
    return result == true;
  }

  static Stream<void> watchSaved() => BackendMode.client
      .from('city_event_saves')
      .stream(primaryKey: ['event_id', 'user_id'])
      .eq('user_id', BackendMode.currentUserId)
      .map<void>((_) {});

  static IconData _icon(String category) {
    final normalized = category.toLowerCase();
    if (normalized.contains('müzik') || normalized.contains('konser')) {
      return Icons.music_note_rounded;
    }
    if (normalized.contains('oyun')) return Icons.casino_outlined;
    if (normalized.contains('spor')) return Icons.sports_basketball_outlined;
    if (normalized.contains('kültür') || normalized.contains('sanat')) {
      return Icons.palette_outlined;
    }
    return Icons.local_activity_outlined;
  }
}
