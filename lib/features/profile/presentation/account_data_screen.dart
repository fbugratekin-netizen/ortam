import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/info_banner.dart';
import 'package:ortam_app/features/profile/data/account_deletion_service.dart';

class AccountDataScreen extends StatefulWidget {
  const AccountDataScreen({super.key});

  @override
  State<AccountDataScreen> createState() => _AccountDataScreenState();
}

class _AccountDataScreenState extends State<AccountDataScreen> {
  bool _isBusy = false;

  Future<void> _signOut() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await AccountDeletionService.signOut();
      if (mounted) context.go(AppRoutes.welcome);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _message('Oturum kapatılamadı. Tekrar dene.');
    }
  }

  Future<void> _showExport() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final json = await AccountDeletionService.exportMyData();
      if (!mounted) return;
      setState(() => _isBusy = false);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Yerel veri önizlemesi'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: SelectableText(
                json,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Kapat'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _message('Veri özeti hazırlanamadı.');
    }
  }

  Future<void> _deleteAccount() async {
    if (_isBusy) return;
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Hesabı kalıcı olarak sil?'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Profilin, tercihlerin, engel listen ve yerel plan verilerin silinecek. Bu işlem geri alınamaz.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Onaylamak için SİL yaz',
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Vazgeç'),
                ),
                FilledButton(
                  onPressed: _matchesDeleteConfirmation(controller.text)
                      ? () => Navigator.pop(dialogContext, true)
                      : null,
                  style: FilledButton.styleFrom(
                      backgroundColor: OrtamColors.danger),
                  child: const Text('Hesabı sil'),
                ),
              ],
            ),
          ),
        ) ??
        false;
    controller.dispose();
    if (!mounted || !confirmed) return;

    setState(() => _isBusy = true);
    try {
      final result = await AccountDeletionService.deleteCurrentAccount();
      if (!mounted) return;
      final message = result.remoteAccountDeleted
          ? 'Hesap ve veriler veritabanından silindi.'
          : 'Demo hesap ve bu cihazdaki uygulama verileri silindi.';
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Silme tamamlandı'),
          content: Text(message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Tamam'),
            ),
          ],
        ),
      );
      if (mounted) context.go(AppRoutes.welcome);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _message(
        'Hesap silinemedi. Canlı Supabase kullanılıyorsa delete-account Edge Function yayımlanmış olmalı.',
      );
    }
  }

  bool _matchesDeleteConfirmation(String value) {
    final normalized = value.trim().toUpperCase();
    return normalized == 'SİL' || normalized == 'SIL';
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Hesap ve veriler'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
          children: [
            const InfoBanner(
              message:
                  'Demo modunda işlemler bu tarayıcıdaki verileri temizler. Supabase bağlandığında hesap silme Edge Function üzerinden yapılır.',
              color: OrtamColors.duo,
            ),
            const SizedBox(height: 16),
            _ActionCard(
              icon: Icons.data_object_rounded,
              color: OrtamColors.duo,
              title: 'Verilerimi görüntüle',
              subtitle:
                  'Bu cihazda kayıtlı uygulama verilerini JSON olarak önizle.',
              onTap: _isBusy ? null : _showExport,
            ),
            const SizedBox(height: 10),
            _ActionCard(
              icon: Icons.devices_rounded,
              color: OrtamColors.brand,
              title: 'Cihazlar ve oturumlar',
              subtitle:
                  'Aktif cihazları gör ve diğer oturumları güvenle kapat.',
              onTap: _isBusy
                  ? null
                  : () => context.push(AppRoutes.accountSessions),
            ),
            const SizedBox(height: 10),
            _ActionCard(
              icon: Icons.logout_rounded,
              color: OrtamColors.warning,
              title: 'Oturumu kapat',
              subtitle: 'Bu cihazdaki oturumu kapat ve karşılama ekranına dön.',
              onTap: _isBusy ? null : _signOut,
            ),
            const SizedBox(height: 18),
            const Text(
              'Tehlikeli bölge',
              style: TextStyle(
                color: OrtamColors.danger,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            _ActionCard(
              icon: Icons.delete_forever_rounded,
              color: OrtamColors.danger,
              title: 'Hesabı ve verileri sil',
              subtitle:
                  'Hesabı kalıcı olarak sil, oturumu kapat ve karşılama ekranına dön.',
              onTap: _isBusy ? null : _deleteAccount,
            ),
            if (_isBusy) ...[
              const SizedBox(height: 18),
              const Center(child: CircularProgressIndicator()),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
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
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      child: ListTile(
        enabled: onTap != null,
        onTap: onTap,
        leading: Icon(icon, color: color),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}
