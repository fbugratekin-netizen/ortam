import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/empty_state.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/neighborhood/data/neighborhood_catalog_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';

class NeighborhoodDetailScreen extends StatefulWidget {
  const NeighborhoodDetailScreen({required this.neighborhoodId, super.key});

  final String neighborhoodId;

  @override
  State<NeighborhoodDetailScreen> createState() =>
      _NeighborhoodDetailScreenState();
}

class _NeighborhoodDetailScreenState extends State<NeighborhoodDetailScreen> {
  late Future<List<PlanInfo>> _plansFuture;
  late Future<NeighborhoodInfo?> _neighborhoodFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _plansFuture = LocalPlanStore.loadForNeighborhood(widget.neighborhoodId);
    _neighborhoodFuture = NeighborhoodCatalogStore.find(widget.neighborhoodId);
  }

  Future<void> _createPlan() async {
    final planId = await context.push<String>(
      '${AppRoutes.createPlan}?neighborhood=${Uri.encodeQueryComponent(widget.neighborhoodId)}',
    );
    if (!mounted || planId == null) return;
    setState(_reload);
    await context.push('/plan/$planId');
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: FutureBuilder<NeighborhoodInfo?>(
          future: _neighborhoodFuture,
          builder: (_, snapshot) => Text(snapshot.data?.name ?? 'Semt'),
        ),
        actions: [
          IconButton(
            tooltip: 'Plan oluştur',
            onPressed: _createPlan,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<(List<PlanInfo>, NeighborhoodInfo?)>(
          future:
              Future.wait<Object?>([_plansFuture, _neighborhoodFuture]).then(
            (values) => (
              values[0] as List<PlanInfo>,
              values[1] as NeighborhoodInfo?,
            ),
          ),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final plans = snapshot.data?.$1 ?? const <PlanInfo>[];
            final neighborhood = snapshot.data?.$2;
            if (neighborhood == null) {
              return const Center(child: Text('Semt bulunamadı.'));
            }
            return RefreshIndicator(
              onRefresh: () async {
                setState(_reload);
                await _plansFuture;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          neighborhood.color.withValues(alpha: 0.16),
                          OrtamColors.surface,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: neighborhood.color.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(neighborhood.icon,
                            color: neighborhood.color, size: 42),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                neighborhood.status,
                                style: TextStyle(
                                  color: neighborhood.color,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                neighborhood.description,
                                style: const TextStyle(
                                    color: OrtamColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Açık planlar',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w900,
                                  ),
                        ),
                      ),
                      Text(
                        '${plans.length} plan',
                        style:
                            const TextStyle(color: OrtamColors.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (plans.isEmpty)
                    EmptyState(
                      icon: Icons.event_busy_outlined,
                      title: 'Henüz plan yok',
                      message: 'Bu semtte ilk açık planı sen oluşturabilirsin.',
                      actionLabel: 'Plan oluştur',
                      onAction: _createPlan,
                    )
                  else
                    for (final plan in plans) ...[
                      _PlanCard(
                        plan: plan,
                        onTap: () async {
                          await context.push('/plan/${plan.id}');
                          if (mounted) setState(_reload);
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.onTap});

  final PlanInfo plan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: plan.createdByCurrentUser
              ? OrtamColors.brand
              : OrtamColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      plan.title,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                  ),
                  if (plan.createdByCurrentUser)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: Chip(label: Text('Senin planın')),
                    ),
                  const Icon(Icons.chevron_right_rounded,
                      color: OrtamColors.textSecondary),
                ],
              ),
              const SizedBox(height: 10),
              _Meta(icon: Icons.schedule_rounded, text: plan.time),
              const SizedBox(height: 6),
              _Meta(icon: Icons.location_on_outlined, text: plan.venue),
              const SizedBox(height: 6),
              _Meta(
                icon: Icons.group_outlined,
                text: '${plan.participants}/${plan.capacity} kişi',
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
      children: [
        Icon(icon, size: 17, color: OrtamColors.neighborhood),
        const SizedBox(width: 7),
        Text(text,
            style: const TextStyle(
                color: OrtamColors.textSecondary, fontSize: 13)),
      ],
    );
  }
}
