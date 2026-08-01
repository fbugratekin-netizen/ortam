class PrivacySettings {
  const PrivacySettings({
    required this.allowDiscovery,
    required this.showDistance,
    required this.showOnline,
    required this.anonymousMode,
    this.locationEnabled = false,
  });

  static const defaults = PrivacySettings(
    allowDiscovery: true,
    showDistance: true,
    showOnline: true,
    anonymousMode: false,
    locationEnabled: false,
  );

  final bool allowDiscovery;
  final bool showDistance;
  final bool showOnline;
  final bool anonymousMode;
  final bool locationEnabled;

  PrivacySettings copyWith({
    bool? allowDiscovery,
    bool? showDistance,
    bool? showOnline,
    bool? anonymousMode,
    bool? locationEnabled,
  }) {
    return PrivacySettings(
      allowDiscovery: allowDiscovery ?? this.allowDiscovery,
      showDistance: showDistance ?? this.showDistance,
      showOnline: showOnline ?? this.showOnline,
      anonymousMode: anonymousMode ?? this.anonymousMode,
      locationEnabled: locationEnabled ?? this.locationEnabled,
    );
  }

  Map<String, Object?> toJson() => {
        'allowDiscovery': allowDiscovery,
        'showDistance': showDistance,
        'showOnline': showOnline,
        'anonymousMode': anonymousMode,
        'locationEnabled': locationEnabled,
      };

  factory PrivacySettings.fromJson(Map<String, Object?> json) {
    return PrivacySettings(
      allowDiscovery:
          (json['allow_discovery'] ?? json['allowDiscovery']) as bool? ??
              defaults.allowDiscovery,
      showDistance: (json['show_distance'] ?? json['showDistance']) as bool? ??
          defaults.showDistance,
      showOnline: (json['show_online'] ?? json['showOnline']) as bool? ??
          defaults.showOnline,
      anonymousMode:
          (json['anonymous_mode'] ?? json['anonymousMode']) as bool? ??
              defaults.anonymousMode,
      locationEnabled:
          (json['location_enabled'] ?? json['locationEnabled']) as bool? ??
              defaults.locationEnabled,
    );
  }
}
