import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/discovery/domain/single_flow_state.dart';
import 'package:ortam_app/features/taste/domain/movie_taste.dart';

void main() {
  test('TMDB movie parser keeps canonical id and display metadata', () {
    final movie = MovieTasteOption.fromJson(const {
      'id': 550,
      'title': 'Dövüş Kulübü',
      'original_title': 'Fight Club',
      'release_year': '1999',
      'poster_url': 'https://image.tmdb.org/t/p/w342/example.jpg',
    });
    expect(movie.id, 550);
    expect(movie.title, 'Dövüş Kulübü');
    expect(movie.releaseYear, '1999');
  });

  test('sparse similarity never survives an explicit state clear', () {
    final matched = const SingleFlowState().copyWith(
      tasteCompatibilityScore: 82,
      tasteConfidence: 60,
    );
    expect(matched.tasteCompatibilityScore, 82);
    final next = matched.copyWith(clearTaste: true);
    expect(next.tasteCompatibilityScore, isNull);
    expect(next.tasteConfidence, 0);
  });

  test('movie function verifies ids server-side and derives rich features', () {
    final edge = File(
      'supabase/functions/movie-taste/index.ts',
    ).readAsStringSync();
    expect(edge, contains('TMDB_READ_ACCESS_TOKEN'));
    expect(edge, contains("tmdb(`/movie/\${id}?language=tr-TR`)"));
    expect(edge, contains("item_type: 'director'"));
    expect(edge, contains("item_type: 'movie_genre'"));
    expect(edge, contains("item_type: 'keyword'"));
    expect(edge, contains('replace_verified_movie_taste_items'));
  });

  test('similarity RPC withholds percentages below confidence threshold', () {
    final sql = File(
      'supabase/migrations/0013_verified_movie_taste_and_reliable_scores.sql',
    ).readAsStringSync();
    expect(sql,
        contains('drop policy if exists taste_similarity_participants_read'));
    expect(sql, contains('get_my_taste_similarity'));
    expect(sql, contains('case when similarity.confidence >= 35'));
    expect(sql, contains('similarity.confidence < 35 then return null'));
    expect(sql, contains("metadata' ->> 'source', '') <> 'tmdb'"));
    expect(sql, contains("provider = 'spotify' and matching_enabled"));
    expect(sql, contains("provider = 'letterboxd' and matching_enabled"));
    expect(sql, contains("provider = 'steam' and matching_enabled"));
    expect(sql, contains('replace_manual_taste_items'));
    expect(sql, contains("metadata ->> 'source' = 'manual'"));
  });
}
