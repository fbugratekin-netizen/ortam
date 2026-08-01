import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/ortam_logo.dart';
import 'package:ortam_app/features/auth/data/account_gate_store.dart';
import 'package:ortam_app/features/auth/domain/account_gate.dart';

class BootstrapScreen extends StatefulWidget {
  const BootstrapScreen({super.key});

  @override
  State<BootstrapScreen> createState() => _BootstrapScreenState();
}

class _BootstrapScreenState extends State<BootstrapScreen> {
  String? _error;
  @override
  void initState() {
    super.initState();
    _resolveDestination();
  }

  Future<void> _resolveDestination() async {
    try {
      final initialLink = await AppLinks().getInitialLink().timeout(
            const Duration(milliseconds: 250),
            onTimeout: () => null,
          );
      if (initialLink?.scheme == 'ortam' &&
          initialLink?.host == 'auth-callback' &&
          initialLink?.path == '/recovery') {
        if (mounted) context.go(AppRoutes.updatePassword);
        return;
      }
    } catch (_) {
      // Unsupported desktop/test hosts do not expose deep links.
    }
    try {
      final destination = await AccountGateStore.destination();
      if (!mounted) return;
      context.go(switch (destination) {
        AccountGateDestination.welcome => AppRoutes.welcome,
        AccountGateDestination.emailVerification => AppRoutes.emailVerification,
        AccountGateDestination.identityCompletion =>
          AppRoutes.identityCompletion,
        AccountGateDestination.onboarding => AppRoutes.onboarding,
        AccountGateDestination.restricted => AppRoutes.accountRestricted,
        AccountGateDestination.home => AppRoutes.home,
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const OrtamLogo(),
              const SizedBox(height: 22),
              if (_error == null)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: OrtamColors.brand,
                  ),
                )
              else ...[
                const Icon(Icons.cloud_off_rounded, color: OrtamColors.warning),
                const SizedBox(height: 10),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    'Hesap durumu doğrulanamadı. Güvenlik nedeniyle uygulama açılmadı.',
                    textAlign: TextAlign.center,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() => _error = null);
                    _resolveDestination();
                  },
                  child: const Text('Tekrar dene'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
