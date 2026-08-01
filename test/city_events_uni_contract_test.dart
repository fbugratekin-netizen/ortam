import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String source(String path) => File(path).readAsStringSync();

  test('city events screen uses the live-aware event store', () {
    final screen = source(
      'lib/features/events/presentation/city_events_screen.dart',
    );
    final store = source(
      'lib/features/events/data/live_city_event_store.dart',
    );
    final migration = source(
      'supabase/migrations/0019_city_events_and_uni_access.sql',
    );
    expect(screen, contains('LocalCityEventStore.loadEvents'));
    expect(screen, isNot(contains('CityEventSeed.events')));
    expect(store, contains("from('city_events')"));
    expect(store, contains('toggle_my_city_event_save'));
    expect(migration, contains('toggle_my_city_event_save'));
  });

  test('Uni access is server-authoritative and campus is gated', () {
    final screen = source(
      'lib/features/university/presentation/university_screen.dart',
    );
    final campus = source(
      'lib/features/university/presentation/campus_detail_screen.dart',
    );
    final store = source(
      'lib/features/university/data/university_access_store.dart',
    );
    final migration = source(
      'supabase/migrations/0019_city_events_and_uni_access.sql',
    );
    expect(screen, isNot(contains('UniversitySeed.universities')));
    expect(screen, contains('UniversityAccessStore.load'));
    expect(campus, contains('access.verified'));
    expect(campus, isNot(contains('UniversitySeed.faculties')));
    expect(campus, contains("group.id.endsWith('_genel')"));
    expect(store, contains('get_my_university_access'));
    expect(store, contains('set_my_university'));
    expect(migration, contains("verification_status='verified'"));
    expect(migration, contains("external_key || '_genel'"));
  });
}
