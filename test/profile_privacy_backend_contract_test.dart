import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/profile/domain/privacy_settings.dart';
import 'package:ortam_app/features/profile/domain/profile_photo.dart';

void main() {
  test('privacy parser accepts server snake case and local camel case', () {
    final server = PrivacySettings.fromJson(const {
      'allow_discovery': false,
      'show_distance': false,
      'show_online': false,
      'anonymous_mode': true,
    });
    final local = PrivacySettings.fromJson(server.toJson());

    expect(server.allowDiscovery, isFalse);
    expect(server.anonymousMode, isTrue);
    expect(local.anonymousMode, isTrue);
    expect(local.locationEnabled, isFalse);
  });

  test('profile photo moderation survives serialization', () {
    const photo = ProfilePhoto(
      id: 'photo-1',
      storagePath: 'user/photos/photo-1.jpg',
      url: 'https://example.test/photo.jpg',
      displayOrder: 2,
      moderation: ProfilePhotoModeration.rejected,
      rejectionReason: 'Uygunsuz içerik',
    );
    final restored = ProfilePhoto.fromJson(photo.toJson());
    expect(restored.moderation, ProfilePhotoModeration.rejected);
    expect(restored.displayOrder, 2);
    expect(restored.rejectionReason, 'Uygunsuz içerik');
  });

  test('profile privacy migration enforces identity and location boundaries',
      () {
    final migration = File(
      'supabase/migrations/0017_profile_privacy_location_and_data_rights.sql',
    ).readAsStringSync();

    expect(migration, contains('update_my_privacy_settings'));
    expect(migration, contains('privacy_settings_cancel_search'));
    expect(migration, contains('single_queue_protect_identity'));
    expect(migration, contains('can_view_profile'));
    expect(migration, contains('update_my_location'));
    expect(migration, contains('st_distance'));
    expect(migration, contains('profile_photos'));
    expect(migration, contains('verification_requests'));
    expect(migration, contains('verification-media'));
    expect(migration, contains('reorder_my_profile_photos'));
    expect(migration, contains('location_enabled'));
    expect(migration, contains('clear_my_location'));
    expect(migration, contains('profile_locations'));
    expect(migration, contains('within_discovery_distance'));
    expect(migration, contains('update_my_discovery_preferences'));
    expect(migration, contains('target_preferred_genders'));
    expect(
      migration,
      isNot(contains('add column if not exists location extensions.geography')),
    );
  });

  test('data export is server-authenticated and covers social data', () {
    final edge =
        File('supabase/functions/export-my-data/index.ts').readAsStringSync();

    expect(edge, contains('auth.getUser'));
    expect(edge, contains('conversation_memberships'));
    expect(edge, contains('match_memberships'));
    expect(edge, contains('external_accounts'));
    expect(edge, contains('data_export_requests'));
  });

  test('profile moderation is service-only and updates verified state', () {
    final edge = File('supabase/functions/moderate-profile-content/index.ts')
        .readAsStringSync();
    expect(edge, contains('x-ortam-moderator-secret'));
    expect(edge, contains("verification_status: 'verified'"));
    expect(edge, contains("moderation_status: decision"));
    expect(edge, contains('university_memberships'));
  });
}
