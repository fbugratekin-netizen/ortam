import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Duo requires two ready lobbies and four approvals', () {
    final migration = File(
      'supabase/migrations/0018_duo_realtime_matching.sql',
    ).readAsStringSync();

    expect(migration, contains('duo_search_queue'));
    expect(migration, contains('duo_match_approvals'));
    expect(migration, contains('set_my_duo_ready'));
    expect(migration, contains('start_duo_search'));
    expect(migration, contains('total=4 and accepted=4'));
    expect(migration, contains('within_discovery_distance'));
    expect(migration, contains('preferred_genders'));
    expect(migration, contains('owner_id=auth.uid()'));
    expect(migration, contains("alter publication supabase_realtime"));
  });

  test('Duo cancellation returns the peer lobby to waiting', () {
    final migration = File(
      'supabase/migrations/0018_duo_realtime_matching.sql',
    ).readAsStringSync();
    expect(
      migration,
      contains(
          "case when lobby_id=target_lobby_id then 'cancelled' else 'waiting' end"),
    );
    expect(migration, contains("update public.matches set status='cancelled'"));
  });
}
