import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/profile/data/local_discovery_preferences_store.dart';
import 'package:ortam_app/features/profile/domain/discovery_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('discovery preferences persist and load', () async {
    SharedPreferences.setMockInitialValues({});

    const expected = DiscoveryPreferences(
      purpose: 'Kahve',
      minimumAge: 21,
      maximumAge: 31,
      maximumDistanceKm: 14,
      verifiedOnly: false,
      neighborhoodId: 'lara',
      gender: 'woman',
      preferredGenders: {'woman', 'non_binary'},
    );

    await LocalDiscoveryPreferencesStore.save(expected);
    final actual = await LocalDiscoveryPreferencesStore.load();

    expect(actual.purpose, expected.purpose);
    expect(actual.minimumAge, expected.minimumAge);
    expect(actual.maximumAge, expected.maximumAge);
    expect(actual.maximumDistanceKm, expected.maximumDistanceKm);
    expect(actual.verifiedOnly, expected.verifiedOnly);
    expect(actual.neighborhoodId, expected.neighborhoodId);
    expect(actual.gender, expected.gender);
    expect(actual.preferredGenders, expected.preferredGenders);
  });
}
