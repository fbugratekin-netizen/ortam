class TasteMatchingSettings {
  const TasteMatchingSettings({
    this.enabled = false,
    this.spotifyEnabled = true,
    this.moviesEnabled = true,
    this.gamesEnabled = true,
    this.minimumScore = 60,
  });

  static const defaults = TasteMatchingSettings();

  final bool enabled;
  final bool spotifyEnabled;
  final bool moviesEnabled;
  final bool gamesEnabled;
  final int minimumScore;

  bool get hasAnySource => spotifyEnabled || moviesEnabled || gamesEnabled;

  TasteMatchingSettings copyWith({
    bool? enabled,
    bool? spotifyEnabled,
    bool? moviesEnabled,
    bool? gamesEnabled,
    int? minimumScore,
  }) {
    return TasteMatchingSettings(
      enabled: enabled ?? this.enabled,
      spotifyEnabled: spotifyEnabled ?? this.spotifyEnabled,
      moviesEnabled: moviesEnabled ?? this.moviesEnabled,
      gamesEnabled: gamesEnabled ?? this.gamesEnabled,
      minimumScore: (minimumScore ?? this.minimumScore).clamp(40, 95).toInt(),
    );
  }

  Map<String, Object?> toJson() => {
        'enabled': enabled,
        'spotifyEnabled': spotifyEnabled,
        'moviesEnabled': moviesEnabled,
        'gamesEnabled': gamesEnabled,
        'minimumScore': minimumScore,
      };

  factory TasteMatchingSettings.fromJson(Map<String, Object?> json) {
    return TasteMatchingSettings(
      enabled: json['enabled'] as bool? ?? false,
      spotifyEnabled: json['spotifyEnabled'] as bool? ?? true,
      moviesEnabled: json['moviesEnabled'] as bool? ?? true,
      gamesEnabled: json['gamesEnabled'] as bool? ?? true,
      minimumScore:
          ((json['minimumScore'] as num?)?.toInt() ?? 60).clamp(40, 95).toInt(),
    );
  }
}
