enum TasteProfileSource { music, movies, games }

extension TasteProfileSourceX on TasteProfileSource {
  String get label => switch (this) {
        TasteProfileSource.music => 'Müzik',
        TasteProfileSource.movies => 'Filmler',
        TasteProfileSource.games => 'Oyunlar',
      };

  String get provider => switch (this) {
        TasteProfileSource.music => 'spotify',
        TasteProfileSource.movies => 'movies',
        TasteProfileSource.games => 'steam',
      };

  String get itemType => switch (this) {
        TasteProfileSource.music => 'artist',
        TasteProfileSource.movies => 'movie',
        TasteProfileSource.games => 'game',
      };

  String get addHint => switch (this) {
        TasteProfileSource.music => 'Sanatçı veya grup adı',
        TasteProfileSource.movies => 'Film adı',
        TasteProfileSource.games => 'Oyun adı',
      };
}

class TasteProfileItem {
  const TasteProfileItem({
    required this.id,
    required this.label,
    required this.weight,
  });

  final String id;
  final String label;
  final double weight;

  TasteProfileItem copyWith({double? weight}) {
    return TasteProfileItem(
      id: id,
      label: label,
      weight: weight ?? this.weight,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'weight': weight,
      };

  factory TasteProfileItem.fromJson(Map<String, Object?> json) {
    return TasteProfileItem(
      id: json['id'] as String? ?? '',
      label: json['label'] as String? ?? '',
      weight: (json['weight'] as num?)?.toDouble() ?? 1,
    );
  }
}

class TasteProfileData {
  const TasteProfileData({
    this.music = const [],
    this.movies = const [],
    this.games = const [],
  });

  final List<TasteProfileItem> music;
  final List<TasteProfileItem> movies;
  final List<TasteProfileItem> games;

  List<TasteProfileItem> itemsFor(TasteProfileSource source) {
    return switch (source) {
      TasteProfileSource.music => music,
      TasteProfileSource.movies => movies,
      TasteProfileSource.games => games,
    };
  }

  TasteProfileData replace(
    TasteProfileSource source,
    List<TasteProfileItem> items,
  ) {
    return switch (source) {
      TasteProfileSource.music => TasteProfileData(
          music: items,
          movies: movies,
          games: games,
        ),
      TasteProfileSource.movies => TasteProfileData(
          music: music,
          movies: items,
          games: games,
        ),
      TasteProfileSource.games => TasteProfileData(
          music: music,
          movies: movies,
          games: items,
        ),
    };
  }

  int get totalCount => music.length + movies.length + games.length;

  Map<String, Object?> toJson() => {
        'music': music.map((item) => item.toJson()).toList(growable: false),
        'movies': movies.map((item) => item.toJson()).toList(growable: false),
        'games': games.map((item) => item.toJson()).toList(growable: false),
      };

  factory TasteProfileData.fromJson(Map<String, Object?> json) {
    List<TasteProfileItem> decode(String key) {
      final raw = json[key];
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map(
            (item) => TasteProfileItem.fromJson(
              Map<String, Object?>.from(item),
            ),
          )
          .where((item) => item.id.isNotEmpty && item.label.isNotEmpty)
          .toList(growable: false);
    }

    return TasteProfileData(
      music: decode('music'),
      movies: decode('movies'),
      games: decode('games'),
    );
  }
}
