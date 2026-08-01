import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/taste/domain/movie_taste.dart';

abstract final class MovieTasteStore {
  static Future<List<MovieTasteOption>> search(String query) async {
    if (!await BackendMode.isLive()) {
      throw StateError(
          'TMDB film araması yalnızca canlı oturumda kullanılabilir.');
    }
    final response = await BackendMode.client.functions.invoke(
      'movie-taste',
      body: {'action': 'search', 'query': query.trim()},
    );
    final body = _body(response.status, response.data);
    final results = body['results'];
    if (results is! List) return const [];
    return results
        .whereType<Map>()
        .map((value) =>
            MovieTasteOption.fromJson(Map<String, Object?>.from(value)))
        .where((value) => value.id > 0 && value.title.isNotEmpty)
        .toList(growable: false);
  }

  static Future<List<MovieTasteOption>> loadSelected() async {
    if (!await BackendMode.isLive()) return const [];
    final rows = await BackendMode.client
        .from('taste_items')
        .select('external_item_id,metadata,weight')
        .eq('user_id', BackendMode.currentUserId)
        .eq('provider', 'movies')
        .eq('item_type', 'movie')
        .order('weight', ascending: false);
    return rows
        .whereType<Map>()
        .map((row) {
          final metadata = row['metadata'] is Map
              ? Map<String, Object?>.from(row['metadata'] as Map)
              : const <String, Object?>{};
          return MovieTasteOption(
            id: int.tryParse(row['external_item_id'] as String? ?? '') ?? 0,
            title: metadata['label'] as String? ?? '',
            releaseYear:
                (metadata['release_date'] as String? ?? '').split('-').first,
            posterUrl: metadata['poster_path'] == null
                ? null
                : 'https://image.tmdb.org/t/p/w342${metadata['poster_path']}',
          );
        })
        .where((value) => value.id > 0 && value.title.isNotEmpty)
        .toList();
  }

  static Future<void> save(List<MovieTasteOption> movies) async {
    final response = await BackendMode.client.functions.invoke(
      'movie-taste',
      body: {
        'action': 'save',
        'selections': [
          for (final entry in movies.asMap().entries)
            {'id': entry.value.id, 'rank': entry.key},
        ],
      },
    );
    _body(response.status, response.data);
  }

  static Map<String, Object?> _body(int status, Object? raw) {
    if (status < 200 || status >= 300 || raw is! Map) {
      final error = raw is Map ? raw['error'] : null;
      throw StateError(error as String? ?? 'Film işlemi başarısız.');
    }
    return Map<String, Object?>.from(raw);
  }
}
