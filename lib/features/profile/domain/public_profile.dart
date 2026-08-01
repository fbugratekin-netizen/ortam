class PublicProfile {
  const PublicProfile({
    required this.id,
    required this.displayName,
    required this.age,
    required this.university,
    required this.district,
    required this.bio,
    required this.interests,
    this.isVerified = true,
    this.isUniversityVerified = false,
    this.avatarUrl = '',
    this.distanceKm,
    this.isOnline,
  });

  final String id;
  final String displayName;
  final int age;
  final String university;
  final String district;
  final String bio;
  final List<String> interests;
  final bool isVerified;
  final bool isUniversityVerified;
  final String avatarUrl;
  final double? distanceKm;
  final bool? isOnline;
}
