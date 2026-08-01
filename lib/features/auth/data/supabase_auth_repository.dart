import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/features/auth/domain/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseClient get _client {
    if (!SupabaseBootstrap.isInitialized) {
      throw StateError('Supabase yapılandırılmadı.');
    }
    return Supabase.instance.client;
  }

  @override
  Future<bool> hasSession() async => _client.auth.currentSession != null;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    await LocalSessionStore.leaveDemoMode();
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
    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo: 'ortam://auth-callback/confirmed',
      data: {
        'display_name': displayName.trim(),
        'username': username.trim().toLowerCase(),
        'birth_date': birthDate.toIso8601String().split('T').first,
        'terms_version': termsVersion,
        'privacy_version': privacyVersion,
      },
    );
    await LocalSessionStore.leaveDemoMode();
    return response.session == null
        ? SignUpResult.emailConfirmationRequired
        : SignUpResult.authenticated;
  }

  @override
  Future<void> resetPassword({required String email}) async {
    await _client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: 'ortam://auth-callback/recovery',
    );
  }

  @override
  Future<void> resendConfirmation({required String email}) =>
      _client.auth.resend(type: OtpType.signup, email: email.trim());

  @override
  Future<void> updatePassword({required String password}) async {
    await _client.auth.updateUser(UserAttributes(password: password));
  }

  @override
  Future<void> signInWithGoogle() async {
    final opened = await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: 'ortam://auth-callback/oauth',
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
    if (!opened) throw StateError('Google giriş ekranı açılamadı.');
  }

  @override
  Future<void> signInWithApple() async {
    final opened = await _client.auth.signInWithOAuth(
      OAuthProvider.apple,
      redirectTo: 'ortam://auth-callback/oauth',
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
    if (!opened) throw StateError('Apple giriş ekranı açılamadı.');
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
    await LocalSessionStore.clearLocalSessionFlags();
  }
}
