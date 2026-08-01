import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/primary_action_button.dart';
import 'package:ortam_app/features/auth/data/auth_repository_provider.dart';
import 'package:ortam_app/features/auth/data/account_gate_store.dart';
import 'package:ortam_app/features/auth/domain/account_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  bool _resettingPassword = false;
  StreamSubscription<AuthState>? _authSubscription;

  bool get _isLiveMode => SupabaseBootstrap.isInitialized;

  @override
  void initState() {
    super.initState();
    if (!_isLiveMode) {
      _emailController.text = 'demo@ortam.app';
      _passwordController.text = '12345678';
    }
    if (_isLiveMode) {
      _authSubscription =
          Supabase.instance.client.auth.onAuthStateChange.listen(
        (state) {
          if (state.event == AuthChangeEvent.signedIn && mounted) {
            unawaited(_routeAfterAuth());
          }
        },
      );
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      final repository = AuthRepositoryProvider.create();
      await repository.signIn(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      await _routeAfterAuth();
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage(_friendlyAuthError(error));
    }
  }

  Future<void> _routeAfterAuth() async {
    final destination = await AccountGateStore.destination();
    if (!mounted) return;
    context.go(switch (destination) {
      AccountGateDestination.home => AppRoutes.home,
      AccountGateDestination.onboarding => AppRoutes.onboarding,
      AccountGateDestination.identityCompletion => AppRoutes.identityCompletion,
      AccountGateDestination.restricted => AppRoutes.accountRestricted,
      AccountGateDestination.emailVerification =>
        '${AppRoutes.emailVerification}?email=${Uri.encodeQueryComponent(_emailController.text.trim())}',
      AccountGateDestination.welcome => AppRoutes.welcome,
    });
  }

  Future<void> _resetPassword() async {
    if (_resettingPassword) return;
    final email = _emailController.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      _showMessage('Önce geçerli e-posta adresini yaz.');
      return;
    }

    setState(() => _resettingPassword = true);
    try {
      await AuthRepositoryProvider.create().resetPassword(email: email);
      if (!mounted) return;
      _showMessage(
        _isLiveMode
            ? 'Şifre sıfırlama bağlantısı e-posta adresine gönderildi.'
            : 'Demo modunda e-posta gönderilmez. Giriş bilgileri hazırdır.',
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage(_friendlyAuthError(error));
    } finally {
      if (mounted) setState(() => _resettingPassword = false);
    }
  }

  String _friendlyAuthError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('invalid login credentials')) {
      return 'E-posta veya şifre hatalı.';
    }
    if (message.contains('email not confirmed')) {
      context.go(
        '${AppRoutes.emailVerification}?email=${Uri.encodeQueryComponent(_emailController.text.trim())}',
      );
      return 'Giriş yapmadan önce e-posta adresini doğrula.';
    }
    if (message.contains('network') || message.contains('socket')) {
      return 'İnternet bağlantısı kurulamadı.';
    }
    return 'Giriş yapılamadı. Bilgilerini kontrol edip tekrar dene.';
  }

  Future<void> _oauth({required bool apple}) async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final repository = AuthRepositoryProvider.create();
      if (apple) {
        await repository.signInWithApple();
      } else {
        await repository.signInWithGoogle();
      }
    } catch (error) {
      _showMessage('Giriş başlatılamadı: $error');
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showMessage(String message) {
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
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tekrar hoş geldin',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  _isLiveMode
                      ? 'Supabase hesabınla güvenli biçimde giriş yap.'
                      : 'Yerel demo hesabıyla uygulamayı deneyebilirsin.',
                  style: const TextStyle(color: OrtamColors.textSecondary),
                ),
                const SizedBox(height: 28),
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
                    if (!text.contains('@') || !text.contains('.')) {
                      return 'Geçerli bir e-posta adresi gir.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscure,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: 'Şifre',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (value) {
                    if ((value ?? '').length < 8) {
                      return 'Şifre en az 8 karakter olmalı.';
                    }
                    return null;
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _resettingPassword ? null : _resetPassword,
                    child: Text(
                      _resettingPassword
                          ? 'Gönderiliyor...'
                          : 'Şifremi unuttum',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                PrimaryActionButton(
                  label: 'Giriş yap',
                  loading: _loading,
                  onPressed: _submit,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _loading ? null : () => _oauth(apple: false),
                  icon: const Icon(Icons.g_mobiledata_rounded),
                  label: const Text('Google ile devam et'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _loading ? null : () => _oauth(apple: true),
                  icon: const Icon(Icons.apple_rounded),
                  label: const Text('Apple ile devam et'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                ),
                const SizedBox(height: 18),
                _ModeNotice(isLiveMode: _isLiveMode),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeNotice extends StatelessWidget {
  const _ModeNotice({required this.isLiveMode});

  final bool isLiveMode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OrtamColors.duo.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: OrtamColors.duo.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isLiveMode ? Icons.cloud_done_outlined : Icons.science_outlined,
            color: OrtamColors.duo,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isLiveMode
                  ? 'Canlı mod açık. Oturum Supabase Auth tarafından yönetilir.'
                  : 'Demo modunda hesap ve veriler yalnızca bu cihazda tutulur.',
              style: const TextStyle(
                color: OrtamColors.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
