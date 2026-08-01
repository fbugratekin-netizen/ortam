import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/features/auth/domain/auth_repository.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';

class DemoAuthRepository implements AuthRepository {
  @override
  Future<bool> hasSession() => LocalSessionStore.isAuthenticated();

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await LocalSessionStore.enterDemoMode();
  }

  @override
  Future<SignUpResult> signUp({
    required String displayName,
    required String username,
    required DateTime birthDate,
    required String email,
    required String password,
    required String termsVersion,
    required String privacyVersion,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await LocalSessionStore.enterDemoMode();
    final profile = await LocalProfileStore.load();
    await LocalProfileStore.save(
      profile.copyWith(displayName: displayName.trim()),
    );
    return SignUpResult.authenticated;
  }

  @override
  Future<void> resetPassword({required String email}) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  @override
  Future<void> resendConfirmation({required String email}) async {}

  @override
  Future<void> updatePassword({required String password}) async {}

  @override
  Future<void> signInWithGoogle() async {
    await LocalSessionStore.enterDemoMode();
  }

  @override
  Future<void> signInWithApple() async {
    await LocalSessionStore.enterDemoMode();
  }

  @override
  Future<void> signOut() => LocalSessionStore.signOut();
}
