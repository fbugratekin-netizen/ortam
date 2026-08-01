import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/ortam_logo.dart';
import 'package:ortam_app/core/widgets/primary_action_button.dart';
import 'package:ortam_app/core/widgets/secondary_action_button.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  Future<void> _enterDemo(BuildContext context) async {
    await LocalSessionStore.markAuthenticated();
    if (context.mounted) context.go(AppRoutes.onboarding);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.sizeOf(context).height -
                  MediaQuery.paddingOf(context).vertical -
                  56,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const OrtamLogo(),
                const SizedBox(height: 56),
                Container(
                  width: 86,
                  height: 86,
                  decoration: BoxDecoration(
                    color: OrtamColors.brand.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: OrtamColors.brand.withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Icon(
                    Icons.groups_2_rounded,
                    color: OrtamColors.brand,
                    size: 44,
                  ),
                ),
                const SizedBox(height: 26),
                Text(
                  'Şehrin sosyal\nortamına katıl.',
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        height: 1.02,
                        letterSpacing: -1.5,
                      ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Tekli veya Duo eşleş, semtindeki açık planları keşfet ve doğrulanmış kampüs topluluklarına katıl.',
                  style: TextStyle(
                    color: OrtamColors.textSecondary,
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 34),
                const _TrustRow(
                  icon: Icons.verified_user_outlined,
                  title: 'Güvenli başlangıç',
                  subtitle: 'Şikâyet, engelleme ve doğrulama araçları hazır.',
                ),
                const SizedBox(height: 14),
                const _TrustRow(
                  icon: Icons.location_on_outlined,
                  title: 'Yakınındaki gerçek ortamlar',
                  subtitle: 'Semt ve kampüs odaklı keşif.',
                ),
                const SizedBox(height: 48),
                PrimaryActionButton(
                  label: 'Giriş yap',
                  onPressed: () => context.push(AppRoutes.login),
                ),
                const SizedBox(height: 10),
                SecondaryActionButton(
                  label: 'Hesap oluştur',
                  icon: Icons.person_add_alt_1_rounded,
                  onPressed: () => context.push(AppRoutes.register),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => _enterDemo(context),
                  child: const Center(
                    child: Text(
                      'Demo akışını dene',
                      style: TextStyle(color: OrtamColors.textSecondary),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Devam ederek Kullanım Koşulları ve Gizlilik Politikası’nı kabul etmiş olursun.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: OrtamColors.textMuted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrustRow extends StatelessWidget {
  const _TrustRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: OrtamColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: OrtamColors.border),
          ),
          child: Icon(icon, color: OrtamColors.brand, size: 21),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  color: OrtamColors.textSecondary,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
