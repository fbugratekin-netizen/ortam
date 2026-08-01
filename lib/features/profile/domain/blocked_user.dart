class BlockedUser {
  const BlockedUser({
    required this.id,
    required this.displayName,
    required this.blockedAt,
  });

  final String id;
  final String displayName;
  final DateTime blockedAt;

  Map<String, Object?> toJson() => {
        'id': id,
        'displayName': displayName,
        'blockedAt': blockedAt.toIso8601String(),
      };

  factory BlockedUser.fromJson(Map<String, Object?> json) {
    return BlockedUser(
      id: json['id'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'Kullanıcı',
      blockedAt: DateTime.tryParse(json['blockedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
