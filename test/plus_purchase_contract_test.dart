import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/plus/data/plus_purchase_service.dart';

void main() {
  test('store product ids have stable production defaults', () {
    expect(PlusPurchaseService.monthlyProductId, 'ortam_plus_monthly');
    expect(PlusPurchaseService.yearlyProductId, 'ortam_plus_yearly');
  });

  test('paid taste settings are RPC-only and entitlement checked', () {
    final sql = File(
      'supabase/migrations/0014_plus_server_authority.sql',
    ).readAsStringSync();
    expect(sql, contains('drop policy if exists taste_preferences_own'));
    expect(sql, contains('update_my_taste_matching_preferences'));
    expect(sql, contains('if not public.has_active_plus(auth.uid())'));
    expect(sql, contains('plus_purchase_credentials'));
    expect(sql, contains('revoke all on public.plus_purchase_credentials'));
  });

  test('purchase verification and lifecycle sync stay server-side', () {
    final verify = File(
      'supabase/functions/verify-plus-purchase/index.ts',
    ).readAsStringSync();
    final sync = File(
      'supabase/functions/sync-plus-entitlements/index.ts',
    ).readAsStringSync();
    expect(verify, contains('purchases/subscriptionsv2/tokens'));
    expect(verify, contains('plus_purchase_credentials'));
    expect(verify, contains('purchase_token_hash'));
    expect(sync, contains('PLUS_SYNC_CRON_SECRET'));
    expect(sync, contains('SUBSCRIPTION_STATE_IN_GRACE_PERIOD'));
    expect(sync, contains("'cancelled'"));
    expect(sync, contains("'expired'"));
  });

  test('client delegates receipt validation to the Edge Function', () {
    final client = File(
      'lib/features/plus/data/plus_purchase_service.dart',
    ).readAsStringSync();
    expect(client, contains("'verify-plus-purchase'"));
    expect(client, contains('serverVerificationData'));
    expect(client, contains('completePurchase'));
    expect(client, contains('restorePurchases'));
  });
}
