import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/ortam_page.dart';
import 'package:ortam_app/core/widgets/ortam_top_bar.dart';
import 'package:ortam_app/features/profile/data/account_deletion_service.dart';
import 'package:ortam_app/features/profile/data/local_privacy_settings_store.dart';
import 'package:ortam_app/features/profile/data/local_profile_link_store.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/profile/domain/privacy_settings.dart';
import 'package:ortam_app/features/profile/domain/profile_link.dart';
import 'package:ortam_app/features/profile/domain/user_profile_data.dart';
import 'package:ortam_app/features/profile/presentation/profile_avatar.dart';
import 'package:ortam_app/features/profile/presentation/profile_link_cards.dart';
import 'package:ortam_app/features/university/data/university_access_store.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  UserProfileData _profile = UserProfileData.defaults;
  PrivacySettings _privacy = PrivacySettings.defaults;
  List<ProfileLink> _links = const [];
  bool _isLoading = true;
  String? _loadError;
  UniversityAccess? _universityAccess;

  @override
  void initState() {
    super.initState();
    _reloadProfile();
  }

  Future<void> _reloadProfile() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final results = await Future.wait<Object>([
        LocalProfileStore.load(),
        LocalPrivacySettingsStore.load(),
        LocalProfileLinkStore.loadOwn(),
      ]);
      UniversityAccess? universityAccess;
      try {
        universityAccess = await UniversityAccessStore.load();
      } catch (_) {
        // Üniversite durumu ayrı bir kaynaktır; profil ekranını kilitlemez.
      }
      if (!mounted) return;
      setState(() {
        _profile = results[0] as UserProfileData;
        _privacy = results[1] as PrivacySettings;
        _links = results[2] as List<ProfileLink>;
        _universityAccess = universityAccess;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Profil bilgileri yüklenemedi.';
      });
    }
  }

  Future<void> _openEditProfile() async {
    final changed = await context.push<bool>(AppRoutes.editProfile) ?? false;
    if (changed) {
      await _reloadProfile();
    }
  }

  Future<void> _openPreferences() async {
    await context.push(AppRoutes.preferences);
    await _reloadProfile();
  }

  Future<void> _openPrivacy() async {
    await context.push(AppRoutes.privacy);
    await _reloadProfile();
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Çıkış yap?'),
            content: const Text('Bu cihazdaki oturum kapatılacak.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Çıkış yap'),
              ),
            ],
          ),
        ) ??
        false;
    if (!mounted || !confirmed) {
      return;
    }
    await AccountDeletionService.signOut();
    if (mounted) {
      context.go(AppRoutes.welcome);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrtamPage(
      scrollKey: const PageStorageKey('profile_scroll'),
      slivers: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: OrtamTopBar(),
        ),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Profilim',
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
          ),
        ),
        const SizedBox(height: 18),
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadError != null)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(Icons.cloud_off_outlined, size: 44),
                const SizedBox(height: 12),
                Text(_loadError!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _reloadProfile,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Tekrar dene'),
                ),
              ],
            ),
          )
        else ...[
          _ProfileHeader(
            profile: _profile,
            verified: _profile.verificationStatus == 'verified',
            anonymousMode: _privacy.anonymousMode,
            links: _links,
          ),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _CompletionCard(profile: _profile),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _ProfileEditTile(
              profile: _profile,
              onTap: _openEditProfile,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _MenuTile(
              icon: Icons.verified_user_outlined,
              color: OrtamColors.brand,
              title: 'Doğrulamalarım',
              subtitle: _verificationSubtitle,
              onTap: () => _showVerification(context),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _MenuTile(
              icon: Icons.tune_rounded,
              color: OrtamColors.duo,
              title: 'Tanışma tercihlerim',
              subtitle: 'Yaş, mesafe ve amaç',
              onTap: _openPreferences,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _MenuTile(
              icon: Icons.lock_outline_rounded,
              color: OrtamColors.uni,
              title: 'Gizlilik ayarları',
              subtitle: _privacy.anonymousMode
                  ? 'Anonim mod açık'
                  : 'Profil ve çevrimiçi görünürlük',
              onTap: _openPrivacy,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _MenuTile(
              icon: Icons.workspace_premium_rounded,
              color: OrtamColors.warning,
              title: 'ORTAM Plus',
              subtitle: 'Zevk eşleşmesi ve gelişmiş özellikler',
              onTap: () => context.push(AppRoutes.plus),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _MenuTile(
              icon: Icons.shield_outlined,
              color: OrtamColors.textPrimary,
              title: 'Güvenlik merkezi',
              subtitle: 'Şikâyet, engelleme ve hesap güvenliği',
              onTap: () => context.push(AppRoutes.safety),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _MenuTile(
              icon: Icons.support_agent_rounded,
              color: OrtamColors.brand,
              title: 'Yardım ve destek',
              subtitle: 'SSS ve destek talebi',
              onTap: () => context.push(AppRoutes.support),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: _signOut,
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Çıkış yap'),
              style: OutlinedButton.styleFrom(
                foregroundColor: OrtamColors.danger,
                side: const BorderSide(color: OrtamColors.danger),
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _showVerification(BuildContext context) {
    final university = _universityAccess?.selected;
    final universityVerified = _universityAccess?.verified == true;
    final identityVerified = _profile.verificationStatus == 'verified';
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: OrtamColors.surface,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                identityVerified || universityVerified
                    ? Icons.verified_rounded
                    : Icons.verified_user_outlined,
                color: identityVerified || universityVerified
                    ? OrtamColors.success
                    : OrtamColors.brand,
                size: 48,
              ),
              const SizedBox(height: 14),
              Text(
                university?.status ??
                    (identityVerified
                        ? 'Profil doğrulandı'
                        : 'Doğrulama gerekli'),
                style:
                    const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(
                university?.name ??
                    (identityVerified
                        ? 'Kimlik doğrulaman geçerli.'
                        : 'Rozet ve Uni erişimi için doğrulama başlat.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: OrtamColors.textSecondary),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  context
                      .push(AppRoutes.verification)
                      .then((_) => _reloadProfile());
                },
                icon: const Icon(Icons.manage_accounts_outlined),
                label: const Text('Doğrulamaları yönet'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _verificationSubtitle {
    final university = _universityAccess?.selected;
    if (_profile.verificationStatus == 'verified' &&
        _universityAccess?.verified == true) {
      return 'Profil ve üniversite doğrulandı';
    }
    if (university != null) return university.status;
    if (_profile.verificationStatus == 'verified') return 'Profil doğrulandı';
    return 'Doğrulama gerekli';
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.profile,
    required this.verified,
    required this.anonymousMode,
    required this.links,
  });

  final UserProfileData profile;
  final bool verified;
  final bool anonymousMode;
  final List<ProfileLink> links;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ProfileAvatar(
          avatarUrl: profile.avatarUrl,
          size: 96,
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${profile.displayName}, ${profile.age}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(width: 6),
            if (verified)
              const Icon(
                Icons.verified_rounded,
                color: OrtamColors.brand,
                size: 19,
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(profile.university,
            style: const TextStyle(color: OrtamColors.textSecondary)),
        if (anonymousMode) ...[
          const SizedBox(height: 8),
          const Chip(
            avatar: Icon(Icons.visibility_off_outlined, size: 16),
            label: Text('Anonim mod açık'),
          ),
        ],
        if (profile.bio.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Text(
              profile.bio,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: OrtamColors.textSecondary, height: 1.4),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final interest in profile.interests)
              Chip(label: Text(interest))
          ],
        ),
        if (links.any((item) => item.isVisible)) ...[
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: ProfileLinkCards(links: links, compact: true),
          ),
        ],
      ],
    );
  }
}

class _CompletionCard extends StatelessWidget {
  const _CompletionCard({required this.profile});

  final UserProfileData profile;

  @override
  Widget build(BuildContext context) {
    final completedParts = <bool>[
      profile.displayName.trim().length >= 2,
      profile.bio.trim().length >= 10,
      profile.interests.length >= 3,
      profile.avatarUrl.trim().isNotEmpty,
      profile.university.trim().isNotEmpty,
    ].where((value) => value).length;
    final progress = completedParts / 5;
    final percent = (progress * 100).round();
    final missing = <String>[
      if (profile.avatarUrl.trim().isEmpty) 'profil fotoğrafı',
      if (profile.bio.trim().length < 10) 'biyografi',
      if (profile.interests.length < 3) 'en az üç ilgi alanı',
      if (profile.university.trim().isEmpty) 'üniversite bilgisi',
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OrtamColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrtamColors.brand.withValues(alpha: 0.38)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Profilini tamamla',
                    style: TextStyle(fontWeight: FontWeight.w900)),
              ),
              Text(
                '%$percent',
                style: const TextStyle(
                    color: OrtamColors.brand, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: OrtamColors.surfaceSoft,
              valueColor: const AlwaysStoppedAnimation(OrtamColors.brand),
            ),
          ),
          const SizedBox(height: 9),
          Text(
            missing.isEmpty
                ? 'Profil bilgilerin tamamlandı${profile.verificationStatus == 'verified' ? ' ve doğrulandı.' : '. Rozet için Güvenlik Merkezi’nden doğrulama yapabilirsin.'}'
                : 'Eksik: ${missing.join(', ')}.',
            style: const TextStyle(
                color: OrtamColors.textSecondary, fontSize: 12, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _ProfileEditTile extends StatelessWidget {
  const _ProfileEditTile({required this.profile, required this.onTap});

  final UserProfileData profile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: OrtamColors.brand.withValues(alpha: 0.48)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                OrtamColors.brand.withValues(alpha: 0.12),
                OrtamColors.surface,
              ],
            ),
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ProfileAvatar(avatarUrl: profile.avatarUrl, size: 48),
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: const BoxDecoration(
                        color: OrtamColors.brand,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.edit_rounded,
                        color: Colors.black,
                        size: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 13),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profilini düzenle',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Fotoğraf, ad, biyografi ve hobiler',
                      style: TextStyle(
                        color: OrtamColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: OrtamColors.brand,
                size: 17,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                          color: OrtamColors.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: OrtamColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
