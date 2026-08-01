import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/features/auth/data/demo_auth_repository.dart';
import 'package:ortam_app/features/auth/domain/auth_repository.dart';
import 'package:ortam_app/features/profile/domain/user_profile_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('demo auth creates and clears a real local session flag', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = DemoAuthRepository();

    expect(await repository.hasSession(), isFalse);
    await repository.signIn(email: 'demo@ortam.app', password: '12345678');
    expect(await repository.hasSession(), isTrue);
    expect(await LocalSessionStore.isDemoMode(), isTrue);

    await repository.signOut();
    expect(await repository.hasSession(), isFalse);
  });

  test('demo sign up reports authenticated state', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = DemoAuthRepository();

    final result = await repository.signUp(
      displayName: 'Furkan',
      username: 'furkan',
      birthDate: DateTime(2000, 1, 1),
      email: 'furkan@example.com',
      password: '12345678',
      termsVersion: '2026-08-01',
      privacyVersion: '2026-08-01',
    );

    expect(result, SignUpResult.authenticated);
    expect(await repository.hasSession(), isTrue);
  });

  test('legacy profile json remains compatible without avatar field', () {
    final profile = UserProfileData.fromJson({
      'displayName': 'Furkan',
      'bio': 'Deneme',
      'interests': ['Müzik'],
      'age': 20,
      'university': 'Akdeniz Üniversitesi',
    });

    expect(profile.avatarUrl, isEmpty);
    expect(profile.displayName, 'Furkan');
  });
}
