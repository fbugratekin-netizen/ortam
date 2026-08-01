import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/mode_card.dart';
import 'package:ortam_app/core/widgets/ortam_page.dart';
import 'package:ortam_app/core/widgets/ortam_top_bar.dart';
import 'package:ortam_app/core/widgets/section_title.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return OrtamPage(
      scrollKey: const PageStorageKey('home_scroll'),
      slivers: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: OrtamTopBar(),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Bugün nasıl\ntanışmak istersin?',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  height: 1.04,
                  letterSpacing: -1.6,
                ),
          ),
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ModeCard(
            title: 'Tekli',
            subtitle: '1’e 1 hızlı eşleşme',
            color: OrtamColors.single,
            icon: Icons.person_rounded,
            onTap: () => context.push(AppRoutes.single),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ModeCard(
            title: 'Duo',
            subtitle: 'Arkadaşını getir, 2’ye 2 eşleş',
            color: OrtamColors.duo,
            icon: Icons.group_rounded,
            onTap: () => context.push(AppRoutes.duo),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ModeCard(
            title: 'Uni',
            subtitle: 'Doğrulanmış üniversite modu',
            color: OrtamColors.uni,
            icon: Icons.school_rounded,
            onTap: () => context.push(AppRoutes.university),
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ModeCard(
            title: 'Semt',
            subtitle: 'Bölgendeki açık planları ve sohbetleri keşfet',
            color: OrtamColors.neighborhood,
            icon: Icons.location_on_rounded,
            onTap: () => context.go(AppRoutes.neighborhood),
          ),
        ),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SectionTitle(
            title: 'Bugün öne çıkan semtler',
            action: 'Tümünü gör',
            onAction: () => context.go(AppRoutes.neighborhood),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _NeighborhoodPreview(
            onTap: (id) => context.push('/neighborhood/$id'),
          ),
        ),
        const SizedBox(height: 22),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: SectionTitle(title: 'Hızlı başlat'),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _QuickActions(
            onChat: () => context.go(AppRoutes.chat),
            onFriend: () => context.push(AppRoutes.single),
            onCampus: () => context.push(AppRoutes.university),
          ),
        ),
      ],
    );
  }
}

class _NeighborhoodPreview extends StatelessWidget {
  const _NeighborhoodPreview({required this.onTap});

  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: OrtamColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: OrtamColors.border),
      ),
      child: Column(
        children: [
          _NeighborhoodRow(
            id: 'konyaalti',
            name: 'Konyaaltı',
            status: 'Çok hareketli',
            color: OrtamColors.single,
            icon: Icons.waves_rounded,
            onTap: onTap,
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _NeighborhoodRow(
            id: 'kaleici',
            name: 'Kaleiçi',
            status: 'Hareketli',
            color: OrtamColors.neighborhood,
            icon: Icons.castle_rounded,
            onTap: onTap,
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          _NeighborhoodRow(
            id: 'kepez',
            name: 'Kepez',
            status: 'Canlanıyor',
            color: OrtamColors.duo,
            icon: Icons.location_city_rounded,
            onTap: onTap,
          ),
        ],
      ),
    );
  }
}

class _NeighborhoodRow extends StatelessWidget {
  const _NeighborhoodRow({
    required this.id,
    required this.name,
    required this.status,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  final String id;
  final String name;
  final String status;
  final Color color;
  final IconData icon;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => onTap(id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 3),
                  Text(status, style: TextStyle(color: color, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: OrtamColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onChat,
    required this.onFriend,
    required this.onCampus,
  });

  final VoidCallback onChat;
  final VoidCallback onFriend;
  final VoidCallback onCampus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _QuickAction(
            icon: Icons.chat_bubble_outline_rounded,
            label: 'Mesajlar',
            onTap: onChat,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickAction(
            icon: Icons.person_search_outlined,
            label: 'Eşleş',
            onTap: onFriend,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickAction(
            icon: Icons.school_outlined,
            label: 'Kampüs',
            onTap: onCampus,
          ),
        ),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(
      {required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: OrtamColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 15),
          child: Column(
            children: [
              Icon(icon, color: OrtamColors.brand, size: 24),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
