import 'package:flutter/material.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/friends/data/live_friend_store.dart';
import 'package:ortam_app/features/friends/data/local_friend_store.dart';
import 'package:ortam_app/features/friends/domain/friend_request.dart';
import 'package:ortam_app/features/profile/data/local_blocked_users_store.dart';
import 'package:ortam_app/features/profile/data/local_profile_link_store.dart';
import 'package:ortam_app/features/profile/data/public_profile_seed.dart';
import 'package:ortam_app/features/profile/data/profile_report_service.dart';
import 'package:ortam_app/features/profile/data/public_profile_photo_store.dart';
import 'package:ortam_app/features/profile/presentation/profile_avatar.dart';
import 'package:ortam_app/features/profile/presentation/profile_link_cards.dart';
import 'package:ortam_app/features/taste/data/external_account_store.dart';
import 'package:ortam_app/features/taste/domain/external_account.dart';
import 'package:ortam_app/features/profile/domain/profile_link.dart';
import 'package:ortam_app/features/profile/domain/public_profile.dart';

class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({
    required this.userId,
    this.fallbackName,
    super.key,
  });

  final String userId;
  final String? fallbackName;

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  bool _isFriend = false;
  bool _isBlocked = false;
  bool _isLoading = true;
  bool _profileUnavailable = false;
  FriendRequestRecord? _pendingRequest;
  PublicProfile? _profile;
  List<ProfileLink> _links = const [];
  List<String> _photos = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final live = await BackendMode.isLive();
    final profile = live
        ? await LiveFriendStore.loadProfileById(widget.userId)
        : PublicProfileSeed.byIdOrName(
            widget.userId,
            fallbackName: widget.fallbackName,
          );
    if (live && profile == null) {
      if (mounted) {
        setState(() {
          _profileUnavailable = true;
          _isLoading = false;
        });
      }
      return;
    }
    final friends = await LocalFriendStore.loadFriendIds();
    final blocked = await LocalBlockedUsersStore.load();
    final request = await LocalFriendStore.pendingRequestForUser(widget.userId);
    final links = await LocalProfileLinkStore.loadPublic(widget.userId);
    final externalAccounts =
        await ExternalAccountStore.loadPublic(widget.userId);
    final photos = live
        ? await PublicProfilePhotoStore.load(widget.userId)
        : const <String>[];
    final externalLinks =
        externalAccounts.where((account) => account.profileUrl != null).map(
              (account) => ProfileLink(
                id: account.id,
                provider: _profileProvider(account.provider),
                url: account.profileUrl!,
                position: account.position,
                isVisible: account.profileVisible,
                customLabel: account.username == null
                    ? null
                    : '${_externalLabel(account.provider)} • @${account.username}',
              ),
            );
    if (!mounted) return;
    setState(() {
      _profile = profile ??
          PublicProfileSeed.byIdOrName(
            widget.userId,
            fallbackName: widget.fallbackName,
          );
      _isFriend = friends.contains(widget.userId);
      _isBlocked = blocked.any((item) => item.id == widget.userId);
      _pendingRequest = request;
      _links = [...externalLinks, ...links];
      _photos = photos;
      _isLoading = false;
    });
  }

  Future<void> _sendFriendRequest() async {
    if (_isBlocked) {
      _message('Engellediğin bir kullanıcıya istek gönderemezsin.');
      return;
    }
    final profile = _profile ??
        PublicProfileSeed.byIdOrName(
          widget.userId,
          fallbackName: widget.fallbackName,
        );
    try {
      final request = await LocalFriendStore.sendRequest(
        userId: profile.id,
        displayName: profile.displayName,
      );
      if (!mounted) return;
      setState(() => _pendingRequest = request);
      _message(
          'Arkadaşlık isteği gönderildi. Karşı taraf onaylayınca arkadaş olacaksınız.');
    } catch (error) {
      if (!mounted) return;
      _message(error.toString().replaceFirst('Bad state: ', ''));
    }
  }

  Future<void> _cancelRequest() async {
    final request = _pendingRequest;
    if (request == null ||
        request.direction != FriendRequestDirection.outgoing) {
      return;
    }
    await LocalFriendStore.cancelOutgoingRequest(request.id);
    if (!mounted) return;
    setState(() => _pendingRequest = null);
    _message('Arkadaşlık isteği iptal edildi.');
  }

  Future<void> _respondToIncoming({required bool accept}) async {
    final request = _pendingRequest;
    if (request == null ||
        request.direction != FriendRequestDirection.incoming) {
      return;
    }
    await LocalFriendStore.respondToRequest(
      requestId: request.id,
      accept: accept,
    );
    if (!mounted) return;
    setState(() {
      _pendingRequest = null;
      _isFriend = accept;
    });
    _message(accept ? 'Artık arkadaşsınız.' : 'Arkadaşlık isteği reddedildi.');
  }

  Future<void> _removeFriend() async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Arkadaşlıktan çıkar?'),
            content: const Text(
              'Kullanıcı arkadaş listenden kaldırılacak. Daha sonra yeniden istek gönderebilirsiniz.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: OrtamColors.danger,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Kaldır'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;
    await LocalFriendStore.removeFriend(widget.userId);
    if (!mounted) return;
    setState(() => _isFriend = false);
    _message('Arkadaş listesinden kaldırıldı.');
  }

  Future<void> _block() async {
    final profile = _profile ??
        PublicProfileSeed.byIdOrName(
          widget.userId,
          fallbackName: widget.fallbackName,
        );
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text('${profile.displayName} engellensin mi?'),
            content: const Text(
              'Birbirinizi eşleşmelerde göremez ve doğrudan iletişim kuramazsınız.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: OrtamColors.danger,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Engelle'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    await LocalBlockedUsersStore.block(
      id: profile.id,
      displayName: profile.displayName,
    );
    await LocalFriendStore.removeFriend(profile.id);
    if (_pendingRequest?.direction == FriendRequestDirection.outgoing) {
      await LocalFriendStore.cancelOutgoingRequest(_pendingRequest!.id);
    }
    if (!mounted) return;
    setState(() {
      _isBlocked = true;
      _isFriend = false;
      _pendingRequest = null;
    });
    _message('Kullanıcı engellendi. Güvenlik Merkezi’nden kaldırabilirsin.');
  }

  Future<void> _report() async {
    final controller = TextEditingController();
    var reason = 'Sahte profil';
    final submitted = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Profili bildir'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: reason,
                    decoration: const InputDecoration(labelText: 'Neden'),
                    items: const [
                      'Sahte profil',
                      'Taciz veya zorbalık',
                      'Uygunsuz içerik',
                      'Spam veya dolandırıcılık',
                      '18 yaşından küçük kullanıcı',
                      'Diğer',
                    ]
                        .map((value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ))
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => reason = value ?? reason),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    maxLines: 4,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      labelText: 'Açıklama (isteğe bağlı)',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Vazgeç'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Gönder'),
                ),
              ],
            ),
          ),
        ) ??
        false;
    if (!submitted) {
      controller.dispose();
      return;
    }
    try {
      await ProfileReportService.submit(
        targetUserId: widget.userId,
        reason: reason,
        details: controller.text,
      );
      if (mounted) _message('Bildirim güvenlik ekibine gönderildi.');
    } catch (_) {
      if (mounted) _message('Bildirim gönderilemedi. Tekrar dene.');
    } finally {
      controller.dispose();
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    if (_profileUnavailable) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text('Profil'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.visibility_off_outlined, size: 48),
                const SizedBox(height: 14),
                const Text(
                  'Bu profil gizli veya artık kullanılamıyor.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: _report,
                  icon: const Icon(Icons.report_outlined),
                  label: const Text('Güvenlik bildirimi gönder'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final profile = _profile ??
        PublicProfileSeed.byIdOrName(
          widget.userId,
          fallbackName: widget.fallbackName,
        );
    final initial = profile.displayName.isEmpty
        ? '?'
        : profile.displayName.substring(0, 1).toUpperCase();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Profil'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'report':
                  _report();
                  return;
                case 'remove_friend':
                  _removeFriend();
                  return;
                case 'cancel_request':
                  _cancelRequest();
                  return;
                case 'block':
                  _block();
                  return;
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'report',
                child: Text('Profili bildir'),
              ),
              if (_isFriend)
                const PopupMenuItem(
                  value: 'remove_friend',
                  child: Text('Arkadaşlıktan çıkar'),
                ),
              if (_pendingRequest?.direction == FriendRequestDirection.outgoing)
                const PopupMenuItem(
                  value: 'cancel_request',
                  child: Text('Arkadaşlık isteğini iptal et'),
                ),
              if (!_isBlocked)
                const PopupMenuItem(
                  value: 'block',
                  child: Text('Kullanıcıyı engelle'),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
          children: [
            Center(
              child: profile.avatarUrl.isEmpty
                  ? CircleAvatar(
                      radius: 58,
                      backgroundColor:
                          OrtamColors.brand.withValues(alpha: 0.13),
                      child: Text(initial,
                          style: const TextStyle(
                              color: OrtamColors.brand,
                              fontSize: 42,
                              fontWeight: FontWeight.w900)),
                    )
                  : ProfileAvatar(
                      avatarUrl: profile.avatarUrl,
                      size: 116,
                      borderColor: OrtamColors.brand,
                    ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${profile.displayName}, ${profile.age}',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (profile.isVerified) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.verified_rounded,
                    color: OrtamColors.brand,
                    size: 21,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${profile.university} • ${profile.district}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: OrtamColors.textSecondary),
            ),
            if (profile.distanceKm != null || profile.isOnline != null) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  if (profile.distanceKm != null)
                    Chip(
                      avatar: const Icon(Icons.near_me_outlined, size: 15),
                      label: Text('Yaklaşık ${profile.distanceKm} km'),
                    ),
                  if (profile.isOnline != null)
                    Chip(
                      avatar: Icon(Icons.circle,
                          size: 10,
                          color: profile.isOnline!
                              ? OrtamColors.success
                              : OrtamColors.textSecondary),
                      label:
                          Text(profile.isOnline! ? 'Çevrimiçi' : 'Çevrimdışı'),
                    ),
                ],
              ),
            ],
            if (_photos.length > 1) ...[
              const SizedBox(height: 18),
              SizedBox(
                height: 360,
                child: PageView.builder(
                  itemCount: _photos.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.network(
                        _photos[index],
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const ColoredBox(
                          color: OrtamColors.surfaceSoft,
                          child: Center(
                            child: Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: OrtamColors.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: OrtamColors.border),
              ),
              child: Text(profile.bio, style: const TextStyle(height: 1.5)),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final interest in profile.interests)
                  Chip(label: Text(interest)),
              ],
            ),
            if (_links.isNotEmpty) ...[
              const SizedBox(height: 16),
              ProfileLinkCards(links: _links),
            ],
            const SizedBox(height: 24),
            if (_isLoading)
              const Center(child: CircularProgressIndicator())
            else if (_isBlocked)
              const _StatusBanner(
                icon: Icons.block_rounded,
                label: 'Bu kullanıcı engellendi',
                color: OrtamColors.danger,
              )
            else if (_isFriend)
              const _StatusBanner(
                icon: Icons.people_alt_rounded,
                label: 'Arkadaşsınız',
                color: OrtamColors.brand,
              )
            else if (_pendingRequest?.direction ==
                FriendRequestDirection.outgoing)
              _StatusBanner(
                icon: Icons.schedule_rounded,
                label: 'Arkadaşlık isteği gönderildi',
                color: OrtamColors.duo,
                actionLabel: 'İptal et',
                onAction: _cancelRequest,
              )
            else if (_pendingRequest?.direction ==
                FriendRequestDirection.incoming)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _respondToIncoming(accept: true),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('İsteği onayla'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.outlined(
                    tooltip: 'Reddet',
                    onPressed: () => _respondToIncoming(accept: false),
                    icon: const Icon(Icons.close_rounded),
                    style: IconButton.styleFrom(
                      foregroundColor: OrtamColors.danger,
                      side: const BorderSide(color: OrtamColors.danger),
                      minimumSize: const Size(52, 52),
                    ),
                  ),
                ],
              )
            else
              FilledButton.icon(
                onPressed: _sendFriendRequest,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Arkadaşlık isteği gönder'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.label,
    required this.color,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String label;
  final Color color;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.42)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label,
                style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

ProfileLinkProvider _profileProvider(ExternalAccountProvider provider) =>
    switch (provider) {
      ExternalAccountProvider.spotify => ProfileLinkProvider.spotify,
      ExternalAccountProvider.letterboxd => ProfileLinkProvider.letterboxd,
      ExternalAccountProvider.steam => ProfileLinkProvider.steam,
    };

String _externalLabel(ExternalAccountProvider provider) => switch (provider) {
      ExternalAccountProvider.spotify => 'Spotify',
      ExternalAccountProvider.letterboxd => 'Letterboxd',
      ExternalAccountProvider.steam => 'Steam',
    };
