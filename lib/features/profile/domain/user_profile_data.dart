class UserProfileData {
  const UserProfileData({
    required this.displayName,
    required this.bio,
    required this.interests,
    required this.age,
    required this.university,
    required this.avatarUrl,
    this.verificationStatus = 'unverified',
  });

  static const defaults = UserProfileData(
    displayName: 'Selin',
    bio: 'Kahve, müzik ve sahil yürüyüşlerini seviyorum.',
    interests: ['Kahve', 'Müzik', 'Seyahat', 'Spor'],
    age: 22,
    university: 'Akdeniz Üniversitesi',
    avatarUrl: '',
    verificationStatus: 'unverified',
  );

  static const empty = UserProfileData(
    displayName: 'Kullanıcı',
    bio: '',
    interests: [],
    age: 18,
    university: '',
    avatarUrl: '',
    verificationStatus: 'unverified',
  );

  final String displayName;
  final String bio;
  final List<String> interests;
  final int age;
  final String university;
  final String avatarUrl;
  final String verificationStatus;

  UserProfileData copyWith({
    String? displayName,
    String? bio,
    List<String>? interests,
    int? age,
    String? university,
    String? avatarUrl,
    String? verificationStatus,
  }) {
    return UserProfileData(
      displayName: displayName ?? this.displayName,
      bio: bio ?? this.bio,
      interests: interests ?? this.interests,
      age: age ?? this.age,
      university: university ?? this.university,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      verificationStatus: verificationStatus ?? this.verificationStatus,
    );
  }

  Map<String, Object?> toJson() => {
        'displayName': displayName,
        'bio': bio,
        'interests': interests,
        'age': age,
        'university': university,
        'avatarUrl': avatarUrl,
        'verificationStatus': verificationStatus,
      };

  factory UserProfileData.fromJson(Map<String, Object?> json) {
    final rawInterests = json['interests'];
    return UserProfileData(
      displayName: (json['displayName'] as String?)?.trim().isNotEmpty == true
          ? (json['displayName'] as String).trim()
          : defaults.displayName,
      bio: (json['bio'] as String?) ?? defaults.bio,
      interests: rawInterests is List
          ? rawInterests.whereType<String>().toList(growable: false)
          : defaults.interests,
      age: ((json['age'] as num?)?.toInt() ?? defaults.age)
          .clamp(18, 99)
          .toInt(),
      university: (json['university'] as String?) ?? defaults.university,
      avatarUrl: (json['avatarUrl'] as String?) ?? '',
      verificationStatus:
          (json['verificationStatus'] as String?) ?? 'unverified',
    );
  }
}
