enum FriendRequestDirection { incoming, outgoing }

enum FriendRequestStatus { pending, accepted, declined, cancelled }

class FriendRequestRecord {
  const FriendRequestRecord({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.direction,
    required this.status,
    required this.createdAtEpoch,
    this.respondedAtEpoch,
  });

  final String id;
  final String userId;
  final String displayName;
  final FriendRequestDirection direction;
  final FriendRequestStatus status;
  final int createdAtEpoch;
  final int? respondedAtEpoch;

  bool get isPending => status == FriendRequestStatus.pending;

  FriendRequestRecord copyWith({
    FriendRequestStatus? status,
    int? respondedAtEpoch,
  }) {
    return FriendRequestRecord(
      id: id,
      userId: userId,
      displayName: displayName,
      direction: direction,
      status: status ?? this.status,
      createdAtEpoch: createdAtEpoch,
      respondedAtEpoch: respondedAtEpoch ?? this.respondedAtEpoch,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'userId': userId,
        'displayName': displayName,
        'direction': direction.name,
        'status': status.name,
        'createdAtEpoch': createdAtEpoch,
        'respondedAtEpoch': respondedAtEpoch,
      };

  factory FriendRequestRecord.fromJson(Map<String, Object?> json) {
    final rawDirection =
        json['direction'] as String? ?? FriendRequestDirection.outgoing.name;
    final rawStatus =
        json['status'] as String? ?? FriendRequestStatus.pending.name;
    return FriendRequestRecord(
      id: json['id'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'Kullanıcı',
      direction: FriendRequestDirection.values.firstWhere(
        (item) => item.name == rawDirection,
        orElse: () => FriendRequestDirection.outgoing,
      ),
      status: FriendRequestStatus.values.firstWhere(
        (item) => item.name == rawStatus,
        orElse: () => FriendRequestStatus.pending,
      ),
      createdAtEpoch: (json['createdAtEpoch'] as num?)?.toInt() ?? 0,
      respondedAtEpoch: (json['respondedAtEpoch'] as num?)?.toInt(),
    );
  }
}
