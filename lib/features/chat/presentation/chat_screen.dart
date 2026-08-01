import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/widgets/empty_state.dart';
import 'package:ortam_app/core/widgets/ortam_page.dart';
import 'package:ortam_app/core/widgets/ortam_segmented_tabs.dart';
import 'package:ortam_app/core/widgets/ortam_top_bar.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/chat/data/live_chat_store.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  int _tabIndex = 1;
  String _query = '';
  List<ChatRoomRecord> _rooms = const [];
  bool _isLoading = true;
  String? _loadError;
  StreamSubscription<int>? _subscription;
  RealtimeChannel? _liveChannel;

  @override
  void initState() {
    super.initState();
    _subscription = LocalChatStore.changes.listen((_) => _reload());
    _reload();
    _watchLive();
  }

  Future<void> _watchLive() async {
    if (await BackendMode.isLive() && mounted) {
      _liveChannel = LiveChatStore.watch(_reload);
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

  Future<void> _reload() async {
    try {
      final rooms = await LocalChatStore.loadVisible();
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _isLoading = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Sohbetler yüklenemedi.';
      });
    }
  }

  Future<void> _openRoom(ChatRoomRecord room) async {
    await context.push('/chat/room/${room.id}');
    await _reload();
  }

  Future<void> _leaveFromList(ChatRoomRecord room) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Odadan ayrıl?'),
            content: const Text(
              'Geçmiş salt okunur kalır; mesaj gönderemez ve çevrimiçi durumunu paylaşmazsın.',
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
    if (!confirmed) {
      return;
    }
    await LocalChatStore.leaveRoom(room.id);
    await _reload();
  }

  Future<void> _rejoinFromList(ChatRoomRecord room) async {
    if (room.kind == ChatRoomKind.plan) {
      final plan = await LocalPlanStore.findById(room.sourceId);
      if (!mounted) {
        return;
      }
      if (plan == null || !plan.joined) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Önce plan detayından plana yeniden katılmalısın.'),
          ),
        );
        if (plan != null) {
          await context.push('/plan/${plan.id}');
        }
        await _reload();
        return;
      }
    }
    await LocalChatStore.rejoinRoom(room.id);
    await _reload();
  }

  Future<void> _archiveFromList(ChatRoomRecord room) async {
    await LocalChatStore.archiveRoom(room.id);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sohbet arşivlendi.')),
    );
    await _reload();
  }

  Future<void> _unarchiveFromList(ChatRoomRecord room) async {
    await LocalChatStore.unarchiveRoom(room.id);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sohbet arşivden çıkarıldı.')),
    );
    await _reload();
  }

  Future<void> _deleteFromList(ChatRoomRecord room) async {
    if (room.kind == ChatRoomKind.system) {
      return;
    }
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Sohbeti sil?'),
            content:
                const Text('Sohbet yalnızca senin listenden kaldırılacak.'),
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
    if (!confirmed) {
      return;
    }
    await LocalChatStore.deleteRoom(room.id);
    await _reload();
  }

  Future<void> _handleRoomMenu(ChatRoomRecord room, String value) async {
    switch (value) {
      case 'leave':
        await _leaveFromList(room);
        return;
      case 'rejoin':
        await _rejoinFromList(room);
        return;
      case 'archive':
        await _archiveFromList(room);
        return;
      case 'unarchive':
        await _unarchiveFromList(room);
        return;
      case 'delete':
        await _deleteFromList(room);
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = _query.toLowerCase().trim();
    bool matchesSearch(ChatRoomRecord room) {
      return normalizedQuery.isEmpty ||
          room.title.toLowerCase().contains(normalizedQuery) ||
          room.lastMessage.toLowerCase().contains(normalizedQuery);
    }

    final activeRooms = _rooms
        .where(
          (room) =>
              room.isMember &&
              room.isActive &&
              !room.isArchived &&
              room.kind != ChatRoomKind.system,
        )
        .toList(growable: false);
    final messageRooms = _rooms
        .where((room) => !room.isArchived && matchesSearch(room))
        .toList(growable: false);
    final archivedRooms = _rooms
        .where(
          (room) =>
              room.isArchived &&
              room.kind != ChatRoomKind.system &&
              matchesSearch(room),
        )
        .toList(growable: false);

    final displayedRooms = switch (_tabIndex) {
      0 => activeRooms,
      2 => archivedRooms,
      _ => messageRooms,
    };

    return OrtamPage(
      scrollKey: const PageStorageKey('chat_scroll'),
      slivers: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: OrtamTopBar(
            trailing: IconButton(
              tooltip: 'Sohbetleri yenile',
              onPressed: _reload,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
        ),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Sohbet',
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: OrtamSegmentedTabs(
                  items: const [
                    OrtamTabItem(
                      label: 'Aktif',
                      icon: Icons.bolt_rounded,
                    ),
                    OrtamTabItem(
                      label: 'Mesajlar',
                      icon: Icons.chat_bubble_rounded,
                    ),
                  ],
                  selectedIndex: _tabIndex == 2 ? 1 : _tabIndex,
                  onChanged: (index) {
                    setState(() {
                      _tabIndex = index;
                      _query = '';
                    });
                  },
                  accentColor: OrtamColors.brand,
                  compact: true,
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message:
                    _tabIndex == 2 ? 'Mesajlara dön' : 'Arşivlenmiş sohbetler',
                child: Badge(
                  isLabelVisible: archivedRooms.isNotEmpty,
                  label: Text('${archivedRooms.length}'),
                  child: IconButton(
                    onPressed: () {
                      setState(() {
                        _tabIndex = _tabIndex == 2 ? 1 : 2;
                        _query = '';
                      });
                    },
                    icon: Icon(
                      _tabIndex == 2
                          ? Icons.chat_bubble_outline_rounded
                          : Icons.archive_outlined,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: _tabIndex == 2
                          ? OrtamColors.brand.withValues(alpha: 0.18)
                          : OrtamColors.surface,
                      foregroundColor: _tabIndex == 2
                          ? OrtamColors.brand
                          : OrtamColors.textSecondary,
                      side: BorderSide(
                        color: _tabIndex == 2
                            ? OrtamColors.brand
                            : OrtamColors.border,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_tabIndex != 0) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: _tabIndex == 2
                    ? 'Arşivlenmiş sohbetlerde ara'
                    : 'Sohbetlerde ara',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadError != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Bağlantı kurulamadı',
              message: _loadError!,
              actionLabel: 'Tekrar dene',
              onAction: _reload,
            ),
          )
        else if (displayedRooms.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: EmptyState(
              icon: switch (_tabIndex) {
                0 => Icons.schedule_rounded,
                2 => Icons.archive_outlined,
                _ => Icons.chat_bubble_outline_rounded,
              },
              title: switch (_tabIndex) {
                0 => 'Aktif odan yok',
                2 => normalizedQuery.isEmpty
                    ? 'Arşivlenmiş sohbetin yok'
                    : 'Arşivde sohbet bulunamadı',
                _ => normalizedQuery.isEmpty
                    ? 'Henüz sohbetin yok'
                    : 'Sohbet bulunamadı',
              },
              message: switch (_tabIndex) {
                0 =>
                  'Yeni bir eşleşme, plan veya kampüs odasına katıldığında burada görünür.',
                2 =>
                  'Arşivlediğin sohbetler silinmeden burada saklanır ve dilediğinde geri alınabilir.',
                _ => normalizedQuery.isEmpty
                    ? 'Yalnızca gerçekten katıldığın veya açtığın sohbetler bu listede görünür.'
                    : 'Arama sözcüğünü değiştirerek tekrar dene.',
              },
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (final room in displayedRooms) ...[
                  _RoomTile(
                    room: room,
                    onTap: () => _openRoom(room),
                    onMenu: (value) => _handleRoomMenu(room, value),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({
    required this.room,
    required this.onTap,
    required this.onMenu,
  });

  final ChatRoomRecord room;
  final VoidCallback onTap;
  final ValueChanged<String> onMenu;

  @override
  Widget build(BuildContext context) {
    final isSystem = room.kind == ChatRoomKind.system;
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: room.color.withValues(alpha: 0.45)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 13, 7, 13),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: room.color.withValues(alpha: 0.14),
                child: Icon(room.icon, color: room.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            room.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (room.lastMessageTime.isNotEmpty)
                          Text(
                            room.lastMessageTime,
                            style: const TextStyle(
                              color: OrtamColors.textMuted,
                              fontSize: 10,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isSystem
                          ? room.lastMessage
                          : room.isMember
                              ? room.lastMessage
                              : 'Odadan ayrıldın • salt okunur',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: !room.isMember && !isSystem
                            ? OrtamColors.danger
                            : OrtamColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSystem)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(
                    Icons.verified_rounded,
                    color: OrtamColors.brand,
                    size: 20,
                  ),
                )
              else
                PopupMenuButton<String>(
                  tooltip: 'Sohbet işlemleri',
                  onSelected: onMenu,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: room.isArchived ? 'unarchive' : 'archive',
                      child: Text(
                        room.isArchived ? 'Arşivden çıkar' : 'Sohbeti arşivle',
                      ),
                    ),
                    if (room.isMember)
                      const PopupMenuItem(
                        value: 'leave',
                        child: Text('Odadan ayrıl'),
                      ),
                    if (!room.isMember)
                      const PopupMenuItem(
                        value: 'rejoin',
                        child: Text('Odaya yeniden bağlan'),
                      ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Sohbeti sil'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
