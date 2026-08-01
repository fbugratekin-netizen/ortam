class OrtamUser {
  const OrtamUser({
    required this.id,
    required this.displayName,
    required this.birthDate,
    required this.city,
    required this.district,
    required this.photoUrls,
    required this.interests,
    required this.createdAt,
    this.bio,
    this.universityId,
    this.isUniversityVerified = false,
    this.isIdentityVerified = false,
    this.isBanned = false,
  });

  final String id;
  final String displayName;
  final DateTime birthDate;
  final String city;
  final String district;
  final List<String> photoUrls;
  final List<String> interests;
  final DateTime createdAt;
  final String? bio;
  final String? universityId;
  final bool isUniversityVerified;
  final bool isIdentityVerified;
  final bool isBanned;
}
