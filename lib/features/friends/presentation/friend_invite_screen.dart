import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/friends/data/local_friend_store.dart';
import 'package:ortam_app/features/profile/domain/public_profile.dart';

class FriendInviteScreen extends StatefulWidget {
  const FriendInviteScreen({
    required this.code,
    required this.inviterName,
    super.key,
  });

  final String code;
  final String inviterName;

  @override
  State<FriendInviteScreen> createState() => _FriendInviteScreenState();
}

class _FriendInviteScreenState extends State<FriendInviteScreen> {
  bool _isBusy = false;
  bool _sent = false;
  bool _isLoading = true;
  PublicProfile? _inviterProfile;

  @override
  void initState() {
    super.initState();
    _loadInvite();
  }

  Future<void> _loadInvite() async {
    try {
      final profile = await LocalFriendStore.previewInvite(widget.code);
      if (!mounted) return;
      setState(() {
        _inviterProfile = profile;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _sendRequest() async {
    if (_isBusy || _sent) return;
    setState(() => _isBusy = true);
    try {
      await LocalFriendStore.requestFromInvite(
        token: widget.code,
        fallbackInviterName: widget.inviterName,
      );
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _sent = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Arkadaşlık isteği gönderilemedi.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final inviter = _inviterProfile?.displayName ??
        (widget.inviterName.trim().isEmpty
            ? 'Bir ORTAM kullanıcısı'
            : widget.inviterName.trim());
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
                radius: 54,
                backgroundColor: OrtamColors.brand.withValues(alpha: 0.14),
                child: const Icon(
                  Icons.person_add_alt_1_rounded,
                  color: OrtamColors.brand,
                  size: 52,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                _sent
                    ? 'Arkadaşlık isteği gönderildi'
                    : '$inviter seni ORTAM’a davet etti',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _sent
                    ? '$inviter isteğini onayladığında arkadaş listenizde görünecek.'
                    : 'Davet kodu: ${widget.code}\nArkadaşlık karşı tarafın onayı olmadan kurulmaz.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: OrtamColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: _sent
                    ? () => context.go(AppRoutes.home)
                    : (_isBusy ? null : _sendRequest),
                icon: Icon(
                  _sent ? Icons.home_rounded : Icons.person_add_rounded,
                ),
                label: Text(
                  _sent ? 'Ana sayfaya git' : 'Arkadaşlık isteği gönder',
                ),
                style: FilledButton.styleFrom(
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
