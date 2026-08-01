import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/plus/domain/plus_entitlement.dart';

class PlusStoreCatalog {
  const PlusStoreCatalog({
    required this.available,
    this.monthly,
    this.yearly,
    this.error,
  });

  final bool available;
  final ProductDetails? monthly;
  final ProductDetails? yearly;
  final String? error;
}

class PlusPurchaseService {
  PlusPurchaseService({
    required this.onVerified,
    required this.onError,
    required this.onPending,
  });

  static const monthlyProductId = String.fromEnvironment(
    'PLUS_MONTHLY_PRODUCT_ID',
    defaultValue: 'ortam_plus_monthly',
  );
  static const yearlyProductId = String.fromEnvironment(
    'PLUS_YEARLY_PRODUCT_ID',
    defaultValue: 'ortam_plus_yearly',
  );

  final Future<void> Function() onVerified;
  final void Function(String message) onError;
  final void Function(bool pending) onPending;
  final InAppPurchase _purchase = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  PlusStoreCatalog _catalog = const PlusStoreCatalog(available: false);

  PlusStoreCatalog get catalog => _catalog;

  Future<PlusStoreCatalog> initialize() async {
    _subscription ??= _purchase.purchaseStream.listen(
      _handlePurchases,
      onError: (Object error) => onError('Mağaza bağlantısı kesildi: $error'),
    );
    final available = await _purchase.isAvailable();
    if (!available) {
      return _catalog = const PlusStoreCatalog(
        available: false,
        error: 'Google Play bu cihazda kullanılamıyor.',
      );
    }
    final response = await _purchase.queryProductDetails({
      monthlyProductId,
      yearlyProductId,
    });
    if (response.error != null || response.notFoundIDs.isNotEmpty) {
      return _catalog = PlusStoreCatalog(
        available: false,
        error: response.error?.message ??
            'Plus mağaza ürünleri yayın yapılandırmasında bulunamadı.',
      );
    }
    ProductDetails? find(String id) =>
        response.productDetails.where((item) => item.id == id).firstOrNull;
    final monthly = find(monthlyProductId);
    final yearly = find(yearlyProductId);
    return _catalog = PlusStoreCatalog(
      available: monthly != null && yearly != null,
      monthly: monthly,
      yearly: yearly,
    );
  }

  Future<void> buy(PlusBillingPeriod period) async {
    final product =
        period == PlusBillingPeriod.yearly ? _catalog.yearly : _catalog.monthly;
    if (!_catalog.available || product == null) {
      throw StateError(_catalog.error ?? 'Seçilen Plus ürünü kullanılamıyor.');
    }
    final started = await _purchase.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );
    if (!started) throw StateError('Google Play satın alma ekranı açılamadı.');
  }

  Future<void> restore() => _purchase.restorePurchases();

  Future<void> _handlePurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (![monthlyProductId, yearlyProductId].contains(purchase.productID)) {
        continue;
      }
      if (purchase.status == PurchaseStatus.pending) {
        onPending(true);
        continue;
      }
      if (purchase.status == PurchaseStatus.error) {
        onPending(false);
        onError(purchase.error?.message ?? 'Satın alma başarısız.');
      } else if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        await _verify(purchase);
      } else if (purchase.status == PurchaseStatus.canceled) {
        onPending(false);
      }
      if (purchase.pendingCompletePurchase) {
        await _purchase.completePurchase(purchase);
      }
    }
  }

  Future<void> _verify(PurchaseDetails purchase) async {
    onPending(true);
    try {
      final token = purchase.verificationData.serverVerificationData.trim();
      if (token.isEmpty) throw StateError('Google Play makbuzu alınamadı.');
      final response = await BackendMode.client.functions.invoke(
        'verify-plus-purchase',
        body: {'purchaseToken': token, 'productId': purchase.productID},
      );
      if (response.status < 200 || response.status >= 300) {
        final data = response.data;
        final error = data is Map ? data['error'] : null;
        throw StateError(error as String? ?? 'Makbuz doğrulanamadı.');
      }
      await onVerified();
    } catch (error) {
      onError('$error');
    } finally {
      onPending(false);
    }
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
  }
}
