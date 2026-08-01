import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/features/auth/data/account_gate_store.dart';
import 'package:ortam_app/features/auth/domain/legal_config.dart';

class IdentityCompletionScreen extends StatefulWidget {
  const IdentityCompletionScreen({super.key});
  @override
  State<IdentityCompletionScreen> createState() =>
      _IdentityCompletionScreenState();
}

class _IdentityCompletionScreenState extends State<IdentityCompletionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  DateTime? _birthDate;
  bool _accepted = false;
  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 20),
      firstDate: DateTime(now.year - 99),
      lastDate: DateTime(now.year - 18, now.month, now.day),
    );
    if (date != null && mounted) setState(() => _birthDate = date);
  }

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    if (!_accepted || _birthDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yaş ve sözleşme onayı zorunludur.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await AccountGateStore.completeOAuthRegistration(
        username: _username.text.trim().toLowerCase(),
        birthDate: _birthDate!,
        termsVersion: LegalConfig.currentTermsVersion,
        privacyVersion: LegalConfig.currentPrivacyVersion,
      );
      if (mounted) context.go(AppRoutes.onboarding);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bilgiler kaydedilemedi: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Hesabını tamamla')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Google veya Apple hesabından alamadığımız zorunlu bilgileri tamamla.',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _username,
                decoration: const InputDecoration(
                  labelText: 'Benzersiz kullanıcı adı',
                  prefixText: '@',
                ),
                validator: (value) => RegExp(r'^[a-z0-9_]{3,24}$')
                        .hasMatch(value?.trim().toLowerCase() ?? '')
                    ? null
                    : '3–24 karakter; küçük harf, sayı ve alt çizgi kullan.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.cake_outlined),
                label: Text(
                  _birthDate == null
                      ? 'Doğum tarihini seç'
                      : '${_birthDate!.day}.${_birthDate!.month}.${_birthDate!.year}',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _accepted,
                onChanged: (value) =>
                    setState(() => _accepted = value ?? false),
                title: Wrap(
                  children: [
                    TextButton(
                      onPressed: () => context.push(AppRoutes.terms),
                      child: const Text('Kullanım Koşulları'),
                    ),
                    const Text(' ve '),
                    TextButton(
                      onPressed: () => context.push(AppRoutes.privacyPolicy),
                      child: const Text('Gizlilik/KVKK'),
                    ),
                    const Text(' metnini kabul ediyorum.'),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: const Text('Devam et'),
              ),
            ],
          ),
        ),
      );
}
