import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/invitations/data/local_duo_invite_store.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';

class DuoInviteScreen extends StatefulWidget {
  const DuoInviteScreen({
    required this.code,
    required this.inviterName,
    super.key,
  });

  final String code;
  final String inviterName;

  @override
  State<DuoInviteScreen> createState() => _DuoInviteScreenState();
}

class _DuoInviteScreenState extends State<DuoInviteScreen> {
  bool _isBusy = false;
  bool _accepted = false;
  bool _isLoading = true;
  String? _resolvedInviterName;

  @override
  void initState() {
    super.initState();
    _loadInvite();
  }

  Future<void> _loadInvite() async {
    try {
      final invite = await LocalDuoInviteStore.findByCode(widget.code);
      if (!mounted) return;
      setState(() {
        _resolvedInviterName = invite?.inviterName;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _accept() async {
    if (_isBusy || _accepted) return;
    setState(() => _isBusy = true);
    final profile = await LocalProfileStore.load();
    await LocalDuoInviteStore.accept(
      code: widget.code,
      inviterName: _resolvedInviterName ?? widget.inviterName,
      joinedFriendName: profile.displayName,
    );
    await LocalChatStore.ensureDuoRoom(
      participantNames: [
        _resolvedInviterName ?? widget.inviterName,
        profile.displayName,
      ],
    );
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _accepted = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rawInviter = _resolvedInviterName ?? widget.inviterName;
    final inviter =
        rawInviter.trim().isEmpty ? 'Bir ORTAM kullanıcısı' : rawInviter.trim();
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 58,
                backgroundColor: OrtamColors.duo.withValues(alpha: 0.16),
                child: const Icon(
                  Icons.groups_rounded,
                  color: OrtamColors.duo,
                  size: 58,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                _accepted ? 'Duoya katıldın' : '$inviter seni duosuna çağırdı',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _accepted
                    ? 'Duo lobisi hazır. Sohbetler alanında oluşturulan odayı görebilirsin.'
                    : 'Davet kodu: ${widget.code}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: OrtamColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: _accepted
                    ? () => context.go(AppRoutes.chat)
                    : (_isBusy ? null : _accept),
                icon: Icon(
                  _accepted ? Icons.chat_rounded : Icons.group_add_rounded,
                ),
                label: Text(
                  _accepted ? 'Sohbetlere git' : 'Duoya katıl',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: OrtamColors.duo,
                  foregroundColor: Colors.black,
                  minimumSize: const Size.fromHeight(54),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
