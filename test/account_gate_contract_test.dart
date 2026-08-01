import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/auth/domain/account_gate.dart';

void main() {
  test('account gate orders security checks before onboarding', () {
    AccountGate gate({
      bool email = true,
      bool identity = true,
      bool onboarding = true,
      bool legal = true,
      String status = 'active',
    }) =>
        AccountGate(
          emailConfirmed: email,
          identityComplete: identity,
          onboardingCompleted: onboarding,
          accountStatus: status,
          legalCurrent: legal,
        );

    expect(gate(status: 'suspended').destination,
        AccountGateDestination.restricted);
    expect(gate(email: false).destination,
        AccountGateDestination.emailVerification);
    expect(gate(identity: false).destination,
        AccountGateDestination.identityCompletion);
    expect(
        gate(onboarding: false).destination, AccountGateDestination.onboarding);
    expect(gate().destination, AccountGateDestination.home);
  });

  test('registration and onboarding authority are enforced in SQL', () {
    final sql = File(
      'supabase/migrations/0015_auth_age_legal_onboarding_gate.sql',
    ).readAsStringSync();
    expect(sql, contains('minimum_age_18_required'));
    expect(sql, contains('profiles_username_unique'));
    expect(sql, contains('user_legal_acceptances'));
    expect(sql, contains('current_legal_acceptance_required'));
    expect(sql, contains('complete_my_oauth_registration'));
    expect(sql, contains('complete_my_onboarding'));
    expect(sql, contains('email_confirmation_required'));
    expect(sql, contains('protect_profile_authority_columns'));
    expect(sql, contains('get_my_account_gate'));
    expect(sql, contains('submit_my_account_appeal'));
  });

  test('live onboarding no longer trusts a local completion flag', () {
    final session = File(
      'lib/core/storage/local_session_store.dart',
    ).readAsStringSync();
    final onboarding = File(
      'lib/features/onboarding/presentation/onboarding_screen.dart',
    ).readAsStringSync();
    expect(session, contains('Live mode is fail-closed'));
    expect(session, contains('atomik sunucu akışıyla'));
    expect(onboarding, contains('AccountGateStore.completeOnboarding'));
    expect(onboarding, isNot(contains("child: const Text('Atla')")));
  });

  test('device sessions use the verified auth session and real others signout',
      () {
    final sql = File(
      'supabase/migrations/0016_account_sessions.sql',
    ).readAsStringSync();
    final edge = File(
      'supabase/functions/session-management/index.ts',
    ).readAsStringSync();
    expect(sql, contains('auth_session_id uuid not null'));
    expect(sql, contains('account_sessions_own_read'));
    expect(edge, contains('await userClient.auth.getUser()'));
    expect(edge, contains("session_id"));
    expect(edge, contains("signOut({ scope: 'others' })"));
    expect(edge, contains("body.action === 'register'"));
  });
}
