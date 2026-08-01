import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/features/auth/domain/account_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class AccountGateStore {
  static Future<AccountGateDestination> destination() async {
    if (!await LocalSessionStore.isAuthenticated()) {
      return AccountGateDestination.welcome;
    }
    if (await LocalSessionStore.isDemoMode() ||
        !SupabaseBootstrap.isInitialized) {
      return await LocalSessionStore.isOnboardingComplete()
          ? AccountGateDestination.home
          : AccountGateDestination.onboarding;
    }
    final gate = await load();
    return gate.destination;
  }

  static Future<AccountGate> load() async {
    if (!SupabaseBootstrap.isInitialized || !await BackendMode.isLive()) {
      throw StateError('Canlı hesap kapısı için oturum gerekli.');
    }
    final raw = await Supabase.instance.client.rpc('get_my_account_gate');
    final row = raw is List && raw.isNotEmpty ? raw.first : raw;
    if (row is! Map) throw StateError('Hesap durumu doğrulanamadı.');
    return AccountGate.fromJson(Map<String, Object?>.from(row));
  }

  static Future<void> completeOnboarding({
    required String bio,
    required List<String> interests,
    required String avatarUrl,
    required String purpose,
    required String neighborhoodSlug,
  }) async {
    await Supabase.instance.client.rpc(
      'complete_my_onboarding',
      params: {
        'new_bio': bio,
        'new_interests': interests,
        'new_avatar_url': avatarUrl,
        'new_purpose': purpose,
        'new_neighborhood_slug': neighborhoodSlug,
      },
    );
  }

  static Future<void> completeOAuthRegistration({
    required String username,
    required DateTime birthDate,
    required String termsVersion,
    required String privacyVersion,
  }) async {
    await Supabase.instance.client.rpc(
      'complete_my_oauth_registration',
      params: {
        'new_username': username,
        'new_birth_date': birthDate.toIso8601String().split('T').first,
        'terms_version': termsVersion,
        'privacy_version': privacyVersion,
      },
    );
  }

  static Future<String> submitAppeal(String reason) async {
    final raw = await Supabase.instance.client.rpc(
      'submit_my_account_appeal',
      params: {'appeal_reason': reason.trim()},
    );
    return raw as String? ?? '';
  }
}
