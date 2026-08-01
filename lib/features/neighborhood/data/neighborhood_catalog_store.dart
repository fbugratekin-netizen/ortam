import 'package:flutter/material.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';

abstract final class NeighborhoodCatalogStore {
  static Future<List<NeighborhoodInfo>> load() async {
    if (!await BackendMode.isLive()) return NeighborhoodSeed.neighborhoods;
    final neighborhoods = BackendParsers.rows(
      await BackendMode.client
          .from('neighborhoods')
          .select('id,slug,name,district,city')
          .eq('is_active', true)
          .order('name'),
    );
    final plans = BackendParsers.rows(
      await BackendMode.client
          .from('plans')
          .select('neighborhood_id')
          .eq('visibility', 'public')
          .neq('status', 'cancelled')
          .gte('starts_at', DateTime.now().toUtc().toIso8601String()),
    );
    final counts = <String, int>{};
    for (final plan in plans) {
      final id = BackendParsers.string(plan['neighborhood_id']);
      counts[id] = (counts[id] ?? 0) + 1;
    }
    const colors = <Color>[
      OrtamColors.single,
      OrtamColors.neighborhood,
      OrtamColors.duo,
      OrtamColors.uni,
    ];
    const icons = <IconData>[
      Icons.location_on_outlined,
      Icons.location_city_rounded,
      Icons.park_outlined,
      Icons.explore_outlined,
    ];
    return neighborhoods.indexed.map((entry) {
      final index = entry.$1;
      final row = entry.$2;
      final id = BackendParsers.string(row['id']);
      final count = counts[id] ?? 0;
      final district = BackendParsers.string(row['district']);
      final city = BackendParsers.string(row['city']);
      return NeighborhoodInfo(
        id: BackendParsers.string(row['slug']),
        name: BackendParsers.string(row['name']),
        status: count == 0 ? 'Henüz açık plan yok' : '$count açık plan',
        description: [district, city]
            .where((value) => value.isNotEmpty)
            .toSet()
            .join(' • '),
        color: colors[index % colors.length],
        icon: icons[index % icons.length],
      );
    }).toList(growable: false);
  }

  static Future<NeighborhoodInfo?> find(String slug) async {
    final all = await load();
    for (final item in all) {
      if (item.id == slug) return item;
    }
    return null;
  }
}
