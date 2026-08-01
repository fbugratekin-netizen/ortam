import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/profile/data/local_blocked_users_store.dart';

class SafetyScreen extends StatefulWidget {
  const SafetyScreen({super.key});

  @override
  State<SafetyScreen> createState() => _SafetyScreenState();
}

class _SafetyScreenState extends State<SafetyScreen> {
  int? _blockedCount;

  @override
  void initState() {
    super.initState();
    _refreshBlockedCount();
  }

  Future<void> _refreshBlockedCount() async {
    final users = await LocalBlockedUsersStore.load();
    if (mounted) setState(() => _blockedCount = users.length);
  }

  Future<void> _openBlockedUsers() async {
    await context.push(AppRoutes.blockedUsers);
    await _refreshBlockedCount();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Güvenlik merkezi'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
          children: [
            _SafetyCard(
              icon: Icons.verified_user_outlined,
              color: OrtamColors.brand,
              title: 'Profil doğrulama',
              subtitle: 'Selfie, kimlik veya üniversite doğrulaması yap.',
              onTap: () => context.push(AppRoutes.verification),
            ),
            const SizedBox(height: 10),
            _SafetyCard(
              icon: Icons.report_outlined,
              color: OrtamColors.danger,
              title: 'Şikâyetlerim',
              subtitle: 'Gönderdiğin bildirimleri takip et.',
              onTap: () => context.push(AppRoutes.reports),
            ),
            const SizedBox(height: 10),
            _SafetyCard(
              icon: Icons.block_rounded,
              color: OrtamColors.warning,
              title: 'Engellenen kullanıcılar',
              subtitle: _blockedCount == null
                  ? 'Liste yükleniyor...'
                  : '$_blockedCount kullanıcı • Engelleri görüntüle veya kaldır.',
              onTap: _openBlockedUsers,
            ),
            const SizedBox(height: 10),
            _SafetyCard(
              icon: Icons.phonelink_lock_rounded,
              color: OrtamColors.duo,
              title: 'Aktif oturumlar',
              subtitle: 'Bu cihaz • Chrome Web',
              onTap: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Aktif oturumlar'),
                  content: const Text('Bu cihazdaki Chrome Web oturumu aktif.'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Kapat'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _SafetyCard(
              icon: Icons.delete_outline_rounded,
              color: OrtamColors.danger,
              title: 'Hesap ve veriler',
              subtitle: 'Veri görüntüleme, oturum kapatma ve hesap silme.',
              onTap: () => context.push(AppRoutes.accountData),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyCard extends StatelessWidget {
  const _SafetyCard({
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
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
