import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/features/auth/data/account_gate_store.dart';
import 'package:ortam_app/features/auth/data/auth_repository_provider.dart';
import 'package:ortam_app/features/auth/domain/account_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({this.email, super.key});
  final String? email;

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  bool _busy = false;

  Future<void> _resend() async {
    final email = widget.email?.trim() ?? '';
    if (email.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await AuthRepositoryProvider.create().resendConfirmation(email: email);
      _message('Doğrulama e-postası yeniden gönderildi.');
    } catch (error) {
      _message('E-posta gönderilemedi: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (SupabaseBootstrap.isInitialized) {
        await Supabase.instance.client.auth.refreshSession();
      }
      final destination = await AccountGateStore.destination();
      if (!mounted) return;
      context.go(switch (destination) {
        AccountGateDestination.home => AppRoutes.home,
        AccountGateDestination.onboarding => AppRoutes.onboarding,
        AccountGateDestination.identityCompletion =>
          AppRoutes.identityCompletion,
        AccountGateDestination.restricted => AppRoutes.accountRestricted,
        AccountGateDestination.emailVerification => AppRoutes.emailVerification,
        AccountGateDestination.welcome => AppRoutes.welcome,
      });
    } catch (error) {
      _message('Doğrulama henüz tamamlanmadı: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('E-postanı doğrula')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.mark_email_unread_outlined, size: 72),
                const SizedBox(height: 20),
                const Text(
                  'Gelen kutundaki güvenli bağlantıyı aç',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.email?.isNotEmpty == true
                      ? '${widget.email} adresine doğrulama bağlantısı gönderdik.'
                      : 'E-posta doğrulanmadan ana uygulamaya erişilemez.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _busy ? null : _check,
                  child: const Text('Doğruladım, kontrol et'),
                ),
                TextButton(
                  onPressed: _busy || widget.email?.isNotEmpty != true
                      ? null
                      : _resend,
                  child: const Text('E-postayı yeniden gönder'),
                ),
              ],
            ),
          ),
        ),
      );
}
