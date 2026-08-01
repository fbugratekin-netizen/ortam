import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/taste/domain/external_account.dart';

abstract final class ExternalAccountStore {
  static Future<List<ExternalAccount>> loadOwn() async {
    if (!await BackendMode.isLive()) return const [];
    final rows = await BackendMode.client
        .from('external_accounts')
        .select(
          'id,provider,status,position,profile_visible,matching_enabled,'
          'username,profile_url,avatar_url,last_synced_at,last_error_code',
        )
        .eq('user_id', BackendMode.currentUserId)
        .order('position');
    return rows
        .whereType<Map>()
        .map((row) => ExternalAccount.fromJson(Map<String, Object?>.from(row)))
        .toList(growable: false);
  }

  static Future<List<ExternalAccount>> loadPublic(String userId) async {
    if (!await BackendMode.isLive()) return const [];
    final rows = await BackendMode.client
        .from('external_accounts')
        .select(
          'id,provider,status,position,profile_visible,matching_enabled,'
          'username,profile_url,avatar_url,last_synced_at,last_error_code',
        )
        .eq('user_id', userId)
        .eq('profile_visible', true)
        .order('position');
    return rows
        .whereType<Map>()
        .map((row) => ExternalAccount.fromJson(Map<String, Object?>.from(row)))
        .where((account) => account.profileUrl != null)
        .toList(growable: false);
  }

  static Future<ExternalAuthorizationRequest> startAuthorization({
    required ExternalAccountProvider provider,
    required Uri redirectUri,
  }) async {
    _requireConnectable(provider);
    if (!await BackendMode.isLive()) {
      throw StateError('Hesap bağlama yalnızca canlı oturumda kullanılabilir.');
    }
    final response = await BackendMode.client.functions.invoke(
      'external-account-auth',
      body: {
        'action': 'start',
        'provider': provider.name,
        'redirect_uri': redirectUri.toString(),
      },
    );
    final body = _successfulBody(response.status, response.data);
    final authorizationUrl =
        Uri.tryParse(body['authorization_url'] as String? ?? '');
    final state = body['state'] as String? ?? '';
    if (authorizationUrl == null || state.isEmpty) {
      throw StateError('Sağlayıcı yetkilendirmesi başlatılamadı.');
    }
    return ExternalAuthorizationRequest(
      authorizationUrl: authorizationUrl,
      state: state,
    );
  }

  static Future<void> completeAuthorization({
    required ExternalAccountProvider provider,
    required String state,
    required Map<String, String> proof,
  }) async {
    _requireConnectable(provider);
    final response = await BackendMode.client.functions.invoke(
      'external-account-auth',
      body: {
        'action': 'complete',
        'provider': provider.name,
        'state': state,
        'proof': proof,
      },
    );
    _successfulBody(response.status, response.data);
  }

  static Future<void> refresh(ExternalAccountProvider provider) async {
    _requireConnectable(provider);
    final response = await BackendMode.client.functions.invoke(
      'external-account-sync',
      body: {'provider': provider.name},
    );
    _successfulBody(response.status, response.data);
  }

  static Future<void> connectLetterboxd(String profileUrl) async {
    if (!await BackendMode.isLive()) {
      throw StateError(
          'Profil doğrulama yalnızca canlı oturumda kullanılabilir.');
    }
    final response = await BackendMode.client.functions.invoke(
      'letterboxd-profile',
      body: {'action': 'connect', 'profile_url': profileUrl},
    );
    _successfulBody(response.status, response.data);
  }

  static Future<void> disconnect(ExternalAccountProvider provider) async {
    if (provider == ExternalAccountProvider.letterboxd) {
      final response = await BackendMode.client.functions.invoke(
        'letterboxd-profile',
        body: {'action': 'disconnect'},
      );
      _successfulBody(response.status, response.data);
      return;
    }
    final response = await BackendMode.client.functions.invoke(
      'external-account-auth',
      body: {'action': 'disconnect', 'provider': provider.name},
    );
    _successfulBody(response.status, response.data);
  }

  static Future<void> updatePreferences({
    required ExternalAccountProvider provider,
    required bool profileVisible,
    required bool matchingEnabled,
    required int position,
  }) async {
    await BackendMode.client.rpc(
      'update_my_external_account_preferences',
      params: {
        'account_provider': provider.name,
        'new_profile_visible': profileVisible,
        'new_matching_enabled': matchingEnabled,
        'new_position': position,
      },
    );
  }

  static void _requireConnectable(ExternalAccountProvider provider) {
    if (provider == ExternalAccountProvider.letterboxd) {
      throw UnsupportedError(
        'Letterboxd OAuth sağlamaz; doğrulanmış profil bağlantısı akışı kullanılır.',
      );
    }
  }

  static Map<String, Object?> _successfulBody(int status, Object? data) {
    if (status < 200 || status >= 300 || data is! Map) {
      final error = data is Map ? data['error'] : null;
      throw StateError(error as String? ?? 'Harici hesap işlemi başarısız.');
    }
    return Map<String, Object?>.from(data);
  }
}
