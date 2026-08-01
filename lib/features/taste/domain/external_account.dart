enum ExternalAccountProvider { spotify, letterboxd, steam }

enum ExternalAccountStatus {
  connected,
  syncing,
  syncPending,
  privateProfile,
  expired,
  error,
  disconnected,
}

class ExternalAccount {
  const ExternalAccount({
    required this.id,
    required this.provider,
    required this.status,
    required this.position,
    required this.profileVisible,
    required this.matchingEnabled,
    this.username,
    this.profileUrl,
    this.avatarUrl,
    this.lastSyncedAt,
    this.lastErrorCode,
  });

  final String id;
  final ExternalAccountProvider provider;
  final ExternalAccountStatus status;
  final int position;
  final bool profileVisible;
  final bool matchingEnabled;
  final String? username;
  final String? profileUrl;
  final String? avatarUrl;
  final DateTime? lastSyncedAt;
  final String? lastErrorCode;

  bool get canRefresh =>
      status == ExternalAccountStatus.connected ||
      status == ExternalAccountStatus.privateProfile ||
      status == ExternalAccountStatus.error;

  factory ExternalAccount.fromJson(Map<String, Object?> json) {
    final providerName = json['provider'] as String? ?? '';
    final statusName = (json['status'] as String? ?? '').replaceAllMapped(
      RegExp(r'_([a-z])'),
      (match) => match.group(1)!.toUpperCase(),
    );
    return ExternalAccount(
      id: json['id'] as String? ?? '',
      provider: ExternalAccountProvider.values.firstWhere(
        (value) => value.name == providerName,
        orElse: () => throw FormatException('Bilinmeyen hesap sağlayıcısı.'),
      ),
      status: ExternalAccountStatus.values.firstWhere(
        (value) => value.name == statusName,
        orElse: () => ExternalAccountStatus.error,
      ),
      position: (json['position'] as num?)?.toInt() ?? 0,
      profileVisible: json['profile_visible'] as bool? ?? true,
      matchingEnabled: json['matching_enabled'] as bool? ?? true,
      username: json['username'] as String?,
      profileUrl: json['profile_url'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      lastSyncedAt: DateTime.tryParse(json['last_synced_at'] as String? ?? ''),
      lastErrorCode: json['last_error_code'] as String?,
    );
  }
}

class ExternalAuthorizationRequest {
  const ExternalAuthorizationRequest({
    required this.authorizationUrl,
    required this.state,
  });

  final Uri authorizationUrl;
  final String state;
}
