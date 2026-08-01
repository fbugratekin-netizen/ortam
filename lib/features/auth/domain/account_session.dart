class AccountSession {
  const AccountSession({
    required this.id,
    required this.authSessionId,
    required this.deviceLabel,
    required this.platform,
    required this.lastSeenAt,
    required this.current,
    this.revokedAt,
  });

  final String id;
  final String authSessionId;
  final String deviceLabel;
  final String platform;
  final DateTime lastSeenAt;
  final DateTime? revokedAt;
  final bool current;
}
