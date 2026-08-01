enum ProfileLinkProvider {
  spotify,
  letterboxd,
  steam,
  instagram,
  x,
  website,
}

extension ProfileLinkProviderX on ProfileLinkProvider {
  String get label => switch (this) {
        ProfileLinkProvider.spotify => 'Spotify',
        ProfileLinkProvider.letterboxd => 'Letterboxd',
        ProfileLinkProvider.steam => 'Steam',
        ProfileLinkProvider.instagram => 'Instagram',
        ProfileLinkProvider.x => 'X',
        ProfileLinkProvider.website => 'Web sitesi',
      };

  String get hostHint => switch (this) {
        ProfileLinkProvider.spotify => 'open.spotify.com',
        ProfileLinkProvider.letterboxd => 'letterboxd.com',
        ProfileLinkProvider.steam => 'steamcommunity.com',
        ProfileLinkProvider.instagram => 'instagram.com',
        ProfileLinkProvider.x => 'x.com',
        ProfileLinkProvider.website => 'https://',
      };
}

class ProfileLink {
  const ProfileLink({
    required this.id,
    required this.provider,
    required this.url,
    required this.position,
    this.isVisible = true,
    this.customLabel,
  });

  final String id;
  final ProfileLinkProvider provider;
  final String url;
  final int position;
  final bool isVisible;
  final String? customLabel;

  String get label {
    final value = customLabel?.trim();
    return value == null || value.isEmpty ? provider.label : value;
  }

  ProfileLink copyWith({
    String? url,
    int? position,
    bool? isVisible,
    String? customLabel,
  }) {
    return ProfileLink(
      id: id,
      provider: provider,
      url: url ?? this.url,
      position: position ?? this.position,
      isVisible: isVisible ?? this.isVisible,
      customLabel: customLabel ?? this.customLabel,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'provider': provider.name,
        'url': url,
        'position': position,
        'isVisible': isVisible,
        'customLabel': customLabel,
      };

  factory ProfileLink.fromJson(Map<String, Object?> json) {
    final providerName = json['provider'] as String? ?? '';
    final provider = ProfileLinkProvider.values.firstWhere(
      (item) => item.name == providerName,
      orElse: () => ProfileLinkProvider.website,
    );
    return ProfileLink(
      id: json['id'] as String? ?? '',
      provider: provider,
      url: json['url'] as String? ?? '',
      position: (json['position'] as num?)?.toInt() ?? 0,
      isVisible: json['isVisible'] as bool? ?? true,
      customLabel: json['customLabel'] as String?,
    );
  }
}
