import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/profile/data/local_blocked_users_store.dart';
import 'package:ortam_app/features/profile/data/local_privacy_settings_store.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/profile/domain/privacy_settings.dart';
import 'package:ortam_app/features/profile/domain/user_profile_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('privacy settings persist including anonymous mode', () async {
    SharedPreferences.setMockInitialValues({});

    const expected = PrivacySettings(
      allowDiscovery: true,
      showDistance: false,
      showOnline: false,
      anonymousMode: true,
    );
    await LocalPrivacySettingsStore.save(expected);
    final actual = await LocalPrivacySettingsStore.load();

    expect(actual.allowDiscovery, isTrue);
    expect(actual.showDistance, isFalse);
    expect(actual.showOnline, isFalse);
    expect(actual.anonymousMode, isTrue);
  });

  test('profile edits persist', () async {
    SharedPreferences.setMockInitialValues({});

    const expected = UserProfileData(
      displayName: 'Furkan',
      bio: 'Yeni insanlarla tanışmayı seviyorum.',
      interests: ['Müzik', 'Spor', 'Kahve'],
      age: 22,
      university: 'Akdeniz Üniversitesi',
      avatarUrl: '',
    );
    await LocalProfileStore.save(expected);
    final actual = await LocalProfileStore.load();

    expect(actual.displayName, 'Furkan');
    expect(actual.bio, expected.bio);
    expect(actual.interests, expected.interests);
  });

  test('blocked user can be added, removed, and empty state stays empty',
      () async {
    SharedPreferences.setMockInitialValues({});

    expect(await LocalBlockedUsersStore.load(), isEmpty);
    await LocalBlockedUsersStore.block(id: 'lara', displayName: 'Lara');
    expect(await LocalBlockedUsersStore.load(), hasLength(1));

    await LocalBlockedUsersStore.unblock('lara');
    expect(await LocalBlockedUsersStore.load(), isEmpty);
  });

  test('new plan is persisted in selected neighborhood', () async {
    SharedPreferences.setMockInitialValues({});

    final created = await LocalPlanStore.create(
      neighborhoodId: 'konyaalti',
      title: 'Test kahve planı',
      category: 'Kahve',
      time: 'Bugün 20:00',
      venue: 'Beach Park',
      capacity: 6,
      hostName: 'Furkan',
    );
    final plans = await LocalPlanStore.loadForNeighborhood('konyaalti');

    expect(plans.any((item) => item.id == created.id), isTrue);
    expect(created.participants, 1);
    expect(created.participantProfiles.single.displayName, 'Furkan');
  });
}
