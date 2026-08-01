import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/widgets/empty_state.dart';
import 'package:ortam_app/features/calls/domain/call_models.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/chat/data/offline_message_queue.dart';
import 'package:ortam_app/features/chat/data/live_chat_store.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:ortam_app/features/profile/data/local_blocked_users_store.dart';
import 'package:ortam_app/features/profile/data/content_report_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({required this.roomId, super.key});

  final String roomId;

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  ChatRoomRecord? _room;
  bool _isLoading = true;
  bool _isBusy = false;
  StreamSubscription<int>? _chatSubscription;
  RealtimeChannel? _liveChannel;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _chatSubscription = LocalChatStore.changes.listen((_) => _load());
    _load();
    _watchLive();
  }

  Future<void> _watchLive() async {
    if (await BackendMode.isLive() && mounted) {
      _liveChannel = LiveChatStore.watch(_load);
    }
  }

  @override
  void dispose() {
    _chatSubscription?.cancel();
    final channel = _liveChannel;
    if (channel != null) {
      BackendMode.client.removeChannel(channel);
    }
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    try {
      var room = await LocalChatStore.loadById(widget.roomId);
      if (room != null && room.isMember) {
        final roomId = room.id;
        for (final message in room.messages) {
          if (!message.mine &&
              !message.deletedForEveryone &&
              message.deliveryStatus != MessageDeliveryStatus.read) {
            room = await LocalChatStore.updateMessageDelivery(
              roomId,
              message.id,
              status: MessageDeliveryStatus.read,
            );
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _room = room;
        _isLoading = false;
      });
      _scrollToBottom();
    } finally {
      _isRefreshing = false;
    }
  }

  Future<void> _send() async {
    final room = _room;
    final text = _messageController.text.trim();
    if (room == null || text.isEmpty || _isBusy) return;
    if (!room.canSend) {
      _message('Bu odada olmadığın için mesaj gönderemezsin.');
      return;
    }

    final now = DateTime.now();
    final clientMessageId = const Uuid().v4();
    final message = ChatMessage(
      id: clientMessageId,
      clientMessageId: clientMessageId,
      senderId: 'current_user',
      senderName: 'Sen',
      body: text,
      time: TimeOfDay.fromDateTime(now).format(context),
      mine: true,
      sentAtEpoch: now.millisecondsSinceEpoch,
      deliveryStatus: MessageDeliveryStatus.sent,
    );

    setState(() => _isBusy = true);
    try {
      final updated = await LocalChatStore.appendMessage(
        room.id,
        message,
        fallbackRoom: room,
      );
      if (!mounted) return;
      setState(() {
        _room = updated;
        _messageController.clear();
        _isBusy = false;
      });
      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _message('Mesaj gönderilemedi. Tekrar dene.');
    }
  }

  Future<void> _reportMessage(ChatMessage message) async {
    if (message.mine || message.reported || message.deletedForEveryone) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Mesajı bildir?'),
            content: const Text(
              'Mesaj ve gerekli sınırlı sohbet bağlamı güvenlik incelemesine gönderilecek.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Bildir'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    final updated = await LocalChatStore.reportMessage(
      widget.roomId,
      message.id,
    );
    if (!mounted) return;
    setState(() => _room = updated);
    _message('Mesaj güvenlik incelemesi için bildirildi.');
  }

  Future<void> _retryMessage(ChatMessage message) async {
    await OfflineMessageQueue.retry(message.clientMessageId ?? message.id);
    await _load();
    if (mounted) _message('Mesaj yeniden gönderilmeye çalışıldı.');
  }

  Future<void> _removePendingMessage(ChatMessage message) async {
    await OfflineMessageQueue.remove(message.clientMessageId ?? message.id);
    await _load();
  }

  Future<void> _deleteMessageForSelf(ChatMessage message) async {
    final updated = await LocalChatStore.deleteMessageForSelf(
      widget.roomId,
      message.id,
    );
    if (!mounted) return;
    setState(() => _room = updated);
  }

  Future<void> _deleteMessageForEveryone(ChatMessage message) async {
    if (!message.mine || message.deletedForEveryone) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Mesaj herkesten silinsin mi?'),
            content: const Text(
              'Mesaj sohbetten tamamen kaldırılacak.',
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
                child: const Text('Herkesten sil'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    final updated = await LocalChatStore.deleteMessageForEveryone(
      widget.roomId,
      message.id,
    );
    if (!mounted) return;
    setState(() => _room = updated);
  }

  Future<void> _reportChat() async {
    try {
      await ContentReportService.submit(
        targetType: 'conversation',
        targetId: widget.roomId,
        reason: 'Güvenlik',
      );
      if (mounted) _message('Sohbet güvenlik incelemesi için bildirildi.');
    } catch (_) {
      if (mounted) _message('Sohbet bildirilemedi.');
    }
  }

  Future<void> _leaveRoom() async {
    final room = _room;
    if (room == null || !room.isMember || _isBusy) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Odadan ayrıl?'),
            content: const Text(
              'Geçmiş salt okunur kalır. Yeniden bağlanana kadar mesaj gönderemezsin ve çevrimiçi bilgin paylaşılmaz.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Odadan ayrıl'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    setState(() => _isBusy = true);
    try {
      final updated = await LocalChatStore.leaveRoom(room.id);
      if (!mounted) return;
      setState(() {
        _room = updated;
        _isBusy = false;
      });
      _message('Odadan ayrıldın. Çevrimiçi durumun artık paylaşılmıyor.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _message('Odadan ayrılamadın. Tekrar dene.');
    }
  }

  Future<void> _rejoinRoom() async {
    final room = _room;
    if (room == null || room.isMember || _isBusy) return;
    if (room.kind == ChatRoomKind.plan) {
      final plan = await LocalPlanStore.findById(room.sourceId);
      if (!mounted) return;
      if (plan == null) {
        _message('Bu plan artık mevcut değil.');
        return;
      }
      if (!plan.joined) {
        _message('Önce plan detayından plana yeniden katılmalısın.');
        await context.push('/plan/${plan.id}');
        await _load();
        return;
      }
    }

    setState(() => _isBusy = true);
    try {
      final updated = await LocalChatStore.rejoinRoom(room.id);
      if (!mounted) return;
      setState(() {
        _room = updated;
        _isBusy = false;
      });
      _message('Odaya yeniden bağlandın.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _message('Odaya yeniden bağlanılamadı.');
    }
  }

  Future<void> _deleteChat() async {
    final room = _room;
    if (room == null || _isBusy) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Sohbeti sil?'),
            content: const Text(
              'Sohbet yalnızca senin listenden kaldırılacak. Bu işlem geri alınamaz.',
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
                child: const Text('Sohbeti sil'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;

    setState(() => _isBusy = true);
    await LocalChatStore.deleteRoom(room.id);
    if (mounted) context.pop(true);
  }

  Future<void> _archiveChat() async {
    final room = _room;
    if (room == null || room.kind == ChatRoomKind.system || _isBusy) return;
    setState(() => _isBusy = true);
    try {
      await LocalChatStore.archiveRoom(room.id);
      if (!mounted) return;
      context.pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _message('Sohbet arşivlenemedi.');
    }
  }

  Future<void> _blockUser() async {
    final room = _room;
    if (room == null || room.kind != ChatRoomKind.single || _isBusy) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Kullanıcıyı engelle?'),
            content: Text(
              '${room.title} ile tekrar eşleşmezsin ve sohbet listenden kaldırılır.',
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

    setState(() => _isBusy = true);
    await LocalBlockedUsersStore.block(
      id: room.sourceId,
      displayName: room.title,
    );
    await LocalChatStore.deleteRoom(room.id);
    if (!mounted) return;
    context.pop(true);
  }

  Future<void> _moderatePlanParticipant(
    PlanInfo plan,
    PlanParticipant participant, {
    required bool ban,
  }) async {
    if (!plan.createdByCurrentUser || _isBusy) return;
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

    setState(() => _isBusy = true);
    try {
      final updatedPlan = await LocalPlanStore.removeParticipant(
        planId: plan.id,
        participantId: participant.id,
        banFromPlan: ban,
      );
      final updatedRoom = await LocalChatStore.ensurePlanRoom(updatedPlan);
      if (!mounted) return;
      setState(() {
        _room = updatedRoom;
        _isBusy = false;
      });
      _message(
        ban
            ? '${participant.displayName} plandan çıkarıldı ve yasaklandı.'
            : '${participant.displayName} plandan çıkarıldı.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _message('Katılımcı işlemi tamamlanamadı.');
    }
  }

  Future<void> _showParticipants() async {
    final room = _room;
    if (room == null) return;

    PlanInfo? plan;
    if (room.kind == ChatRoomKind.plan) {
      plan = await LocalPlanStore.findById(room.sourceId);
    }
    if (!mounted) return;

    final planParticipants = plan?.participantProfiles;
    final names = planParticipants == null
        ? room.participantNames
        : planParticipants
            .map((item) => item.isCurrentUser ? 'Sen' : item.displayName)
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
              Text(
                'Katılımcılar (${names.length})',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              if (names.isEmpty)
                const Text(
                  'Katılımcı bilgisi bulunmuyor.',
                  style: TextStyle(color: OrtamColors.textSecondary),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 420),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: names.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final name = names[index];
                      final participant = planParticipants != null &&
                              index < planParticipants.length
                          ? planParticipants[index]
                          : null;
                      final canModerate = plan != null &&
                          plan.createdByCurrentUser &&
                          participant != null &&
                          !participant.isHost &&
                          !participant.isCurrentUser;
                      final isCurrentUser =
                          participant?.isCurrentUser == true || name == 'Sen';
                      final profileId = participant?.id ??
                          (index < room.participantIds.length
                              ? room.participantIds[index]
                              : '');
                      final canOpenProfile =
                          !isCurrentUser && profileId.isNotEmpty;
                      Widget? trailing;
                      if (canModerate) {
                        final currentPlan = plan;
                        final currentParticipant = participant;
                        trailing = PopupMenuButton<String>(
                          tooltip: 'Katılımcı işlemleri',
                          onSelected: (value) async {
                            Navigator.pop(sheetContext);
                            await _moderatePlanParticipant(
                              currentPlan,
                              currentParticipant,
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
                        );
                      } else if (participant?.isHost == true) {
                        trailing = const Icon(
                          Icons.star_rounded,
                          color: OrtamColors.warning,
                        );
                      } else if (!isCurrentUser) {
                        trailing = const Icon(
                          Icons.chevron_right_rounded,
                          color: OrtamColors.textMuted,
                        );
                      }
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: !canOpenProfile
                            ? null
                            : () {
                                Navigator.pop(sheetContext);
                                _openProfile(profileId, name);
                              },
                        leading: _Avatar(
                          name: name,
                          color: room.color,
                          onTap: !canOpenProfile
                              ? null
                              : () {
                                  Navigator.pop(sheetContext);
                                  _openProfile(profileId, name);
                                },
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: participant?.isHost == true
                            ? const Text('Plan sahibi')
                            : null,
                        trailing: trailing,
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

  Future<void> _handleMenu(String value) async {
    switch (value) {
      case 'report':
        await _reportChat();
        return;
      case 'block':
        await _blockUser();
        return;
      case 'leave':
        await _leaveRoom();
        return;
      case 'rejoin':
        await _rejoinRoom();
        return;
      case 'archive':
        await _archiveChat();
        return;
      case 'delete':
        await _deleteChat();
        return;
    }
  }

  void _openProfile(String userId, String name) {
    context.push(
      '/user/$userId?name=${Uri.encodeQueryComponent(name)}',
    );
  }

  void _startCall(OrtamCallType type) {
    final room = _room;
    if (room == null || !room.isMember || room.kind != ChatRoomKind.single) {
      _message('Arama yalnız aktif birebir sohbetlerde kullanılabilir.');
      return;
    }
    final encodedName = Uri.encodeQueryComponent(room.title);
    context.push(
      '/call/${room.id}?type=${type.name}&name=$encodedName',
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.minScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final room = _room;
    if (room == null) {
      return Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const SafeArea(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: EmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'Sohbet bulunamadı',
              message: 'Bu sohbet silinmiş veya henüz oluşturulmamış olabilir.',
            ),
          ),
        ),
      );
    }

    final visibleMessages = room.visibleMessages;
    final isSingle = room.kind == ChatRoomKind.single;
    final isSystem = room.kind == ChatRoomKind.system;

    return Scaffold(
      backgroundColor: OrtamColors.background,
      appBar: AppBar(
        backgroundColor: OrtamColors.surface,
        titleSpacing: 0,
        title: InkWell(
          onTap: isSystem
              ? null
              : isSingle
                  ? () => _openProfile(room.sourceId, room.title)
                  : _showParticipants,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                _Avatar(
                  name: room.title,
                  color: room.color,
                  radius: 19,
                  onTap: isSystem
                      ? null
                      : isSingle
                          ? () => _openProfile(room.sourceId, room.title)
                          : _showParticipants,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        isSystem
                            ? 'Resmî ORTAM bilgilendirmesi'
                            : room.isMember
                                ? isSingle
                                    ? 'Aktif'
                                    : 'Katılımcıları görmek için dokun'
                                : 'Odadan ayrıldın • çevrimiçi durumun gizli',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: room.isMember || isSystem
                              ? room.color
                              : OrtamColors.danger,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (isSingle && !isSystem && room.isMember)
            IconButton(
              tooltip: 'Sesli arama',
              onPressed: () => _startCall(OrtamCallType.audio),
              icon: const Icon(Icons.call_outlined),
            ),
          if (isSingle && !isSystem && room.isMember)
            IconButton(
              tooltip: 'Görüntülü arama',
              onPressed: () => _startCall(OrtamCallType.video),
              icon: const Icon(Icons.videocam_outlined),
            ),
          PopupMenuButton<String>(
            onSelected: _handleMenu,
            itemBuilder: (context) => [
              if (!isSystem)
                const PopupMenuItem(
                  value: 'report',
                  child: Text('Sohbeti bildir'),
                ),
              if (isSingle && !isSystem)
                const PopupMenuItem(
                  value: 'block',
                  child: Text('Kullanıcıyı engelle'),
                ),
              if (room.isMember && !isSystem)
                const PopupMenuItem(
                  value: 'leave',
                  child: Text('Odadan ayrıl'),
                ),
              if (!room.isMember && !isSystem)
                const PopupMenuItem(
                  value: 'rejoin',
                  child: Text('Odaya yeniden bağlan'),
                ),
              if (!isSystem)
                const PopupMenuItem(
                  value: 'archive',
                  child: Text('Sohbeti arşivle'),
                ),
              if (!isSystem)
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Sohbeti sil'),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            if (!room.isMember && !isSystem)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                color: OrtamColors.danger.withValues(alpha: 0.10),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline_rounded, color: OrtamColors.danger),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Bu odada olmadığın için mesaj gönderemezsin. Geçmiş salt okunur gösteriliyor.',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            if (!isSystem)
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: _ChatRulesNotice(),
              ),
            Expanded(
              child: visibleMessages.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: EmptyState(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: 'Henüz mesaj yok',
                          message: 'İlk mesajı göndererek sohbeti başlat.',
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                      itemCount: visibleMessages.length,
                      itemBuilder: (context, index) {
                        final message =
                            visibleMessages[visibleMessages.length - 1 - index];
                        return _MessageBubble(
                          message: message,
                          color: room.color,
                          onReport: () => _reportMessage(message),
                          onDeleteForSelf: () => _deleteMessageForSelf(message),
                          onDeleteForEveryone: () =>
                              _deleteMessageForEveryone(message),
                          onRetry: () => _retryMessage(message),
                          onRemovePending: () => _removePendingMessage(message),
                          onOpenProfile: message.mine || isSystem
                              ? null
                              : () => _openProfile(
                                    message.senderId,
                                    message.senderName,
                                  ),
                        );
                      },
                    ),
            ),
            if (room.canSend)
              _Composer(
                controller: _messageController,
                color: room.color,
                isBusy: _isBusy,
                onSend: _send,
              )
            else if (!isSystem)
              _LeftRoomActions(
                isBusy: _isBusy,
                onRejoin: _rejoinRoom,
                onDelete: _deleteChat,
              )
            else
              const _SystemRoomFooter(),
          ],
        ),
      ),
    );
  }
}

class _ChatRulesNotice extends StatefulWidget {
  const _ChatRulesNotice();

  @override
  State<_ChatRulesNotice> createState() => _ChatRulesNoticeState();
}

class _ChatRulesNoticeState extends State<_ChatRulesNotice> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Genel sohbet kuralları',
      button: true,
      expanded: _expanded,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: OrtamColors.surface.withValues(alpha: 0.48),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.shield_outlined,
                    size: 18,
                    color: OrtamColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Expanded(
                          child: Text(
                            'Genel sohbet kuralları',
                            style: TextStyle(
                              color: OrtamColors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Icon(
                          _expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: OrtamColors.textSecondary,
                        ),
                      ]),
                      AnimatedCrossFade(
                        duration: const Duration(milliseconds: 180),
                        crossFadeState: _expanded
                            ? CrossFadeState.showFirst
                            : CrossFadeState.showSecond,
                        firstChild: const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            'Saygılı ol, özel bilgilerini koru. Taciz, tehdit, spam ve para isteme yasaktır. Şüpheli mesajları üç noktadan bildirebilirsin.',
                            style: TextStyle(
                              color: OrtamColors.textSecondary,
                              fontSize: 11,
                              height: 1.35,
                            ),
                          ),
                        ),
                        secondChild: const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.color,
    required this.isBusy,
    required this.onSend,
  });

  final TextEditingController controller;
  final Color color;
  final bool isBusy;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        10,
        12,
        MediaQuery.paddingOf(context).bottom + 8,
      ),
      decoration: const BoxDecoration(
        color: OrtamColors.surface,
        border: Border(top: BorderSide(color: OrtamColors.borderSoft)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              enabled: !isBusy,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => onSend(),
              decoration: const InputDecoration(
                hintText: 'Mesaj yaz',
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: isBusy ? null : onSend,
            icon: const Icon(Icons.send_rounded),
            style: IconButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}

class _LeftRoomActions extends StatelessWidget {
  const _LeftRoomActions({
    required this.isBusy,
    required this.onRejoin,
    required this.onDelete,
  });

  final bool isBusy;
  final VoidCallback onRejoin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.paddingOf(context).bottom + 12,
      ),
      decoration: const BoxDecoration(
        color: OrtamColors.surface,
        border: Border(top: BorderSide(color: OrtamColors.borderSoft)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton.icon(
            onPressed: isBusy ? null : onRejoin,
            icon: const Icon(Icons.login_rounded),
            label: const Text('Odaya yeniden bağlan'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: isBusy ? null : onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Sohbeti sil'),
            style: OutlinedButton.styleFrom(
              foregroundColor: OrtamColors.danger,
              side: const BorderSide(color: OrtamColors.danger),
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ],
      ),
    );
  }
}

class _SystemRoomFooter extends StatelessWidget {
  const _SystemRoomFooter();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        16,
        13,
        16,
        MediaQuery.paddingOf(context).bottom + 13,
      ),
      decoration: const BoxDecoration(
        color: OrtamColors.surface,
        border: Border(top: BorderSide(color: OrtamColors.borderSoft)),
      ),
      child: const Text(
        'Bu resmî bilgilendirme sohbetine mesaj gönderilemez.',
        textAlign: TextAlign.center,
        style: TextStyle(color: OrtamColors.textSecondary),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.color,
    required this.onReport,
    required this.onDeleteForSelf,
    required this.onDeleteForEveryone,
    required this.onRetry,
    required this.onRemovePending,
    required this.onOpenProfile,
  });

  final ChatMessage message;
  final Color color;
  final VoidCallback onReport;
  final VoidCallback onDeleteForSelf;
  final VoidCallback onDeleteForEveryone;
  final VoidCallback onRetry;
  final VoidCallback onRemovePending;
  final VoidCallback? onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 300),
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.fromLTRB(12, 9, 9, 7),
      decoration: BoxDecoration(
        color: message.mine
            ? color.withValues(alpha: 0.18)
            : OrtamColors.surfaceRaised,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(17),
          topRight: const Radius.circular(17),
          bottomLeft: Radius.circular(message.mine ? 17 : 4),
          bottomRight: Radius.circular(message.mine ? 4 : 17),
        ),
        border: Border.all(
          color:
              message.mine ? color.withValues(alpha: 0.35) : OrtamColors.border,
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 23),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!message.mine) ...[
                  Text(
                    message.senderName,
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  message.visibleBody,
                  style: const TextStyle(height: 1.3),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        message.time,
                        style: const TextStyle(
                          color: OrtamColors.textMuted,
                          fontSize: 9,
                        ),
                      ),
                      if (message.mine) ...[
                        const SizedBox(width: 3),
                        _DeliveryIcon(status: message.deliveryStatus),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: -7,
            right: -7,
            child: SizedBox(
              width: 30,
              height: 30,
              child: message.mine
                  ? PopupMenuButton<String>(
                      tooltip: 'Mesaj işlemleri',
                      padding: EdgeInsets.zero,
                      iconSize: 17,
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        color: OrtamColors.textSecondary,
                      ),
                      onSelected: (value) {
                        switch (value) {
                          case 'delete_self':
                            onDeleteForSelf();
                            return;
                          case 'delete_everyone':
                            onDeleteForEveryone();
                            return;
                          case 'retry':
                            onRetry();
                            return;
                          case 'remove_pending':
                            onRemovePending();
                            return;
                        }
                      },
                      itemBuilder: (context) {
                        if (message.deliveryStatus ==
                                MessageDeliveryStatus.queued ||
                            message.deliveryStatus ==
                                MessageDeliveryStatus.failed) {
                          return const [
                            PopupMenuItem(
                              value: 'retry',
                              child: Text('Yeniden gönder'),
                            ),
                            PopupMenuItem(
                              value: 'remove_pending',
                              child: Text('Kuyruktan kaldır'),
                            ),
                          ];
                        }
                        return const [
                          PopupMenuItem(
                            value: 'delete_self',
                            child: Text('Kendimden sil'),
                          ),
                          PopupMenuItem(
                            value: 'delete_everyone',
                            child: Text('Herkesten sil'),
                          ),
                        ];
                      },
                    )
                  : IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      tooltip: message.reported
                          ? 'Mesaj bildirildi'
                          : 'Mesajı bildir',
                      onPressed: message.reported ? null : onReport,
                      icon: Icon(
                        message.reported
                            ? Icons.flag_rounded
                            : Icons.outlined_flag_rounded,
                        size: 16,
                        color: message.reported
                            ? OrtamColors.danger
                            : OrtamColors.textMuted,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );

    if (message.mine) {
      return Align(alignment: Alignment.centerRight, child: bubble);
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Avatar(
            name: message.senderName,
            color: color,
            radius: 16,
            onTap: onOpenProfile,
          ),
          const SizedBox(width: 8),
          Flexible(child: bubble),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.name,
    required this.color,
    this.radius = 20,
    this.onTap,
  });

  final String name;
  final Color color;
  final double radius;
  final VoidCallback? onTap;

  String get _initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: color.withValues(alpha: 0.18),
      child: Text(
        _initial,
        style: TextStyle(
          color: color,
          fontSize: radius * 0.82,
          fontWeight: FontWeight.w900,
        ),
      ),
    );

    if (onTap == null) return avatar;

    return Semantics(
      button: true,
      label: '$name profilini aç',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: avatar,
      ),
    );
  }
}

class _DeliveryIcon extends StatelessWidget {
  const _DeliveryIcon({required this.status});

  final MessageDeliveryStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = switch (status) {
      MessageDeliveryStatus.queued => (
          Icons.schedule_rounded,
          OrtamColors.textMuted,
          'Bağlantı bekleniyor'
        ),
      MessageDeliveryStatus.failed => (
          Icons.error_outline_rounded,
          OrtamColors.danger,
          'Gönderilemedi'
        ),
      MessageDeliveryStatus.sent => (
          Icons.done_rounded,
          OrtamColors.textMuted,
          'Gönderildi'
        ),
      MessageDeliveryStatus.delivered => (
          Icons.done_all_rounded,
          OrtamColors.textMuted,
          'Teslim edildi'
        ),
      MessageDeliveryStatus.read => (
          Icons.done_all_rounded,
          OrtamColors.duo,
          'Okundu'
        ),
    };
    return Semantics(
      label: label,
      child: Icon(icon, size: 15, color: color),
    );
  }
}
