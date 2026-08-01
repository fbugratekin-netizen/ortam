class CampusComment {
  const CampusComment({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.createdAtEpoch,
    this.parentCommentId,
    this.likeCount = 0,
    this.likedByMe = false,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String body;
  final int createdAtEpoch;
  final String? parentCommentId;
  final int likeCount;
  final bool likedByMe;

  CampusComment copyWith({
    int? likeCount,
    bool? likedByMe,
  }) {
    return CampusComment(
      id: id,
      authorId: authorId,
      authorName: authorName,
      body: body,
      createdAtEpoch: createdAtEpoch,
      parentCommentId: parentCommentId,
      likeCount: likeCount ?? this.likeCount,
      likedByMe: likedByMe ?? this.likedByMe,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'authorId': authorId,
        'authorName': authorName,
        'body': body,
        'createdAtEpoch': createdAtEpoch,
        'parentCommentId': parentCommentId,
        'likeCount': likeCount,
        'likedByMe': likedByMe,
      };

  factory CampusComment.fromJson(Map<String, Object?> json) {
    return CampusComment(
      id: json['id'] as String? ?? '',
      authorId: json['authorId'] as String? ?? '',
      authorName: json['authorName'] as String? ?? 'Öğrenci',
      body: json['body'] as String? ?? '',
      createdAtEpoch: (json['createdAtEpoch'] as num?)?.toInt() ?? 0,
      parentCommentId: json['parentCommentId'] as String?,
      likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
      likedByMe: json['likedByMe'] as bool? ?? false,
    );
  }
}

class CampusPost {
  const CampusPost({
    required this.id,
    required this.universityId,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.createdAtEpoch,
    required this.likeCount,
    required this.likedByMe,
    required this.comments,
    this.sharedPlanId,
  });

  final String id;
  final String universityId;
  final String authorId;
  final String authorName;
  final String body;
  final int createdAtEpoch;
  final int likeCount;
  final bool likedByMe;
  final List<CampusComment> comments;
  final String? sharedPlanId;

  bool get mine => authorId == 'current_user';

  CampusPost copyWith({
    int? likeCount,
    bool? likedByMe,
    List<CampusComment>? comments,
    String? sharedPlanId,
  }) {
    return CampusPost(
      id: id,
      universityId: universityId,
      authorId: authorId,
      authorName: authorName,
      body: body,
      createdAtEpoch: createdAtEpoch,
      likeCount: likeCount ?? this.likeCount,
      likedByMe: likedByMe ?? this.likedByMe,
      comments: comments ?? this.comments,
      sharedPlanId: sharedPlanId ?? this.sharedPlanId,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'universityId': universityId,
        'authorId': authorId,
        'authorName': authorName,
        'body': body,
        'createdAtEpoch': createdAtEpoch,
        'likeCount': likeCount,
        'likedByMe': likedByMe,
        'comments': comments.map((item) => item.toJson()).toList(),
        'sharedPlanId': sharedPlanId,
      };

  factory CampusPost.fromJson(Map<String, Object?> json) {
    final rawComments = json['comments'];
    return CampusPost(
      id: json['id'] as String? ?? '',
      universityId: json['universityId'] as String? ?? 'akdeniz',
      authorId: json['authorId'] as String? ?? 'student',
      authorName: json['authorName'] as String? ?? 'Doğrulanmış öğrenci',
      body: json['body'] as String? ?? '',
      createdAtEpoch: (json['createdAtEpoch'] as num?)?.toInt() ?? 0,
      likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
      likedByMe: json['likedByMe'] as bool? ?? false,
      comments: rawComments is List
          ? rawComments
              .whereType<Map>()
              .map(
                (item) => CampusComment.fromJson(
                  Map<String, Object?>.from(item),
                ),
              )
              .where((item) => item.id.isNotEmpty)
              .toList(growable: false)
          : const [],
      sharedPlanId: json['sharedPlanId'] as String?,
    );
  }
}
