import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/widgets/empty_state.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/profile/data/content_report_service.dart';
import 'package:ortam_app/features/university/data/local_campus_feed_store.dart';
import 'package:ortam_app/features/university/data/live_campus_feed_store.dart';
import 'package:ortam_app/features/university/domain/campus_post.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OpenCommunityScreen extends StatefulWidget {
  const OpenCommunityScreen({super.key});

  @override
  State<OpenCommunityScreen> createState() => _OpenCommunityScreenState();
}

class _OpenCommunityScreenState extends State<OpenCommunityScreen> {
  final _controller = TextEditingController();
  List<CampusPost> _posts = const [];
  Map<String, PlanInfo> _plans = const {};
  bool _isLoading = true;
  String? _loadError;
  bool _isSending = false;
  StreamSubscription<void>? _feedSubscription;
  StreamSubscription<int>? _planSubscription;
  RealtimeChannel? _liveChannel;

  @override
  void initState() {
    super.initState();
    _feedSubscription = LocalCampusFeedStore.changes.listen((_) => _load());
    _planSubscription = LocalPlanStore.changes.listen((_) => _load());
    _load();
    _watchLive();
  }

  Future<void> _watchLive() async {
    if (await BackendMode.isLive() && mounted) {
      _liveChannel = LiveCampusFeedStore.watch(
        openCommunity: true,
        onChange: _load,
      );
    }
  }

  @override
  void dispose() {
    _feedSubscription?.cancel();
    _planSubscription?.cancel();
    final channel = _liveChannel;
    if (channel != null) {
      BackendMode.client.removeChannel(channel);
    }
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final posts = await LocalCampusFeedStore.loadOpenCommunity();
      final plans = await LocalPlanStore.loadAll();
      if (!mounted) return;
      setState(() {
        _posts = posts;
        _plans = {for (final plan in plans) plan.id: plan};
        _isLoading = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Topluluk akışı yüklenemedi.';
      });
    }
  }

  Future<void> _publish() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isSending) return;
    setState(() => _isSending = true);
    try {
      final profile = await LocalProfileStore.load();
      await LocalCampusFeedStore.createOpenCommunityPost(
        authorId: 'current_user',
        authorName: profile.displayName,
        body: text,
      );
      if (!mounted) return;
      _controller.clear();
      setState(() => _isSending = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gönderi yayınlanamadı.')),
      );
    }
  }

  Future<void> _deletePost(CampusPost post) async {
    if (!post.mine) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Gönderi silinsin mi?'),
            content: const Text(
              'Gönderi, yorumları ve beğenileriyle birlikte tamamen kaldırılacak.',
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
                child: const Text('Sil'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;
    await LocalCampusFeedStore.deletePost(post.id);
  }

  Future<void> _reportPost(CampusPost post) async {
    try {
      await ContentReportService.submit(
        targetType: 'open_community_post',
        targetId: post.id,
        reason: 'Uygunsuz içerik',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gönderi inceleme için bildirildi.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bildirim gönderilemedi.')),
        );
      }
    }
  }

  Future<void> _requestPlan(PlanInfo plan) async {
    try {
      final profile = await LocalProfileStore.load();
      await LocalPlanStore.requestToJoin(
        planId: plan.id,
        userId: 'current_user',
        displayName: profile.displayName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Katılım isteğin plan sahibine gönderildi. Onaylandığında bildirim alacaksın.',
          ),
        ),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: OrtamColors.background,
        title: const Text('Açık Topluluk'),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: EmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Bağlantı kurulamadı',
                      message: _loadError!,
                      actionLabel: 'Tekrar dene',
                      onAction: _load,
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              OrtamColors.brand.withValues(alpha: 0.14),
                              OrtamColors.duo.withValues(alpha: 0.08),
                              OrtamColors.surface,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: OrtamColors.brand.withValues(alpha: 0.42),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.public_rounded,
                              color: OrtamColors.brand,
                              size: 36,
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Türkiye genelinden herkesin katıldığı açık akış. Kişisel bilgi, telefon veya kesin buluşma konumu paylaşma.',
                                style: TextStyle(
                                  color: OrtamColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: OrtamColors.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: OrtamColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Topluluğa yaz',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _controller,
                              enabled: !_isSending,
                              minLines: 3,
                              maxLines: 6,
                              maxLength: 300,
                              style: const TextStyle(
                                color: OrtamColors.textPrimary,
                                height: 1.4,
                              ),
                              decoration: const InputDecoration(
                                hintText:
                                    'Türkiye genelindeki ORTAM’a ne söylemek istiyorsun?',
                                filled: true,
                                fillColor: OrtamColors.surfaceRaised,
                                alignLabelWithHint: true,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _isSending ? null : _publish,
                                icon: const Icon(
                                  Icons.send_rounded,
                                  color: Colors.black,
                                ),
                                label: Text(
                                  _isSending ? 'Yayınlanıyor...' : 'Yayınla',
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: Colors.black,
                                  minimumSize: const Size.fromHeight(48),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_posts.isEmpty)
                        const EmptyState(
                          icon: Icons.public_off_outlined,
                          title: 'Açık topluluk henüz sessiz',
                          message: 'İlk gönderiyi yayınlayarak sohbeti başlat.',
                        )
                      else
                        for (final post in _posts) ...[
                          _OpenCommunityPostCard(
                            post: post,
                            plan: post.sharedPlanId == null
                                ? null
                                : _plans[post.sharedPlanId],
                            onLike: () =>
                                LocalCampusFeedStore.toggleLike(post.id),
                            onComments: () => context.push(
                              '/campus-post/${post.id}/comments',
                            ),
                            onDelete:
                                post.mine ? () => _deletePost(post) : null,
                            onReport:
                                post.mine ? null : () => _reportPost(post),
                            onOpenProfile: () => context.push(
                              '/user/${post.authorId}?name=${Uri.encodeQueryComponent(post.authorName)}',
                            ),
                            onOpenPlan: post.sharedPlanId == null
                                ? null
                                : () =>
                                    context.push('/plan/${post.sharedPlanId}'),
                            onRequestPlan: post.sharedPlanId == null ||
                                    _plans[post.sharedPlanId] == null
                                ? null
                                : () =>
                                    _requestPlan(_plans[post.sharedPlanId]!),
                          ),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
      ),
    );
  }
}

class _OpenCommunityPostCard extends StatelessWidget {
  const _OpenCommunityPostCard({
    required this.post,
    required this.plan,
    required this.onLike,
    required this.onComments,
    required this.onDelete,
    required this.onReport,
    required this.onOpenProfile,
    required this.onOpenPlan,
    required this.onRequestPlan,
  });

  final CampusPost post;
  final PlanInfo? plan;
  final VoidCallback onLike;
  final VoidCallback onComments;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;
  final VoidCallback onOpenProfile;
  final VoidCallback? onOpenPlan;
  final VoidCallback? onRequestPlan;

  @override
  Widget build(BuildContext context) {
    final currentRequest = plan?.requestForUser('current_user');
    final requestPending = currentRequest?.isPending ?? false;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OrtamColors.surface,
        borderRadius: BorderRadius.circular(22),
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
                  backgroundColor: OrtamColors.brand.withValues(alpha: 0.14),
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
              if (onDelete != null || onReport != null)
                PopupMenuButton<String>(
                  tooltip: 'Gönderi işlemleri',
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
          Text(post.body, style: const TextStyle(height: 1.45)),
          if (plan != null) ...[
            const SizedBox(height: 12),
            Material(
              color: OrtamColors.neighborhood.withValues(alpha: 0.08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: OrtamColors.neighborhood.withValues(alpha: 0.42),
                ),
              ),
              child: InkWell(
                onTap: onOpenPlan,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.event_available_rounded,
                            color: OrtamColors.neighborhood,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              plan!.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Chip(
                            label:
                                Text(plan!.isPublic ? 'Herkese açık' : 'Özel'),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${plan!.time} • ${plan!.venue} • ${plan!.participants}/${plan!.capacity} kişi',
                        style: const TextStyle(
                          color: OrtamColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (plan!.createdByCurrentUser)
                        const Text(
                          'Bu senin planın.',
                          style: TextStyle(
                            color: OrtamColors.brand,
                            fontWeight: FontWeight.w900,
                          ),
                        )
                      else if (plan!.joined)
                        const Text(
                          'Bu plana katıldın.',
                          style: TextStyle(
                            color: OrtamColors.brand,
                            fontWeight: FontWeight.w900,
                          ),
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: requestPending ? null : onRequestPlan,
                            icon: Icon(
                              requestPending
                                  ? Icons.schedule_rounded
                                  : Icons.send_rounded,
                            ),
                            label: Text(
                              requestPending
                                  ? 'Katılım isteği gönderildi'
                                  : 'Plana istek gönder',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton.icon(
                onPressed: onLike,
                icon: Icon(
                  post.likedByMe
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: post.likedByMe
                      ? Colors.redAccent
                      : OrtamColors.textSecondary,
                ),
                label: Text('${post.likeCount}'),
                style: TextButton.styleFrom(
                  foregroundColor: post.likedByMe
                      ? Colors.redAccent
                      : OrtamColors.textSecondary,
                ),
              ),
              TextButton.icon(
                onPressed: onComments,
                icon: const Icon(Icons.mode_comment_outlined),
                label: Text('Yorumlar ${post.comments.length}'),
                style: TextButton.styleFrom(
                  foregroundColor: OrtamColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
