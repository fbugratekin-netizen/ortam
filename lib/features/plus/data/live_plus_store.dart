import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/plus/domain/plus_entitlement.dart';

abstract final class LivePlusStore {
  static Future<PlusEntitlement> load() async {
    final row = await BackendMode.client
        .from('plus_entitlements')
        .select('billing_period,status,started_at,expires_at')
        .eq('user_id', BackendMode.currentUserId)
        .maybeSingle();
    if (row == null) return PlusEntitlement.inactive;
    final status = BackendParsers.string(row['status']);
    final expiresAt = BackendParsers.dateTime(row['expires_at']);
    final active = (status == 'active' || status == 'grace') &&
        expiresAt != null &&
        expiresAt.isAfter(DateTime.now());
    return PlusEntitlement(
      isActive: active,
      period: BackendParsers.string(row['billing_period']) == 'yearly'
          ? PlusBillingPeriod.yearly
          : PlusBillingPeriod.monthly,
      startedAtEpoch:
          BackendParsers.dateTime(row['started_at'])?.millisecondsSinceEpoch,
      expiresAtEpoch: expiresAt?.millisecondsSinceEpoch,
      isPreview: false,
    );
  }
}
