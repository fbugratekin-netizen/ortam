import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/profile/domain/profile_link.dart';
import 'package:url_launcher/url_launcher.dart';

class ProfileLinkCards extends StatelessWidget {
  const ProfileLinkCards({
    required this.links,
    this.compact = false,
    super.key,
  });

  final List<ProfileLink> links;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final visible =
        links.where((item) => item.isVisible).toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final link in visible) _LinkCard(link: link, compact: compact),
      ],
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.link, required this.compact});

  final ProfileLink link;
  final bool compact;

  Future<void> _open(BuildContext context) async {
    final uri = Uri.tryParse(link.url);
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bağlantı açılamadı.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(link.provider);
    return Material(
      color: style.$2.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(compact ? 14 : 17),
        side: BorderSide(color: style.$2.withValues(alpha: 0.42)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(compact ? 14 : 17),
        onTap: () => _open(context),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 11 : 13,
            vertical: compact ? 8 : 10,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(style.$1, size: compact ? 16 : 18, color: style.$2),
              const SizedBox(width: 7),
              Text(
                link.label,
                style: TextStyle(
                  color: OrtamColors.textPrimary,
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 5),
              const Icon(
                Icons.open_in_new_rounded,
                size: 13,
                color: OrtamColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

(IconData, Color) _styleFor(ProfileLinkProvider provider) {
  return switch (provider) {
    ProfileLinkProvider.spotify => (
        Icons.graphic_eq_rounded,
        const Color(0xFF1ED760)
      ),
    ProfileLinkProvider.letterboxd => (
        Icons.movie_filter_rounded,
        const Color(0xFFFFA500)
      ),
    ProfileLinkProvider.steam => (
        Icons.sports_esports_rounded,
        const Color(0xFF66C0F4)
      ),
    ProfileLinkProvider.instagram => (
        Icons.camera_alt_outlined,
        const Color(0xFFE1306C)
      ),
    ProfileLinkProvider.x => (Icons.alternate_email_rounded, Colors.white),
    ProfileLinkProvider.website => (Icons.language_rounded, OrtamColors.brand),
  };
}
