import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/widgets/ortam_segmented_tabs.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';
import 'package:ortam_app/features/profile/data/content_report_service.dart';
import 'package:ortam_app/features/university/data/local_campus_feed_store.dart';
import 'package:ortam_app/features/university/data/live_campus_feed_store.dart';
import 'package:ortam_app/features/university/data/university_access_store.dart';
import 'package:ortam_app/features/university/domain/campus_post.dart';
import 'package:ortam_app/features/university/domain/university_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CampusDetailScreen extends StatefulWidget {
  const CampusDetailScreen({required this.universityId, super.key});

  final String universityId;

  @override
  State<CampusDetailScreen> createState() => _CampusDetailScreenState();
}

class _CampusDetailScreenState extends State<CampusDetailScreen> {
  int _tab = 0;
  List<CampusPost> _posts = const [];
  UniversityAccess? _access;
  Object? _error;
  bool _isLoading = true;
  StreamSubscription<void>? _subscription;
  RealtimeChannel? _liveChannel;

  @override
  void initState() {
    super.initState();
    _subscription = LocalCampusFeedStore.changes.listen((_) => _loadPosts());
    _loadPosts();
    _watchLive();
  }

  Future<void> _watchLive() async {
    if (await BackendMode.isLive() && mounted) {
      _liveChannel = LiveCampusFeedStore.watch(
        openCommunity: false,
        onChange: _loadPosts,
      );
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    final channel = _liveChannel;
    if (channel != null) {
      BackendMode.client.removeChannel(channel);
    }
    super.dispose();
  }

  Future<void> _loadPosts() async {
    try {
      final access = await UniversityAccessStore.load();
      final allowed =
          access.verified && access.selected?.id == widget.universityId;
      final posts = allowed
          ? await LocalCampusFeedStore.loadForUniversity(widget.universityId)
          : const <CampusPost>[];
      if (!mounted) return;
      setState(() {
        _access = access;
        _posts = posts;
        _error = null;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleLike(CampusPost post) async {
    await LocalCampusFeedStore.toggleLike(post.id);
  }

  Future<void> _deletePost(CampusPost post) async {
    if (!post.mine) {
      return;
    }
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Gönderi silinsin mi?'),
            content: const Text(
              'Gönderi, yorumları ve beğenileriyle birlikte akıştan tamamen kaldırılacak.',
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
                child: const Text('Gönderiyi sil'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) {
      return;
    }
    await LocalCampusFeedStore.deletePost(post.id);
  }

  Future<void> _openComments(CampusPost post) async {
    await context.push('/campus-post/${post.id}/comments');
    await _loadPosts();
  }

  Future<void> _reportPost(CampusPost post) async {
    try {
      await ContentReportService.submit(
        targetType: 'campus_post',
        targetId: post.id,
        reason: 'Uygunsuz içerik',
      );
      if (mounted) _message('Gönderi inceleme için bildirildi.');
    } catch (_) {
      if (mounted) _message('Bildirim gönderilemedi.');
    }
  }

  Future<void> _joinGroup(CampusGroup group) async {
    final room = await LocalChatStore.joinUniversityRoom(
      groupId: '${widget.universityId}_${group.id}',
      title: group.title,
      kind: group.kind,
    );
    if (!mounted) {
      return;
    }
    await context.push('/chat/room/${room.id}');
  }

  Future<void> _openGeneralChat() async {
    final university = _access?.selected;
    final general = _access?.groups
        .where(
          (group) => group.id == '${widget.universityId}_genel',
        )
        .firstOrNull;
    if (university == null || general == null) {
      _message('Genel kampüs sohbeti şu anda kullanılamıyor.');
      return;
    }
    final room = await LocalChatStore.joinUniversityRoom(
      groupId: general.id,
      title: general.title,
      kind: general.kind,
    );
    if (!mounted) {
      return;
    }
    await context.push('/chat/room/${room.id}');
  }

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final university = _access?.selected;
    final allowed =
        _access?.verified == true && university?.id == widget.universityId;
    final groups = _access?.groups ?? const <CampusGroup>[];
    final faculties =
        groups.where((group) => group.kind == ChatRoomKind.faculty);
    final communities = groups.where(
      (group) =>
          group.kind == ChatRoomKind.community && !group.id.endsWith('_genel'),
    );
    return Scaffold(
      backgroundColor: OrtamColors.background,
      appBar: AppBar(
        backgroundColor: OrtamColors.background,
        title: Text(university?.name ?? 'Kampüs'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
          children: [
            if (_error != null) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.cloud_off_rounded),
                  title: const Text('Kampüs bilgileri yüklenemedi'),
                  trailing: TextButton(
                      onPressed: _loadPosts, child: const Text('Yenile')),
                ),
              ),
              const SizedBox(height: 12),
            ] else if (!_isLoading && !allowed) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.lock_outline_rounded),
                  title: const Text('Doğrulanmış üyelik gerekli'),
                  subtitle: const Text(
                      'Yalnızca doğrulanmış olduğun üniversitenin kampüsüne girebilirsin.'),
                  trailing: TextButton(
                    onPressed: () => context.go('/university'),
                    child: const Text('Uni’ye dön'),
                  ),
                ),
              ),
            ] else if (allowed) ...[
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      OrtamColors.uni.withValues(alpha: 0.16),
                      OrtamColors.surface,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: OrtamColors.uni.withValues(alpha: 0.45),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      color: OrtamColors.single,
                      size: 32,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Bu kampüs alanına yalnızca doğrulanmış öğrenciler erişebilir.',
                        style: TextStyle(
                          color: OrtamColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OrtamSegmentedTabs(
                items: const [
                  OrtamTabItem(label: 'Akış', icon: Icons.dynamic_feed_rounded),
                  OrtamTabItem(
                    label: 'Fakülteler',
                    icon: Icons.account_balance_rounded,
                  ),
                  OrtamTabItem(
                    label: 'Topluluklar',
                    icon: Icons.groups_rounded,
                  ),
                ],
                selectedIndex: _tab,
                onChanged: (index) => setState(() => _tab = index),
                accentColor: OrtamColors.uni,
                compact: true,
              ),
              const SizedBox(height: 16),
              if (_tab == 0) ...[
                _GeneralChatCard(
                  universityName: university!.name,
                  onTap: _openGeneralChat,
                ),
                const SizedBox(height: 12),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_posts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(
                      child: Text(
                        'Kampüs akışında henüz gönderi yok.',
                        style: TextStyle(color: OrtamColors.textSecondary),
                      ),
                    ),
                  )
                else
                  for (final post in _posts) ...[
                    _CampusPost(
                      post: post,
                      onLike: () => _toggleLike(post),
                      onComments: () => _openComments(post),
                      onDelete: post.mine ? () => _deletePost(post) : null,
                      onReport: post.mine ? null : () => _reportPost(post),
                      onOpenProfile: () => context.push(
                        '/user/${post.authorId}?name=${Uri.encodeQueryComponent(post.authorName)}',
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
              ] else if (_tab == 1) ...[
                for (final group in faculties) ...[
                  _CampusTile(group: group, onTap: () => _joinGroup(group)),
                  const SizedBox(height: 10),
                ],
              ] else ...[
                for (final group in communities) ...[
                  _CampusTile(group: group, onTap: () => _joinGroup(group)),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _CampusPost extends StatelessWidget {
  const _CampusPost({
    required this.post,
    required this.onLike,
    required this.onComments,
    required this.onOpenProfile,
    required this.onDelete,
    required this.onReport,
  });

  final CampusPost post;
  final VoidCallback onLike;
  final VoidCallback onComments;
  final VoidCallback onOpenProfile;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OrtamColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrtamColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                onTap: onOpenProfile,
                customBorder: const CircleBorder(),
                child: CircleAvatar(
                  radius: 18,
                  child: Text(
                    post.authorName.isEmpty
                        ? '?'
                        : post.authorName.substring(0, 1).toUpperCase(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: onOpenProfile,
                  child: Text(
                    post.authorName,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
              const Text(
                'Şimdi',
                style: TextStyle(
                  color: OrtamColors.textMuted,
                  fontSize: 11,
                ),
              ),
              if (onDelete != null || onReport != null)
                PopupMenuButton<String>(
                  tooltip: 'Gönderi işlemleri',
                  padding: EdgeInsets.zero,
                  iconSize: 19,
                  onSelected: (value) {
                    if (value == 'delete') {
                      onDelete!();
                    } else if (value == 'report') {
                      onReport!();
                    }
                  },
                  itemBuilder: (context) => [
                    if (onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Gönderiyi sil'),
                      ),
                    if (onReport != null)
                      const PopupMenuItem(
                        value: 'report',
                        child: Text('Gönderiyi bildir'),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(post.body, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton.icon(
                onPressed: onLike,
                icon: Icon(
                  post.likedByMe
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: post.likedByMe ? Colors.redAccent : null,
                ),
                label: Text('${post.likeCount}'),
                style: TextButton.styleFrom(
                  foregroundColor: post.likedByMe ? Colors.redAccent : null,
                ),
              ),
              TextButton.icon(
                onPressed: onComments,
                icon: const Icon(Icons.mode_comment_outlined),
                label: Text('Yorumlar ${post.comments.length}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GeneralChatCard extends StatelessWidget {
  const _GeneralChatCard({
    required this.universityName,
    required this.onTap,
  });

  final String universityName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: OrtamColors.uni.withValues(alpha: 0.38)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                OrtamColors.uni.withValues(alpha: 0.12),
                OrtamColors.surface,
              ],
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: OrtamColors.uni.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.forum_rounded,
                  color: OrtamColors.uni,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kampüs Sohbeti',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$universityName öğrencileriyle konuş',
                      style: const TextStyle(
                        color: OrtamColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Text(
                'Katıl',
                style: TextStyle(
                  color: OrtamColors.uni,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.arrow_forward_rounded,
                color: OrtamColors.uni,
                size: 19,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CampusTile extends StatelessWidget {
  const _CampusTile({required this.group, required this.onTap});

  final CampusGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: OrtamColors.uni.withValues(alpha: 0.34)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              colors: [
                OrtamColors.uni.withValues(alpha: 0.10),
                OrtamColors.surface,
              ],
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: OrtamColors.uni.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: OrtamColors.uni.withValues(alpha: 0.42),
                  ),
                ),
                child: Icon(group.icon, color: OrtamColors.uni, size: 27),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      group.subtitle,
                      style: const TextStyle(
                        color: OrtamColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: OrtamColors.uni.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Aç',
                      style: TextStyle(
                        color: OrtamColors.uni,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(width: 3),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: OrtamColors.uni,
                      size: 13,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
