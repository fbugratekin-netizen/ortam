import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/ortam_choice_chip.dart';
import 'package:ortam_app/core/widgets/primary_action_button.dart';
import 'package:ortam_app/features/profile/data/local_discovery_preferences_store.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/profile/data/profile_avatar_service.dart';
import 'package:ortam_app/features/profile/presentation/profile_avatar.dart';
import 'package:ortam_app/features/auth/data/account_gate_store.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  final _bioController = TextEditingController();
  int _index = 0;
  String _purpose = 'Yeni arkadaş';
  String _district = 'Konyaaltı';
  final Set<String> _interests = {'Kahve', 'Müzik'};
  bool _locationAllowed = false;
  String _avatarUrl = '';
  bool _isSaving = false;
  bool _isUploadingAvatar = false;

  static const _total = 5;

  @override
  void dispose() {
    _pageController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    if (_isSaving) return;
    if (_index < _total - 1) {
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    await _finishOnboarding();
  }

  Future<void> _finishOnboarding() async {
    if (_isSaving) return;
    if (_bioController.text.trim().length < 10) {
      _message('Kendini anlatan en az 10 karakterlik bir biyografi ekle.');
      return;
    }
    if (_avatarUrl.isEmpty) {
      _message('Devam etmek için profil fotoğrafı ekle.');
      return;
    }
    if (_interests.length < 2) {
      _message('En az iki ilgi alanı seç.');
      return;
    }
    if (!_locationAllowed) {
      _message('Semt özellikleri için konum tercihini tamamla.');
      return;
    }
    setState(() => _isSaving = true);
    try {
      if (!await LocalSessionStore.isDemoMode()) {
        await AccountGateStore.completeOnboarding(
          bio: _bioController.text.trim(),
          interests: _interests.toList(growable: false),
          avatarUrl: _avatarUrl,
          purpose: _purpose,
          neighborhoodSlug: _districtId(_district),
        );
        if (mounted) context.go(AppRoutes.home);
        return;
      }
      final existingProfile = await LocalProfileStore.load();
      await LocalProfileStore.save(
        existingProfile.copyWith(
          bio: _bioController.text.trim(),
          interests: _interests.toList(growable: false),
          avatarUrl:
              _avatarUrl.isEmpty ? existingProfile.avatarUrl : _avatarUrl,
        ),
      );

      final existingPreferences = await LocalDiscoveryPreferencesStore.load();
      await LocalDiscoveryPreferencesStore.save(
        existingPreferences.copyWith(
          purpose: _purpose,
          neighborhoodId: _districtId(_district),
        ),
      );

      await LocalSessionStore.completeOnboarding();
      if (mounted) context.go(AppRoutes.home);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Onboarding kaydedilemedi: $error')),
      );
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _returnToWelcome() async {
    await LocalSessionStore.signOut();
    if (mounted) context.go(AppRoutes.welcome);
  }

  Future<void> _pickAvatar() async {
    if (_isUploadingAvatar) return;
    setState(() => _isUploadingAvatar = true);
    try {
      final result = await ProfileAvatarService.pickAndSave();
      if (result == null || !mounted) return;
      setState(() => _avatarUrl = result.avatarUrl);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fotoğraf yüklenemedi: $error')),
      );
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  String _districtId(String label) => switch (label) {
        'Muratpaşa' => 'muratpasa',
        'Kepez' => 'kepez',
        'Lara' => 'lara',
        _ => 'konyaalti',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                children: [
                  IconButton(
                    tooltip:
                        _index == 0 ? 'Karşılama ekranına dön' : 'Önceki adım',
                    onPressed: () {
                      if (_index == 0) {
                        _returnToWelcome();
                        return;
                      }
                      _pageController.previousPage(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOut,
                      );
                    },
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${_index + 1}/$_total',
                    style: const TextStyle(
                      color: OrtamColors.textSecondary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        minHeight: 7,
                        value: (_index + 1) / _total,
                        color: OrtamColors.brand,
                        backgroundColor: OrtamColors.surfaceSoft,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (value) => setState(() => _index = value),
                children: [
                  _IntroStep(
                    bioController: _bioController,
                    avatarUrl: _avatarUrl,
                    uploadingAvatar: _isUploadingAvatar,
                    onPickAvatar: _pickAvatar,
                  ),
                  _ChoiceStep(
                    title: 'Ne için buradasın?',
                    subtitle: 'Bunu daha sonra değiştirebilirsin.',
                    values: const [
                      'Yeni arkadaş',
                      'Şimdi sohbet',
                      'Kahve',
                      'Bu akşam çık',
                    ],
                    selected: _purpose,
                    onSelected: (value) => setState(() => _purpose = value),
                  ),
                  _InterestStep(
                    selected: _interests,
                    onToggle: (value) {
                      setState(() {
                        if (!_interests.add(value)) _interests.remove(value);
                      });
                    },
                  ),
                  _ChoiceStep(
                    title: 'Hangi semttesin?',
                    subtitle: 'Yakınındaki plan ve eşleşmeleri göstereceğiz.',
                    values: const ['Konyaaltı', 'Muratpaşa', 'Kepez', 'Lara'],
                    selected: _district,
                    onSelected: (value) => setState(() => _district = value),
                  ),
                  _PermissionStep(
                    allowed: _locationAllowed,
                    onChanged: (value) =>
                        setState(() => _locationAllowed = value),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: PrimaryActionButton(
                label: _index == _total - 1 ? 'ORTAM’a gir' : 'Devam et',
                icon: _index == _total - 1
                    ? Icons.rocket_launch_rounded
                    : Icons.arrow_forward_rounded,
                loading: _isSaving,
                onPressed: _next,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroStep extends StatelessWidget {
  const _IntroStep({
    required this.bioController,
    required this.avatarUrl,
    required this.uploadingAvatar,
    required this.onPickAvatar,
  });

  final TextEditingController bioController;
  final String avatarUrl;
  final bool uploadingAvatar;
  final VoidCallback onPickAvatar;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepTitle(
            title: 'Profilini tanıtalım',
            subtitle: 'İlk izlenimin sade ve gerçek olsun.',
          ),
          const SizedBox(height: 26),
          Center(
            child: Stack(
              children: [
                ProfileAvatar(
                  avatarUrl: avatarUrl,
                  size: 112,
                  borderColor: OrtamColors.brand,
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: IconButton(
                    tooltip: 'Profil fotoğrafı ekle',
                    onPressed: uploadingAvatar ? null : onPickAvatar,
                    icon: Icon(
                      uploadingAvatar
                          ? Icons.hourglass_top_rounded
                          : Icons.add_a_photo_outlined,
                      size: 19,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: OrtamColors.brand,
                      foregroundColor: Colors.black,
                      minimumSize: const Size(38, 38),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          TextField(
            controller: bioController,
            maxLines: 4,
            maxLength: 160,
            decoration: const InputDecoration(
              labelText: 'Kısa biyografi',
              hintText: 'Kahve, sahil yürüyüşü ve yeni insanlar...',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoiceStep extends StatelessWidget {
  const _ChoiceStep({
    required this.title,
    required this.subtitle,
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  final String title;
  final String subtitle;
  final List<String> values;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTitle(title: title, subtitle: subtitle),
          const SizedBox(height: 24),
          for (final value in values) ...[
            _ChoiceTile(
              label: value,
              selected: value == selected,
              onTap: () => onSelected(value),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _InterestStep extends StatelessWidget {
  const _InterestStep({required this.selected, required this.onToggle});

  final Set<String> selected;
  final ValueChanged<String> onToggle;

  static const values = [
    'Kahve',
    'Müzik',
    'Spor',
    'Seyahat',
    'Sinema',
    'Oyun',
    'Kitap',
    'Gece hayatı',
    'Yürüyüş',
    'Teknoloji',
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepTitle(
            title: 'İlgi alanların',
            subtitle: 'En az iki tane seçmen iyi eşleşmeler sağlar.',
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final value in values)
                OrtamChoiceChip(
                  label: value,
                  selected: selected.contains(value),
                  onSelected: (_) => onToggle(value),
                  accentColor: OrtamColors.brand,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PermissionStep extends StatelessWidget {
  const _PermissionStep({required this.allowed, required this.onChanged});

  final bool allowed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepTitle(
            title: 'Yakınındaki ORTAM’ı bul',
            subtitle: 'Kesin konumun diğer kullanıcılara gösterilmez.',
          ),
          const SizedBox(height: 30),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: OrtamColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: OrtamColors.border),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  color: OrtamColors.neighborhood,
                  size: 56,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Konum izni',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Mesafeyi hesaplamak ve doğru semt akışını göstermek için kullanılır.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: OrtamColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                SwitchListTile(
                  value: allowed,
                  onChanged: onChanged,
                  title: const Text('Konuma izin ver'),
                  subtitle: Text(allowed ? 'Açık' : 'Kapalı'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepTitle extends StatelessWidget {
  const _StepTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: const TextStyle(
            color: OrtamColors.textSecondary,
            fontSize: 15,
          ),
        ),
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? OrtamColors.brand.withValues(alpha: 0.10)
          : OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? OrtamColors.brand : OrtamColors.border,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? OrtamColors.brand : OrtamColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
