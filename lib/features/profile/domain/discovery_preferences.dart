class DiscoveryPreferences {
  const DiscoveryPreferences({
    required this.purpose,
    required this.minimumAge,
    required this.maximumAge,
    required this.maximumDistanceKm,
    required this.verifiedOnly,
    required this.neighborhoodId,
    this.gender = 'unspecified',
    this.preferredGenders = const {},
  });

  static const defaults = DiscoveryPreferences(
    purpose: 'Yeni arkadaş',
    minimumAge: 18,
    maximumAge: 27,
    maximumDistanceKm: 8,
    verifiedOnly: true,
    neighborhoodId: 'konyaalti',
    gender: 'unspecified',
    preferredGenders: {},
  );

  final String purpose;
  final int minimumAge;
  final int maximumAge;
  final int maximumDistanceKm;
  final bool verifiedOnly;
  final String neighborhoodId;
  final String gender;
  final Set<String> preferredGenders;

  DiscoveryPreferences copyWith({
    String? purpose,
    int? minimumAge,
    int? maximumAge,
    int? maximumDistanceKm,
    bool? verifiedOnly,
    String? neighborhoodId,
    String? gender,
    Set<String>? preferredGenders,
  }) {
    return DiscoveryPreferences(
      purpose: purpose ?? this.purpose,
      minimumAge: minimumAge ?? this.minimumAge,
      maximumAge: maximumAge ?? this.maximumAge,
      maximumDistanceKm: maximumDistanceKm ?? this.maximumDistanceKm,
      verifiedOnly: verifiedOnly ?? this.verifiedOnly,
      neighborhoodId: neighborhoodId ?? this.neighborhoodId,
      gender: gender ?? this.gender,
      preferredGenders: preferredGenders ?? this.preferredGenders,
    );
  }
}
