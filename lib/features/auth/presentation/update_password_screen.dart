import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/features/auth/data/auth_repository_provider.dart';

class UpdatePasswordScreen extends StatefulWidget {
  const UpdatePasswordScreen({super.key});
  @override
  State<UpdatePasswordScreen> createState() => _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState extends State<UpdatePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AuthRepositoryProvider.create().updatePassword(
        password: _password.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Şifren güvenle güncellendi.')),
      );
      context.go(AppRoutes.bootstrap);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Şifre güncellenemedi: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Yeni şifre belirle')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Yeni şifre'),
                validator: (value) => (value?.length ?? 0) < 10
                    ? 'En az 10 karakter kullan.'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _confirmation,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Yeni şifre tekrar'),
                validator: (value) =>
                    value != _password.text ? 'Şifreler eşleşmiyor.' : null,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Kaydediliyor…' : 'Şifreyi güncelle'),
              ),
            ],
          ),
        ),
      );
}
