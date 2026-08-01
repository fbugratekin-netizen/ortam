import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/taste/domain/external_account.dart';

void main() {
  test('external account parser preserves privacy and matching separately', () {
    final account = ExternalAccount.fromJson(const {
      'id': 'account-1',
      'provider': 'steam',
      'status': 'private_profile',
      'position': 2,
      'profile_visible': true,
      'matching_enabled': false,
      'username': 'furkan',
    });
    expect(account.provider, ExternalAccountProvider.steam);
    expect(account.status, ExternalAccountStatus.privateProfile);
    expect(account.profileVisible, isTrue);
    expect(account.matchingEnabled, isFalse);
  });

  test('migration isolates credentials and makes writes server-only', () {
    final sql = File(
      'supabase/migrations/0012_external_accounts_secure_sync.sql',
    ).readAsStringSync();
    expect(sql, contains('external_account_credentials'));
    expect(sql, contains('revoke all on public.external_account_credentials'));
    expect(sql, contains('external_auth_sessions'));
    expect(sql, contains('cleanup_expired_external_auth_sessions'));
    expect(sql, contains('replace_external_provider_taste_items'));
    expect(sql, contains("provider = target_provider"));
  });

  test('provider functions enforce PKCE, OpenID verification and no tokens',
      () {
    final auth = File(
      'supabase/functions/external-account-auth/index.ts',
    ).readAsStringSync();
    final sync = File(
      'supabase/functions/external-account-sync/index.ts',
    ).readAsStringSync();
    final letterboxd = File(
      'supabase/functions/letterboxd-profile/index.ts',
    ).readAsStringSync();
    expect(auth, contains("code_challenge_method: 'S256'"));
    expect(auth, contains("openid.mode', 'check_authentication'"));
    expect(auth, contains('steam_openid_verification_failed'));
    expect(auth, contains('external_account_credentials'));
    expect(sync, contains('replace_external_provider_taste_items'));
    expect(sync, contains("status: 'private_profile'"));
    expect(sync, isNot(contains('return respond({ access_token')));
    expect(letterboxd, contains("connection_type: 'verified_profile_link'"));
    expect(letterboxd, contains("body.action === 'disconnect'"));
  });
}
