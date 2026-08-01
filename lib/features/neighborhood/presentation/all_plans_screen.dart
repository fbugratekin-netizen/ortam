import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/empty_state.dart';
import 'package:ortam_app/core/widgets/ortam_segmented_tabs.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/neighborhood/data/neighborhood_catalog_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';

class AllPlansScreen extends StatefulWidget {
  const AllPlansScreen({super.key});

  @override
  State<AllPlansScreen> createState() => _AllPlansScreenState();
}

class _AllPlansScreenState extends State<AllPlansScreen> {
  List<PlanInfo> _plans = const [];
  List<NeighborhoodInfo> _neighborhoods = const [];
  bool _isLoading = true;
  String? _loadError;
  int _scopeIndex = 0;
  String _neighborhoodId = 'all';
  StreamSubscription<int>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = LocalPlanStore.changes.listen((_) => _load());
    _load();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait<Object>([
        LocalPlanStore.loadAll(),
        NeighborhoodCatalogStore.load(),
      ]);
      final plans = results[0] as List<PlanInfo>;
      final neighborhoods = results[1] as List<NeighborhoodInfo>;
      if (!mounted) return;
      setState(() {
        _plans = plans.where((plan) => plan.isPublic).toList(growable: false)
          ..sort((a, b) {
            if (a.createdByCurrentUser != b.createdByCurrentUser) {
              return a.createdByCurrentUser ? -1 : 1;
            }
            return b.id.compareTo(a.id);
          });
        _neighborhoods = neighborhoods;
        _isLoading = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Planlar yüklenemedi.';
      });
    }
  }

  List<PlanInfo> get _visiblePlans {
    return _plans.where((plan) {
      final neighborhoodMatches =
          _neighborhoodId == 'all' || plan.neighborhoodId == _neighborhoodId;
      final scopeMatches = switch (_scopeIndex) {
        1 => plan.joined,
        2 => plan.createdByCurrentUser,
        _ => true,
      };
      return neighborhoodMatches && scopeMatches;
    }).toList(growable: false);
  }

  NeighborhoodInfo _neighborhoodFor(String id) {
    return _neighborhoods.firstWhere(
      (item) => item.id == id,
      orElse: () => const NeighborhoodInfo(
        id: 'antalya',
        name: 'Antalya',
        status: 'Açık plan',
        description: 'Antalya geneli',
        color: OrtamColors.neighborhood,
        icon: Icons.location_city_rounded,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visiblePlans = _visiblePlans;
    return Scaffold(
      backgroundColor: OrtamColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Tüm Planlar'),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Antalya genelindeki açık planlar',
                    style: TextStyle(
                      color: OrtamColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  OrtamSegmentedTabs(
                    items: const [
                      OrtamTabItem(
                        label: 'Tümü',
                        icon: Icons.public_rounded,
                      ),
                      OrtamTabItem(
                        label: 'Katıldıklarım',
                        icon: Icons.group_rounded,
                      ),
                      OrtamTabItem(
                        label: 'Planlarım',
                        icon: Icons.star_rounded,
                      ),
                    ],
                    selectedIndex: _scopeIndex,
                    onChanged: (index) => setState(() => _scopeIndex = index),
                    accentColor: OrtamColors.neighborhood,
                    compact: true,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _neighborhoodId,
                    decoration: const InputDecoration(
                      labelText: 'İlçe filtresi',
                      prefixIcon: Icon(Icons.location_on_outlined),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: 'all',
                        child: Text('Tüm ilçeler'),
                      ),
                      ..._neighborhoods.map(
                        (item) => DropdownMenuItem(
                          value: item.id,
                          child: Text(item.name),
                        ),
                      ),
                    ],
                    onChanged: (value) => setState(
                      () => _neighborhoodId = value ?? 'all',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _loadError != null
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: EmptyState(
                            icon: Icons.cloud_off_outlined,
                            title: 'Bağlantı kurulamadı',
                            message: _loadError!,
                            actionLabel: 'Tekrar dene',
                            onAction: _load,
                          ),
                        )
                      : visiblePlans.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(16),
                              child: EmptyState(
                                icon: Icons.travel_explore_rounded,
                                title: _plans.isEmpty
                                    ? 'Henüz açık plan yok'
                                    : 'Bu filtrede plan bulunamadı',
                                message: _plans.isEmpty
                                    ? 'İlk açık planı oluşturarak Antalya akışını başlatabilirsin.'
                                    : 'İlçe veya plan filtresini değiştirerek tekrar dene.',
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.separated(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 100),
                                itemCount: visiblePlans.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final plan = visiblePlans[index];
                                  final neighborhood =
                                      _neighborhoodFor(plan.neighborhoodId);
                                  return _PlanCard(
                                    plan: plan,
                                    neighborhood: neighborhood,
                                    onTap: () =>
                                        context.push('/plan/${plan.id}'),
                                  );
                                },
                              ),
                            ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final id = await context.push<String>('/plan/create');
          if (!context.mounted || id == null) {
            return;
          }
          await context.push('/plan/$id');
          await _load();
        },
        backgroundColor: OrtamColors.neighborhood,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Yeni plan'),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.neighborhood,
    required this.onTap,
  });

  final PlanInfo plan;
  final NeighborhoodInfo neighborhood;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: neighborhood.color.withValues(alpha: 0.42)),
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
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: neighborhood.color.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(neighborhood.icon, color: neighborhood.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plan.title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${neighborhood.name} • ${plan.category}',
                          style: TextStyle(
                            color: neighborhood.color,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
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
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  _Meta(icon: Icons.schedule_rounded, text: plan.time),
                  _Meta(icon: Icons.place_outlined, text: plan.venue),
                  _Meta(
                    icon: Icons.groups_rounded,
                    text: '${plan.participants}/${plan.capacity}',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 1),
        Icon(icon, size: 16, color: OrtamColors.textSecondary),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(
            color: OrtamColors.textSecondary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
