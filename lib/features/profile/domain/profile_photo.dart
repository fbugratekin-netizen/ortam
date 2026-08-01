enum ProfilePhotoModeration { pending, approved, rejected }

class ProfilePhoto {
  const ProfilePhoto({
    required this.id,
    required this.storagePath,
    required this.url,
    required this.displayOrder,
    required this.moderation,
    this.rejectionReason,
  });

  final String id;
  final String storagePath;
  final String url;
  final int displayOrder;
  final ProfilePhotoModeration moderation;
  final String? rejectionReason;

  Map<String, Object?> toJson() => {
        'id': id,
        'storagePath': storagePath,
        'url': url,
        'displayOrder': displayOrder,
        'moderation': moderation.name,
        'rejectionReason': rejectionReason,
      };

  factory ProfilePhoto.fromJson(Map<String, Object?> json) => ProfilePhoto(
        id: json['id'] as String? ?? '',
        storagePath: json['storagePath'] as String? ?? '',
        url: json['url'] as String? ?? '',
        displayOrder: (json['displayOrder'] as num?)?.toInt() ?? 0,
        moderation: ProfilePhotoModeration.values.firstWhere(
          (value) => value.name == json['moderation'],
          orElse: () => ProfilePhotoModeration.pending,
        ),
        rejectionReason: json['rejectionReason'] as String?,
      );
}
