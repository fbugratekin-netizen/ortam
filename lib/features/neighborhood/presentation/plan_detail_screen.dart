import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/info_banner.dart';
import 'package:ortam_app/core/widgets/primary_action_button.dart';
import 'package:ortam_app/core/widgets/secondary_action_button.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/neighborhood/data/neighborhood_catalog_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:ortam_app/features/profile/data/content_report_service.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/university/data/local_campus_feed_store.dart';

class PlanDetailScreen extends StatefulWidget {
  const PlanDetailScreen({required this.planId, super.key});

  final String planId;

  @override
  State<PlanDetailScreen> createState() => _PlanDetailScreenState();
}

class _PlanDetailScreenState extends State<PlanDetailScreen> {
  PlanInfo? _plan;
  NeighborhoodInfo? _neighborhood;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final plan = await LocalPlanStore.findById(widget.planId);
    final neighborhood = plan == null
        ? null
        : await NeighborhoodCatalogStore.find(plan.neighborhoodId);
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _neighborhood = neighborhood;
      _isLoading = false;
    });
  }

  Future<void> _toggleJoin() async {
    final current = _plan;
    if (current == null || _isSaving) return;
    if (!current.joined &&
        current.bannedParticipantIds.contains('current_user')) {
      _message('Bu plana yeniden katılman plan sahibi tarafından engellendi.');
      return;
    }
    if (!current.joined && current.participants >= current.capacity) {
      _message('Bu planın kapasitesi dolu.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final joining = !current.joined;
      final profile = await LocalProfileStore.load();
      final profiles = [...current.participantProfiles];
      if (joining) {
        if (!profiles.any((item) => item.isCurrentUser)) {
          profiles.add(
            PlanParticipant(
              id: 'current_user',
              displayName: profile.displayName,
              isCurrentUser: true,
            ),
          );
        }
      } else {
        profiles.removeWhere((item) => item.isCurrentUser);
      }

      final updated = current.copyWith(
        joined: joining,
        participants: profiles.length,
        participantProfiles: profiles,
      );
      await LocalPlanStore.save(updated);
      if (joining) {
        await LocalChatStore.ensurePlanRoom(updated, forceMembership: true);
      } else {
        final room = await LocalChatStore.loadById('plan_${current.id}');
        if (room != null && room.isMember) {
          await LocalChatStore.leaveRoom(room.id);
        }
      }
      if (!mounted) return;
      setState(() {
        _plan = updated;
        _isSaving = false;
      });
      _message(updated.joined ? 'Plana katıldın.' : 'Plandan ayrıldın.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _message('Plan güncellenemedi. Tekrar dene.');
    }
  }

  Future<void> _requestJoin() async {
    final plan = _plan;
    if (plan == null || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      final profile = await LocalProfileStore.load();
      await LocalPlanStore.requestToJoin(
        planId: plan.id,
        userId: 'current_user',
        displayName: profile.displayName,
      );
      await _load();
      if (!mounted) return;
      _message('Katılım isteğin plan sahibine gönderildi.');
    } catch (error) {
      if (!mounted) return;
      _message(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _shareToCommunity() async {
    final plan = _plan;
    if (plan == null || _isSaving || !plan.createdByCurrentUser) return;
    setState(() => _isSaving = true);
    try {
      final profile = await LocalProfileStore.load();
      await LocalCampusFeedStore.sharePlanToOpenCommunity(
        authorId: 'current_user',
        authorName: profile.displayName,
        planId: plan.id,
        planTitle: plan.title,
      );
      final updated = await LocalPlanStore.markSharedToCommunity(plan.id);
      if (!mounted) return;
      setState(() {
        _plan = updated;
        _isSaving = false;
      });
      _message('Plan Açık Toplulukta paylaşıldı.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _message(error.toString().replaceFirst('Bad state: ', ''));
    }
  }

  Future<void> _openPlanChat() async {
    final plan = _plan;
    if (plan == null || !plan.joined) return;
    final room = await LocalChatStore.ensurePlanRoom(plan);
    if (mounted) await context.push('/chat/room/${room.id}');
  }

  Future<void> _moderateParticipant(
    PlanParticipant participant, {
    required bool ban,
  }) async {
    final plan = _plan;
    if (plan == null || !plan.createdByCurrentUser || _isSaving) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(ban ? 'Katılımcıyı yasakla?' : 'Katılımcıyı çıkar?'),
            content: Text(
              ban
                  ? '${participant.displayName} plandan çıkarılacak ve bu plana tekrar katılamayacak.'
                  : '${participant.displayName} bu plandan çıkarılacak.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor:
                      ban ? OrtamColors.danger : OrtamColors.neighborhood,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(ban ? 'Yasakla' : 'Plandan çıkar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    setState(() => _isSaving = true);
    try {
      final updated = await LocalPlanStore.removeParticipant(
        planId: plan.id,
        participantId: participant.id,
        banFromPlan: ban,
      );
      await LocalChatStore.ensurePlanRoom(updated);
      if (!mounted) return;
      setState(() {
        _plan = updated;
        _isSaving = false;
      });
      _message(
        ban
            ? '${participant.displayName} plandan çıkarıldı ve yasaklandı.'
            : '${participant.displayName} plandan çıkarıldı.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _message('Katılımcı işlemi tamamlanamadı.');
    }
  }

  Future<void> _respondToJoinRequest(
    PlanJoinRequest request, {
    required bool accept,
  }) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final updated = await LocalPlanStore.respondToJoinRequest(
        requestId: request.id,
        accept: accept,
      );
      if (!mounted) return;
      setState(() {
        _plan = updated;
        _isSaving = false;
      });
      _message(
        accept
            ? '${request.displayName} plana eklendi.'
            : '${request.displayName} kullanıcısının isteği reddedildi.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _message('Katılım isteği güncellenemedi.');
    }
  }

  Future<void> _showJoinRequests() async {
    final plan = _plan;
    if (plan == null || !plan.createdByCurrentUser) return;
    final requests = plan.joinRequests
        .where((request) => request.isPending)
        .toList(growable: false);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: OrtamColors.surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Katılım istekleri',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              if (requests.isEmpty)
                const Text(
                  'Bekleyen katılım isteği yok.',
                  style: TextStyle(color: OrtamColors.textSecondary),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 420),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: requests.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final request = requests[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor:
                              OrtamColors.neighborhood.withValues(alpha: 0.14),
                          child: Text(
                            request.displayName.isEmpty
                                ? '?'
                                : request.displayName
                                    .substring(0, 1)
                                    .toUpperCase(),
                          ),
                        ),
                        title: Text(
                          request.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                        subtitle: const Text('Planına katılmak istiyor'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton.filled(
                              tooltip: 'Onayla',
                              onPressed: () async {
                                Navigator.pop(sheetContext);
                                await _respondToJoinRequest(
                                  request,
                                  accept: true,
                                );
                              },
                              icon: const Icon(Icons.check_rounded),
                            ),
                            const SizedBox(width: 6),
                            IconButton.outlined(
                              tooltip: 'Reddet',
                              onPressed: () async {
                                Navigator.pop(sheetContext);
                                await _respondToJoinRequest(
                                  request,
                                  accept: false,
                                );
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showParticipants() async {
    final plan = _plan;
    if (plan == null) return;
    final participants = plan.participantProfiles;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: OrtamColors.surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Katılımcılar (${participants.length}/${plan.capacity})',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              if (participants.isEmpty)
                const Text(
                  'Henüz katılımcı yok.',
                  style: TextStyle(color: OrtamColors.textSecondary),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 420),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: participants.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final participant = participants[index];
                      final canModerate = plan.createdByCurrentUser &&
                          !participant.isHost &&
                          !participant.isCurrentUser;
                      final canOpenProfile = !participant.isCurrentUser;
                      void openProfile() {
                        if (!canOpenProfile) return;
                        Navigator.pop(sheetContext);
                        context.push(
                          '/user/${participant.id}?name=${Uri.encodeQueryComponent(participant.displayName)}',
                        );
                      }

                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: canOpenProfile ? openProfile : null,
                        leading: InkWell(
                          onTap: canOpenProfile ? openProfile : null,
                          customBorder: const CircleBorder(),
                          child: CircleAvatar(
                            backgroundColor: OrtamColors.neighborhood
                                .withValues(alpha: 0.14),
                            child: Text(
                              participant.displayName.isEmpty
                                  ? '?'
                                  : participant.displayName
                                      .substring(0, 1)
                                      .toUpperCase(),
                              style: const TextStyle(
                                color: OrtamColors.neighborhood,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        title: Text(
                          participant.isCurrentUser
                              ? '${participant.displayName} (Sen)'
                              : participant.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: participant.isHost
                            ? const Text('Plan sahibi')
                            : null,
                        trailing: canModerate
                            ? PopupMenuButton<String>(
                                tooltip: 'Katılımcı işlemleri',
                                onSelected: (value) async {
                                  Navigator.pop(sheetContext);
                                  await _moderateParticipant(
                                    participant,
                                    ban: value == 'ban',
                                  );
                                },
                                itemBuilder: (context) => const [
                                  PopupMenuItem(
                                    value: 'remove',
                                    child: Text('Plandan çıkar'),
                                  ),
                                  PopupMenuItem(
                                    value: 'ban',
                                    child: Text('Bu plandan yasakla'),
                                  ),
                                ],
                              )
                            : participant.isHost
                                ? const Icon(
                                    Icons.star_rounded,
                                    color: OrtamColors.warning,
                                  )
                                : null,
                      );
                    },
                  ),
                ),
              if (plan.bannedParticipantIds.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '${plan.bannedParticipantIds.length} kişi bu plana tekrar katılmaktan yasaklandı.',
                  style: const TextStyle(
                    color: OrtamColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deletePlan() async {
    final plan = _plan;
    if (plan == null || !plan.createdByCurrentUser || _isSaving) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Planı sil?'),
            content: const Text(
              'Plan, katılımcı listesi, Açık Topluluk paylaşımı ve plan sohbeti kaldırılacak. Bu işlem geri alınamaz.',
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
                child: const Text('Planı sil'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    setState(() => _isSaving = true);
    await LocalCampusFeedStore.deletePostsForPlan(plan.id);
    await LocalPlanStore.delete(plan.id);
    await LocalChatStore.deleteRoomsForSource(
      kind: ChatRoomKind.plan,
      sourceId: plan.id,
    );
    if (mounted) context.pop(true);
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _reportPlan() async {
    final plan = _plan;
    if (plan == null) return;
    final details = TextEditingController();
    var reason = 'Güvenlik';
    final submitted = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Planı bildir'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: reason,
                    items: const [
                      'Güvenlik',
                      'Taciz',
                      'Spam',
                      'Yanıltıcı içerik',
                    ]
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setDialogState(
                      () => reason = value ?? reason,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: details,
                    maxLength: 1000,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Açıklama (isteğe bağlı)',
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
      details.dispose();
      return;
    }
    try {
      await ContentReportService.submit(
        targetType: 'plan',
        targetId: plan.id,
        reason: reason,
        details: details.text,
      );
      if (mounted) _message('Plan inceleme için bildirildi.');
    } catch (_) {
      if (mounted) _message('Bildirim gönderilemedi.');
    } finally {
      details.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final plan = _plan;
    if (plan == null) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text('Plan detayı'),
        ),
        body: const Center(child: Text('Bu plan bulunamadı veya silinmiş.')),
      );
    }

    final neighborhood = _neighborhood ??
        const NeighborhoodInfo(
          id: 'unknown',
          name: 'Semt',
          status: '',
          description: '',
          color: OrtamColors.neighborhood,
          icon: Icons.location_on_outlined,
        );
    final pendingRequests =
        plan.joinRequests.where((item) => item.isPending).length;
    final myRequest = plan.requestForUser('current_user');

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Plan detayı'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'report') {
                _reportPlan();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'report', child: Text('Planı bildir')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: OrtamColors.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: neighborhood.color.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(label: Text(plan.category)),
                      Chip(
                        avatar: Icon(
                          plan.isPublic
                              ? Icons.public_rounded
                              : Icons.lock_outline_rounded,
                          size: 16,
                        ),
                        label: Text(plan.isPublic ? 'Herkese açık' : 'Özel'),
                      ),
                      if (plan.isSharedToCommunity)
                        const Chip(label: Text('Açık Toplulukta')),
                      if (plan.createdByCurrentUser)
                        const Chip(label: Text('Senin planın')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    plan.title,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 18),
                  _DetailRow(
                    icon: Icons.schedule_rounded,
                    title: 'Zaman',
                    value: plan.time,
                  ),
                  const SizedBox(height: 12),
                  _DetailRow(
                    icon: Icons.location_on_outlined,
                    title: 'Mekân',
                    value: plan.venue,
                  ),
                  const SizedBox(height: 12),
                  _DetailRow(
                    icon: Icons.person_outline_rounded,
                    title: 'Plan sahibi',
                    value: plan.host,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Material(
              color: OrtamColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: OrtamColors.border),
              ),
              child: ListTile(
                onTap: _showParticipants,
                leading: const Icon(
                  Icons.groups_rounded,
                  color: OrtamColors.neighborhood,
                ),
                title: const Text(
                  'Katılımcılar',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                subtitle: Text(
                  '${plan.participantProfiles.length}/${plan.capacity} kişi • Listeyi görmek için dokun',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            if (plan.createdByCurrentUser) ...[
              const SizedBox(height: 10),
              Material(
                color: OrtamColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: pendingRequests > 0
                        ? OrtamColors.warning
                        : OrtamColors.border,
                  ),
                ),
                child: ListTile(
                  onTap: _showJoinRequests,
                  leading: const Icon(
                    Icons.person_add_alt_1_rounded,
                    color: OrtamColors.warning,
                  ),
                  title: const Text(
                    'Katılım istekleri',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  subtitle: Text(
                    pendingRequests == 0
                        ? 'Bekleyen istek yok'
                        : '$pendingRequests istek yanıtını bekliyor',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
              ),
            ],
            const SizedBox(height: 14),
            const InfoBanner(
              message:
                  'Kesin buluşma noktası yalnızca plana katılan kişilerle paylaşılır.',
              color: OrtamColors.neighborhood,
            ),
            const SizedBox(height: 18),
            if (!plan.joined) ...[
              if (!plan.isPublic)
                const InfoBanner(
                  message:
                      'Bu özel plana yalnızca plan sahibinin davetiyle katılabilirsin.',
                  color: OrtamColors.warning,
                )
              else if (plan.isSharedToCommunity)
                PrimaryActionButton(
                  label: myRequest?.isPending == true
                      ? 'Katılım isteği gönderildi'
                      : 'Plana istek gönder',
                  icon: myRequest?.isPending == true
                      ? Icons.schedule_send_rounded
                      : Icons.person_add_alt_1_rounded,
                  onPressed: _isSaving || myRequest?.isPending == true
                      ? null
                      : _requestJoin,
                )
              else
                PrimaryActionButton(
                  label: _isSaving ? 'Güncelleniyor...' : 'Plana katıl',
                  icon: Icons.group_add_rounded,
                  onPressed: _isSaving ? null : _toggleJoin,
                ),
            ] else ...[
              PrimaryActionButton(
                label: 'Plan sohbetini aç',
                icon: Icons.chat_bubble_outline_rounded,
                backgroundColor: OrtamColors.whiteAction,
                onPressed: _isSaving ? null : _openPlanChat,
              ),
              if (plan.createdByCurrentUser &&
                  plan.isPublic &&
                  !plan.isSharedToCommunity) ...[
                const SizedBox(height: 10),
                SecondaryActionButton(
                  label: 'Açık Toplulukta paylaş',
                  icon: Icons.public_rounded,
                  color: OrtamColors.brand,
                  onPressed: _isSaving ? null : _shareToCommunity,
                ),
              ],
              if (plan.isSharedToCommunity) ...[
                const SizedBox(height: 10),
                SecondaryActionButton(
                  label: 'Açık Topluluğu aç',
                  icon: Icons.public_rounded,
                  color: OrtamColors.brand,
                  onPressed: () => context.push(AppRoutes.openCommunity),
                ),
              ],
              const SizedBox(height: 10),
              if (plan.createdByCurrentUser)
                SecondaryActionButton(
                  label: 'Planı sil',
                  icon: Icons.delete_forever_rounded,
                  color: OrtamColors.danger,
                  onPressed: _isSaving ? null : _deletePlan,
                )
              else
                SecondaryActionButton(
                  label: 'Plandan ayrıl',
                  icon: Icons.logout_rounded,
                  color: OrtamColors.danger,
                  onPressed: _isSaving ? null : _toggleJoin,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: OrtamColors.neighborhood, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: OrtamColors.textMuted,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 2),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ],
    );
  }
}
