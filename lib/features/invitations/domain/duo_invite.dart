enum DuoInviteStatus { pending, accepted, expired }

class DuoInvite {
  const DuoInvite({
    required this.code,
    required this.inviterName,
    required this.createdAtEpoch,
    this.status = DuoInviteStatus.pending,
    this.joinedFriendName,
    this.lobbyId,
  });

  final String code;
  final String inviterName;
  final int createdAtEpoch;
  final DuoInviteStatus status;
  final String? joinedFriendName;
  final String? lobbyId;

  DuoInvite copyWith({
    DuoInviteStatus? status,
    String? joinedFriendName,
    String? lobbyId,
  }) {
    return DuoInvite(
      code: code,
      inviterName: inviterName,
      createdAtEpoch: createdAtEpoch,
      status: status ?? this.status,
      joinedFriendName: joinedFriendName ?? this.joinedFriendName,
      lobbyId: lobbyId ?? this.lobbyId,
    );
  }

  Map<String, Object?> toJson() => {
        'code': code,
        'inviterName': inviterName,
        'createdAtEpoch': createdAtEpoch,
        'status': status.name,
        'joinedFriendName': joinedFriendName,
        'lobbyId': lobbyId,
      };

  factory DuoInvite.fromJson(Map<String, Object?> json) {
    final statusName =
        json['status'] as String? ?? DuoInviteStatus.pending.name;
    final status = DuoInviteStatus.values.firstWhere(
      (item) => item.name == statusName,
      orElse: () => DuoInviteStatus.pending,
    );
    return DuoInvite(
      code: json['code'] as String? ?? '',
      inviterName: json['inviterName'] as String? ?? 'ORTAM kullanıcısı',
      createdAtEpoch: (json['createdAtEpoch'] as num?)?.toInt() ?? 0,
      status: status,
      joinedFriendName: json['joinedFriendName'] as String?,
      lobbyId: json['lobbyId'] as String?,
    );
  }
}
