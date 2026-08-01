import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LocalSessionStore {
  static const _authenticatedKey = 'demo_authenticated';
  static const _demoModeKey = 'demo_mode_enabled';
  static const _onboardingKey = 'onboarding_completed';

  static Future<bool> isDemoMode() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_demoModeKey) ?? false;
  }

  static Future<void> enterDemoMode() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_demoModeKey, true);
    await preferences.setBool(_authenticatedKey, true);
  }

  static Future<void> leaveDemoMode() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_demoModeKey);
    await preferences.remove(_authenticatedKey);
  }

  static Future<bool> isAuthenticated() async {
    if (await isDemoMode()) {
      final preferences = await SharedPreferences.getInstance();
      return preferences.getBool(_authenticatedKey) ?? false;
    }

    if (SupabaseBootstrap.isInitialized) {
      return Supabase.instance.client.auth.currentSession != null;
    }

    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_authenticatedKey) ?? false;
  }

  static Future<bool> isOnboardingComplete() async {
    final preferences = await SharedPreferences.getInstance();

    if (!await isDemoMode() && SupabaseBootstrap.isInitialized) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        try {
          final row = await Supabase.instance.client
              .from('profiles')
              .select('onboarding_completed')
              .eq('id', user.id)
              .maybeSingle();
          if (row != null && row['onboarding_completed'] is bool) {
            final completed = row['onboarding_completed'] as bool;
            await preferences.setBool(_onboardingKey, completed);
            return completed;
          }
        } catch (_) {
          // Live mode is fail-closed: stale local state must never bypass a
          // required onboarding, legal update or account restriction.
          return false;
        }
      }
    }

    return preferences.getBool(_onboardingKey) ?? false;
  }

  static Future<void> markAuthenticated() => enterDemoMode();

  static Future<void> completeOnboarding() async {
    if (!await isDemoMode() && SupabaseBootstrap.isInitialized) {
      throw StateError(
        'Canlı onboarding yalnız doğrulanan atomik sunucu akışıyla tamamlanabilir.',
      );
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_onboardingKey, true);
  }

  static Future<void> clearLocalSessionFlags() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_authenticatedKey);
    await preferences.remove(_demoModeKey);
    await preferences.remove(_onboardingKey);
  }

  static Future<void> signOut() async {
    if (!await isDemoMode() && SupabaseBootstrap.isInitialized) {
      final client = Supabase.instance.client;
      if (client.auth.currentSession != null) {
        await client.auth.signOut();
      }
    }
    final preferences = await SharedPreferences.getInstance();
    final cleared = await preferences.clear();
    if (!cleared) {
      throw StateError('Bu cihazdaki oturum verileri temizlenemedi.');
    }
  }
}
