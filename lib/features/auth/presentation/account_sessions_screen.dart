import 'package:flutter/material.dart';
import 'package:ortam_app/features/auth/data/account_session_store.dart';
import 'package:ortam_app/features/auth/domain/account_session.dart';

class AccountSessionsScreen extends StatefulWidget {
  const AccountSessionsScreen({super.key});
  @override
  State<AccountSessionsScreen> createState() => _AccountSessionsScreenState();
}

class _AccountSessionsScreenState extends State<AccountSessionsScreen> {
  List<AccountSession> _sessions = const [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final sessions = await AccountSessionStore.load();
      if (mounted) setState(() => _sessions = sessions);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _closeOthers() async {
    setState(() => _busy = true);
    try {
      await AccountSessionStore.signOutOthers();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Diğer tüm oturumlar kapatıldı.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Cihazlar ve oturumlar')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final session in _sessions)
                    ListTile(
                      leading: Icon(
                        session.platform == 'web'
                            ? Icons.language_rounded
                            : Icons.phone_android_rounded,
                      ),
                      title: Text(session.deviceLabel),
                      subtitle: Text(
                        session.revokedAt != null
                            ? 'Oturum kapatıldı'
                            : session.current
                                ? 'Bu cihaz • aktif'
                                : 'Son kullanım: ${session.lastSeenAt.toLocal()}',
                      ),
                      trailing: session.current
                          ? const Chip(label: Text('Bu cihaz'))
                          : null,
                    ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _busy ||
                            !_sessions.any(
                              (session) =>
                                  !session.current && session.revokedAt == null,
                            )
                        ? null
                        : _closeOthers,
                    icon: const Icon(Icons.phonelink_erase_rounded),
                    label: const Text('Diğer tüm oturumları kapat'),
                  ),
                ],
              ),
      );
}
