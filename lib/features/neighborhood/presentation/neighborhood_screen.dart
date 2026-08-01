import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/ortam_page.dart';
import 'package:ortam_app/core/widgets/ortam_top_bar.dart';
import 'package:ortam_app/features/events/domain/city_event.dart';
import 'package:ortam_app/features/events/data/local_city_event_store.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/neighborhood/data/neighborhood_catalog_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';

class NeighborhoodScreen extends StatefulWidget {
  const NeighborhoodScreen({super.key});

  @override
  State<NeighborhoodScreen> createState() => _NeighborhoodScreenState();
}

class _NeighborhoodScreenState extends State<NeighborhoodScreen> {
  int _publicPlanCount = 0;
  List<NeighborhoodInfo> _neighborhoods = const [];
  CityEvent? _featuredEvent;
  bool _loading = true;
  Object? _error;
  StreamSubscription<int>? _planSubscription;

  @override
  void initState() {
    super.initState();
    _planSubscription = LocalPlanStore.changes.listen((_) => _loadPlanCount());
    _load();
  }

  @override
  void dispose() {
    _planSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadPlanCount() async {
    final plans = await LocalPlanStore.loadAll();
    if (!mounted) {
      return;
    }
    setState(() {
      _publicPlanCount = plans.where((plan) => plan.isPublic).length;
    });
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait<Object>([
        LocalPlanStore.loadAll(),
        NeighborhoodCatalogStore.load(),
        LocalCityEventStore.loadEvents(),
      ]);
      final plans = results[0] as List<PlanInfo>;
      final neighborhoods = results[1] as List<NeighborhoodInfo>;
      final events = results[2] as List<CityEvent>;
      if (!mounted) return;
      setState(() {
        _publicPlanCount = plans.where((plan) => plan.isPublic).length;
        _neighborhoods = neighborhoods;
        _featuredEvent = events.isEmpty ? null : events.first;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrtamPage(
      scrollKey: const PageStorageKey('neighborhood_scroll'),
      slivers: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: OrtamTopBar(),
        ),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Semt',
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
          ),
        ),
        const SizedBox(height: 5),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Bölgendeki açık planları, etkinlikleri ve insanları keşfet',
            style: TextStyle(color: OrtamColors.textSecondary),
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Şehir kapsamı konum ve gizlilik ayarlarından yönetilir.',
                      ),
                    ),
                  ),
                  icon: const Icon(
                    Icons.location_on_rounded,
                    color: OrtamColors.neighborhood,
                  ),
                  label: const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Antalya'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push(AppRoutes.friends),
                  icon: const Icon(
                    Icons.person_search_rounded,
                    color: OrtamColors.brand,
                  ),
                  label: const Text('Arkadaş ara'),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: OrtamColors.brand),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _OpenCommunityCard(
            onTap: () => context.push(AppRoutes.openCommunity),
          ),
        ),
        const SizedBox(height: 14),
        if (_featuredEvent != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _CityEventsCard(
              featured: _featuredEvent!,
              onTap: () => context.push(AppRoutes.cityEvents),
            ),
          ),
        if (_featuredEvent != null) const SizedBox(height: 20),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Semtler',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _AllPlansCard(
            planCount: _publicPlanCount,
            onTap: () => context.push(AppRoutes.allPlans),
          ),
        ),
        const SizedBox(height: 10),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_off_rounded),
                title: const Text('Semt bilgileri yüklenemedi'),
                trailing:
                    TextButton(onPressed: _load, child: const Text('Yenile')),
              ),
            ),
          )
        else if (_neighborhoods.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Bu şehirde henüz aktif semt yok.')),
          ),
        for (final neighborhood in _neighborhoods) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _NeighborhoodCard(
              neighborhood: neighborhood,
              onTap: () => context.push('/neighborhood/${neighborhood.id}'),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: FilledButton.icon(
            onPressed: () async {
              final planId = await context.push<String>(AppRoutes.createPlan);
              if (!context.mounted || planId == null) {
                return;
              }
              await context.push('/plan/$planId');
              await _loadPlanCount();
            },
            icon: const Icon(Icons.add_circle_outline_rounded),
            label: const Text('Yeni açık plan oluştur'),
            style: FilledButton.styleFrom(
              backgroundColor: OrtamColors.neighborhood,
              foregroundColor: Colors.black,
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ),
      ],
    );
  }
}

class _OpenCommunityCard extends StatelessWidget {
  const _OpenCommunityCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: OrtamColors.brand.withValues(alpha: 0.48)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              colors: [
                OrtamColors.brand.withValues(alpha: 0.12),
                OrtamColors.surface,
              ],
            ),
          ),
          child: const Row(
            children: [
              _RoundIcon(
                icon: Icons.public_rounded,
                color: OrtamColors.brand,
              ),
              SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Açık Topluluk',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Türkiye genelinden gönderiler, yorumlar ve paylaşılan açık planlar',
                      style: TextStyle(
                        color: OrtamColors.textSecondary,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 17,
                color: OrtamColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllPlansCard extends StatelessWidget {
  const _AllPlansCard({required this.planCount, required this.onTap});

  final int planCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: OrtamColors.brand.withValues(alpha: 0.46),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const _RoundIcon(
                icon: Icons.travel_explore_rounded,
                color: OrtamColors.brand,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tüm Planlar',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      planCount == 0
                          ? 'Antalya genelindeki açık planları keşfet'
                          : '$planCount aktif açık plan • Tüm ilçeler',
                      style: const TextStyle(
                        color: OrtamColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: OrtamColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CityEventsCard extends StatelessWidget {
  const _CityEventsCard({required this.featured, required this.onTap});

  final CityEvent featured;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: OrtamColors.warning.withValues(alpha: 0.55),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _RoundIcon(
                    icon: Icons.local_activity_outlined,
                    color: OrtamColors.neighborhood,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Şehrindeki etkinlikler',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Etkinlikler, mekânlar ve sponsorlu teklifler',
                          style: TextStyle(
                            color: OrtamColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: OrtamColors.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: OrtamColors.surfaceRaised,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(featured.icon, color: OrtamColors.neighborhood),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            featured.title,
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          Text(
                            '${featured.dateLabel} • ${featured.venue}',
                            style: const TextStyle(
                              color: OrtamColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (featured.isSponsored)
                      const Chip(
                        label: Text('Sponsorlu'),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.42)),
      ),
      child: Icon(icon, color: color),
    );
  }
}

class _NeighborhoodCard extends StatelessWidget {
  const _NeighborhoodCard({required this.neighborhood, required this.onTap});

  final NeighborhoodInfo neighborhood;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: neighborhood.color.withValues(alpha: 0.48)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: neighborhood.color.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: neighborhood.color.withValues(alpha: 0.60),
                  ),
                ),
                child: Icon(
                  neighborhood.icon,
                  color: neighborhood.color,
                  size: 29,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      neighborhood.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: neighborhood.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          neighborhood.status,
                          style: TextStyle(
                            color: neighborhood.color,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      neighborhood.description,
                      style: const TextStyle(
                        color: OrtamColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: OrtamColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
