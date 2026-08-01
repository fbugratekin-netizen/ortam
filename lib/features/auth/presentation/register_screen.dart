import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/widgets/primary_action_button.dart';
import 'package:ortam_app/features/auth/data/auth_repository_provider.dart';
import 'package:ortam_app/features/auth/domain/auth_repository.dart';
import 'package:ortam_app/features/auth/domain/legal_config.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _accepted = false;
  bool _loading = false;
  DateTime? _birthDate;

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    if (!_accepted) {
      _message('Devam etmek için koşulları kabul et.');
      return;
    }

    setState(() => _loading = true);
    try {
      final result = await AuthRepositoryProvider.create().signUp(
        displayName: _nameController.text.trim(),
        username: _usernameController.text.trim(),
        birthDate: _birthDate!,
        email: _emailController.text.trim(),
        password: _passwordController.text,
        termsVersion: LegalConfig.currentTermsVersion,
        privacyVersion: LegalConfig.currentPrivacyVersion,
      );
      if (!mounted) return;

      if (result == SignUpResult.emailConfirmationRequired) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            title: const Text('E-postanı doğrula'),
            content: const Text(
              'Hesabın oluşturuldu. Gelen kutundaki doğrulama bağlantısına bastıktan sonra giriş yapabilirsin.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Tamam'),
              ),
            ],
          ),
        );
        if (mounted) {
          context.go(
            '${AppRoutes.emailVerification}?email=${Uri.encodeQueryComponent(_emailController.text.trim())}',
          );
        }
        return;
      }

      context.go(AppRoutes.onboarding);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message(_friendlyAuthError(error));
    }
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 20, now.month, now.day),
      firstDate: DateTime(now.year - 99, now.month, now.day),
      lastDate: DateTime(now.year - 18, now.month, now.day),
      helpText: 'Doğum tarihini seç',
    );
    if (selected != null && mounted) setState(() => _birthDate = selected);
  }

  String _friendlyAuthError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('already registered') ||
        message.contains('user already registered')) {
      return 'Bu e-posta adresiyle daha önce hesap açılmış.';
    }
    if (message.contains('password')) {
      return 'Şifre güvenlik koşullarını karşılamıyor.';
    }
    if (message.contains('network') || message.contains('socket')) {
      return 'İnternet bağlantısı kurulamadı.';
    }
    return 'Hesap oluşturulamadı. Bilgilerini kontrol edip tekrar dene.';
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
        leading: IconButton(
          tooltip: 'Karşılama ekranına dön',
          onPressed: () => context.go(AppRoutes.welcome),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ORTAM’a katıl',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  SupabaseBootstrap.isInitialized
                      ? 'Gerçek hesabını oluştur, ardından profilini tamamla.'
                      : 'Demo hesabını oluştur, ardından profilini tamamla.',
                ),
                const SizedBox(height: 28),
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Adın',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  validator: (value) => (value?.trim().length ?? 0) < 2
                      ? 'En az 2 karakter gir.'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _usernameController,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.none,
                  decoration: const InputDecoration(
                    labelText: 'Kullanıcı adı',
                    prefixText: '@',
                    prefixIcon: Icon(Icons.alternate_email_rounded),
                  ),
                  validator: (value) => RegExp(r'^[a-z0-9_]{3,24}$')
                          .hasMatch(value?.trim().toLowerCase() ?? '')
                      ? null
                      : '3–24 karakter; küçük harf, sayı ve alt çizgi kullan.',
                ),
                const SizedBox(height: 14),
                FormField<DateTime>(
                  validator: (_) =>
                      _birthDate == null ? 'Doğum tarihini seç.' : null,
                  builder: (field) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _pickBirthDate,
                        icon: const Icon(Icons.cake_outlined),
                        label: Text(
                          _birthDate == null
                              ? 'Doğum tarihini seç'
                              : '${_birthDate!.day.toString().padLeft(2, '0')}.${_birthDate!.month.toString().padLeft(2, '0')}.${_birthDate!.year}',
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          alignment: Alignment.centerLeft,
                        ),
                      ),
                      if (field.hasError)
                        Padding(
                          padding: const EdgeInsets.only(left: 12, top: 6),
                          child: Text(
                            field.errorText!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'E-posta',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    return !text.contains('@') || !text.contains('.')
                        ? 'Geçerli bir e-posta adresi gir.'
                        : null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordController,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: const InputDecoration(
                    labelText: 'Şifre',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                  ),
                  validator: (value) => (value ?? '').length < 8
                      ? 'Şifre en az 8 karakter olmalı.'
                      : null,
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _accepted,
                  onChanged: (value) =>
                      setState(() => _accepted = value ?? false),
                  title: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('18 yaş veya üzerindeyim; '),
                      TextButton(
                        onPressed: () => context.push(AppRoutes.terms),
                        child: const Text('Kullanım Koşulları'),
                      ),
                      const Text(' ve '),
                      TextButton(
                        onPressed: () => context.push(AppRoutes.privacyPolicy),
                        child: const Text('Gizlilik/KVKK metnini'),
                      ),
                      const Text(' kabul ediyorum.'),
                    ],
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const SizedBox(height: 18),
                PrimaryActionButton(
                  label: 'Hesabı oluştur',
                  loading: _loading,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
