class SocialPlan {
  const SocialPlan({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.category,
    required this.city,
    required this.district,
    required this.startsAt,
    required this.capacity,
    required this.participantIds,
    required this.createdAt,
    this.venueName,
    this.description,
    this.isSponsored = false,
  });

  final String id;
  final String ownerId;
  final String title;
  final String category;
  final String city;
  final String district;
  final DateTime startsAt;
  final int capacity;
  final List<String> participantIds;
  final DateTime createdAt;
  final String? venueName;
  final String? description;
  final bool isSponsored;
}
