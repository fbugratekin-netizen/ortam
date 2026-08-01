import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/features/auth/data/account_gate_store.dart';
import 'package:ortam_app/features/auth/domain/account_gate.dart';

class AccountRestrictedScreen extends StatefulWidget {
  const AccountRestrictedScreen({super.key});
  @override
  State<AccountRestrictedScreen> createState() =>
      _AccountRestrictedScreenState();
}

class _AccountRestrictedScreenState extends State<AccountRestrictedScreen> {
  final _appeal = TextEditingController();
  AccountGate? _gate;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AccountGateStore.load().then((value) {
      if (mounted) setState(() => _gate = value);
    });
  }

  @override
  void dispose() {
    _appeal.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_appeal.text.trim().length < 20 || _busy) return;
    setState(() => _busy = true);
    try {
      await AccountGateStore.submitAppeal(_appeal.text);
      if (mounted) {
        _appeal.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('İtirazın inceleme kuyruğuna alındı.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Icon(Icons.gpp_bad_outlined, size: 72),
              const SizedBox(height: 16),
              Text(
                _gate?.accountStatus == 'banned'
                    ? 'Hesabın kalıcı olarak kısıtlandı'
                    : 'Hesabın geçici olarak askıya alındı',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              Text(
                _gate?.suspensionReason ?? 'Hesap güvenlik incelemesinde.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _appeal,
                minLines: 4,
                maxLines: 8,
                maxLength: 2000,
                decoration: const InputDecoration(
                  labelText: 'İtiraz açıklaması',
                  alignLabelWithHint: true,
                ),
              ),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: const Text('İtiraz gönder'),
              ),
              TextButton(
                onPressed: () async {
                  await LocalSessionStore.signOut();
                  if (context.mounted) context.go(AppRoutes.welcome);
                },
                child: const Text('Çıkış yap'),
              ),
            ],
          ),
        ),
      );
}
