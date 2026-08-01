class MovieTasteOption {
  const MovieTasteOption({
    required this.id,
    required this.title,
    this.originalTitle = '',
    this.releaseYear = '',
    this.posterUrl,
    this.overview = '',
  });

  final int id;
  final String title;
  final String originalTitle;
  final String releaseYear;
  final String? posterUrl;
  final String overview;

  factory MovieTasteOption.fromJson(Map<String, Object?> json) {
    return MovieTasteOption(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? '',
      originalTitle: json['original_title'] as String? ?? '',
      releaseYear: json['release_year'] as String? ?? '',
      posterUrl: json['poster_url'] as String?,
      overview: json['overview'] as String? ?? '',
    );
  }
}
