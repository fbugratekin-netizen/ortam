import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/config/link_config.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/empty_state.dart';
import 'package:ortam_app/features/friends/data/local_friend_store.dart';
import 'package:ortam_app/features/friends/data/live_friend_store.dart';
import 'package:ortam_app/features/friends/domain/friend_request.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/profile/domain/public_profile.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _friendCode;
  String? _inviteLink;
  Set<String> _friendIds = <String>{};
  List<FriendRequestRecord> _requests = const [];
  List<PublicProfile> _friendProfiles = const [];
  List<PublicProfile> _searchResults = const [];
  bool _isSearching = false;
  bool _isLoading = true;
  String? _loadError;
  StreamSubscription<int>? _subscription;
  RealtimeChannel? _liveChannel;

  @override
  void initState() {
    super.initState();
    _subscription = LocalFriendStore.changes.listen((_) => _load());
    _load();
    _watchLive();
  }

  Future<void> _watchLive() async {
    if (await BackendMode.isLive() && mounted) {
      _liveChannel = LiveFriendStore.watch(_load);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    final channel = _liveChannel;
    if (channel != null) {
      BackendMode.client.removeChannel(channel);
    }
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final code = await LocalFriendStore.getOrCreateFriendCode();
      final profile = await LocalProfileStore.load();
      final ids = await LocalFriendStore.loadFriendIds();
      final friendProfiles = await LocalFriendStore.loadFriendProfiles();
      final requests = await LocalFriendStore.loadRequests();
      final link = _buildInviteLink(code, profile.displayName);
      if (!mounted) return;
      setState(() {
        _friendCode = code;
        _inviteLink = link;
        _friendIds = ids;
        _friendProfiles = friendProfiles;
        _requests = requests;
        _isLoading = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Arkadaşlık bilgileri yüklenemedi.';
      });
    }
  }

  String _buildInviteLink(String code, String inviterName) {
    return LinkConfig.friendInvite(code);
  }

  Future<void> _search(String value) async {
    final query = value.trim();
    setState(() {
      _query = value;
      _isSearching = query.length >= 2;
      if (query.length < 2) _searchResults = const [];
    });
    if (query.length < 2) return;
    final results = await LocalFriendStore.searchProfiles(query);
    if (!mounted || _query.trim() != query) return;
    setState(() {
      _searchResults = results;
      _isSearching = false;
    });
  }

  Future<void> _copy(String value, String message) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  FriendRequestRecord? _pendingFor(String userId) {
    for (final request in _requests) {
      if (request.userId == userId && request.isPending) return request;
    }
    return null;
  }

  Future<void> _sendRequest(PublicProfile profile) async {
    await LocalFriendStore.sendRequest(
      userId: profile.id,
      displayName: profile.displayName,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${profile.displayName} kullanıcısına istek gönderildi.'),
      ),
    );
  }

  Future<void> _cancelRequest(FriendRequestRecord request) async {
    await LocalFriendStore.cancelOutgoingRequest(request.id);
  }

  Future<void> _respond(
    FriendRequestRecord request, {
    required bool accept,
  }) async {
    await LocalFriendStore.respondToRequest(
      requestId: request.id,
      accept: accept,
    );
  }

  @override
  Widget build(BuildContext context) {
    final results = _searchResults;
    final friendProfiles = _friendProfiles;
    final normalized = _query.trim();
    final incomingRequests = _requests
        .where(
          (item) =>
              item.direction == FriendRequestDirection.incoming &&
              item.isPending,
        )
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Arkadaşlar'),
      ),
      body: SafeArea(
        top: false,
        child: _loadError != null
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  EmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Bağlantı kurulamadı',
                    message: _loadError!,
                    actionLabel: 'Tekrar dene',
                    onAction: _load,
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: OrtamColors.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: OrtamColors.brand.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Arkadaş davetin',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Kodunu veya bağlantını paylaş. Daveti açan kişi sana arkadaşlık isteği gönderir; arkadaşlık iki tarafın onayıyla kurulur.',
                          style: TextStyle(
                            color: OrtamColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_isLoading)
                          const Center(child: CircularProgressIndicator())
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 13,
                                  ),
                                  decoration: BoxDecoration(
                                    color: OrtamColors.surfaceRaised,
                                    borderRadius: BorderRadius.circular(14),
                                    border:
                                        Border.all(color: OrtamColors.border),
                                  ),
                                  child: Text(
                                    _friendCode ?? '',
                                    style: const TextStyle(
                                      letterSpacing: 3,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: 'Arkadaş kodunu kopyala',
                                onPressed: _friendCode == null
                                    ? null
                                    : () => _copy(
                                          _friendCode!,
                                          'Arkadaş kodu kopyalandı.',
                                        ),
                                icon: const Icon(Icons.copy_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _inviteLink == null
                                ? null
                                : () => _copy(
                                      _inviteLink!,
                                      'Arkadaş davet bağlantısı kopyalandı.',
                                    ),
                            icon: const Icon(Icons.link_rounded),
                            label: const Text('Davet bağlantısını kopyala'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (incomingRequests.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const Text(
                      'Bekleyen istekler',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 10),
                    for (final request in incomingRequests) ...[
                      _IncomingRequestTile(
                        request: request,
                        onAccept: () => _respond(request, accept: true),
                        onDecline: () => _respond(request, accept: false),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                  const SizedBox(height: 20),
                  const Text(
                    'Arkadaşların',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  if (_friendIds.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: OrtamColors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: OrtamColors.border),
                      ),
                      child: const Text(
                        'Henüz arkadaşın yok. Kullanıcı adıyla ara veya davet bağlantını paylaş.',
                        style: TextStyle(color: OrtamColors.textSecondary),
                      ),
                    )
                  else
                    for (final profile in friendProfiles) ...[
                      _FriendResultTile(
                        profile: profile,
                        relation: _FriendRelation.friend,
                        onOpenProfile: () => context.push(
                          '/user/${profile.id}?name=${Uri.encodeQueryComponent(profile.displayName)}',
                        ),
                        onSendRequest: null,
                        onCancelRequest: null,
                      ),
                      const SizedBox(height: 10),
                    ],
                  const SizedBox(height: 20),
                  const Text(
                    'Kullanıcı ara',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchController,
                    onChanged: _search,
                    decoration: const InputDecoration(
                      hintText: 'Kullanıcı adı veya semt yaz',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (normalized.length < 2)
                    const _SearchHint()
                  else if (_isSearching)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (results.isEmpty)
                    const _SearchEmpty()
                  else
                    for (final profile in results) ...[
                      Builder(
                        builder: (context) {
                          final request = _pendingFor(profile.id);
                          final relation = _friendIds.contains(profile.id)
                              ? _FriendRelation.friend
                              : request?.direction ==
                                      FriendRequestDirection.outgoing
                                  ? _FriendRelation.outgoingPending
                                  : request?.direction ==
                                          FriendRequestDirection.incoming
                                      ? _FriendRelation.incomingPending
                                      : _FriendRelation.none;
                          return _FriendResultTile(
                            profile: profile,
                            relation: relation,
                            onOpenProfile: () => context.push(
                              '/user/${profile.id}?name=${Uri.encodeQueryComponent(profile.displayName)}',
                            ),
                            onSendRequest: relation == _FriendRelation.none
                                ? () => _sendRequest(profile)
                                : null,
                            onCancelRequest:
                                relation == _FriendRelation.outgoingPending &&
                                        request != null
                                    ? () => _cancelRequest(request)
                                    : null,
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
      ),
    );
  }
}

enum _FriendRelation { none, outgoingPending, incomingPending, friend }

class _FriendResultTile extends StatelessWidget {
  const _FriendResultTile({
    required this.profile,
    required this.relation,
    required this.onOpenProfile,
    required this.onSendRequest,
    required this.onCancelRequest,
  });

  final PublicProfile profile;
  final _FriendRelation relation;
  final VoidCallback onOpenProfile;
  final VoidCallback? onSendRequest;
  final VoidCallback? onCancelRequest;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: OrtamColors.border),
      ),
      child: ListTile(
        onTap: onOpenProfile,
        leading: CircleAvatar(
          backgroundColor: OrtamColors.brand.withValues(alpha: 0.14),
          child: Text(
            profile.displayName.substring(0, 1).toUpperCase(),
            style: const TextStyle(
              color: OrtamColors.brand,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                profile.displayName,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            if (profile.isVerified) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.verified_rounded,
                color: OrtamColors.brand,
                size: 16,
              ),
            ],
          ],
        ),
        subtitle: Text('${profile.age} • ${profile.district}'),
        trailing: switch (relation) {
          _FriendRelation.friend => const Chip(
              avatar: Icon(Icons.check_rounded, size: 16),
              label: Text('Arkadaş'),
            ),
          _FriendRelation.outgoingPending => TextButton.icon(
              onPressed: onCancelRequest,
              icon: const Icon(Icons.schedule_rounded, size: 18),
              label: const Text('İstek gönderildi'),
            ),
          _FriendRelation.incomingPending => const Chip(
              avatar: Icon(Icons.mark_email_unread_outlined, size: 16),
              label: Text('Seni bekliyor'),
            ),
          _FriendRelation.none => IconButton.filledTonal(
              tooltip: 'Arkadaşlık isteği gönder',
              onPressed: onSendRequest,
              icon: const Icon(Icons.person_add_alt_1_rounded),
            ),
        },
      ),
    );
  }
}

class _IncomingRequestTile extends StatelessWidget {
  const _IncomingRequestTile({
    required this.request,
    required this.onAccept,
    required this.onDecline,
  });

  final FriendRequestRecord request;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OrtamColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OrtamColors.duo.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: OrtamColors.duo.withValues(alpha: 0.16),
            child: Text(request.displayName.substring(0, 1).toUpperCase()),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              request.displayName,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
          IconButton.filled(
            tooltip: 'Onayla',
            onPressed: onAccept,
            icon: const Icon(Icons.check_rounded),
          ),
          const SizedBox(width: 6),
          IconButton.outlined(
            tooltip: 'Reddet',
            onPressed: onDecline,
            icon: const Icon(Icons.close_rounded),
            style: IconButton.styleFrom(foregroundColor: OrtamColors.danger),
          ),
        ],
      ),
    );
  }
}

class _SearchHint extends StatelessWidget {
  const _SearchHint();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 26),
      child: Column(
        children: [
          Icon(
            Icons.manage_search_rounded,
            size: 48,
            color: OrtamColors.textMuted,
          ),
          SizedBox(height: 10),
          Text(
            'Aramak istediğin kullanıcı adını yaz.',
            textAlign: TextAlign.center,
            style: TextStyle(color: OrtamColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _SearchEmpty extends StatelessWidget {
  const _SearchEmpty();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 26),
      child: Column(
        children: [
          Icon(
            Icons.person_search_rounded,
            size: 48,
            color: OrtamColors.textMuted,
          ),
          SizedBox(height: 10),
          Text(
            'Bu kullanıcı adıyla eşleşen profil bulunamadı.',
            textAlign: TextAlign.center,
            style: TextStyle(color: OrtamColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
