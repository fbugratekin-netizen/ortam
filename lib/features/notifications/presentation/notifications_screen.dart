import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/widgets/empty_state.dart';
import 'package:ortam_app/features/friends/data/local_friend_store.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/notifications/data/local_notification_store.dart';
import 'package:ortam_app/features/notifications/data/live_notification_store.dart';
import 'package:ortam_app/features/notifications/domain/app_notification.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = const [];
  bool _isLoading = true;
  String? _loadError;
  bool _isResolving = false;
  Timer? _timer;
  StreamSubscription<void>? _subscription;
  RealtimeChannel? _liveChannel;

  @override
  void initState() {
    super.initState();
    _subscription = LocalNotificationStore.changes.listen((_) => _load());
    _load();
    _watchLive();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _items.any((item) => item.hasCountdown)) {
        setState(() {});
      }
    });
  }

  Future<void> _watchLive() async {
    if (await BackendMode.isLive() && mounted) {
      _liveChannel = LiveNotificationStore.watch(_load);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _timer?.cancel();
    final channel = _liveChannel;
    if (channel != null) {
      BackendMode.client.removeChannel(channel);
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final items = await LocalNotificationStore.load();
      await LocalNotificationStore.markAllRead();
      if (!mounted) {
        return;
      }
      setState(() {
        _items = items.map((item) => item.copyWith(isRead: true)).toList();
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadError = 'Bildirimler yüklenemedi.';
        _isLoading = false;
      });
    }
  }

  Future<void> _delete(AppNotification item) async {
    if (item.isPersistent) {
      return;
    }
    await LocalNotificationStore.deleteById(item.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _items = _items.where((current) => current.id != item.id).toList();
    });
  }

  Future<void> _clearAll() async {
    if (!_items.any((item) => !item.isPersistent)) {
      return;
    }
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Silinebilir bildirimler temizlensin mi?'),
            content: const Text(
              'ORTAM bilgilendirmesi ve kaydettiğin etkinlik hatırlatıcıları sabit kalacak.',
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
                child: const Text('Diğerlerini sil'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) {
      return;
    }
    await LocalNotificationStore.clearAllForCurrentUser();
    await _load();
  }

  bool _isNavigable(AppNotification item) {
    return item.kind != AppNotificationKind.system &&
        item.actionRoute != null &&
        item.actionRoute!.isNotEmpty;
  }

  void _open(AppNotification item) {
    if (!_isNavigable(item)) {
      return;
    }
    context.push(item.actionRoute!);
  }

  Future<void> _respondToFriendRequest(
    AppNotification item, {
    required bool accept,
  }) async {
    final requestId = item.requestId;
    if (_isResolving || requestId == null) {
      return;
    }
    setState(() => _isResolving = true);
    try {
      await LocalFriendStore.respondToRequest(
        requestId: requestId,
        accept: accept,
      );
      final name = item.actorName ?? 'Kullanıcı';
      await LocalNotificationStore.resolveAction(
        notificationId: item.id,
        accepted: accept,
        acceptedTitle: 'Artık arkadaşsınız',
        acceptedBody: '$name arkadaş listene eklendi.',
        declinedTitle: 'Arkadaşlık isteği reddedildi',
        declinedBody: '$name tarafından gönderilen isteği reddettin.',
      );
      await _load();
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Arkadaşlık isteği güncellenemedi.')),
      );
    } finally {
      if (mounted) {
        setState(() => _isResolving = false);
      }
    }
  }

  Future<void> _respondToPlanRequest(
    AppNotification item, {
    required bool accept,
  }) async {
    final requestId = item.requestId;
    if (_isResolving || requestId == null) {
      return;
    }
    setState(() => _isResolving = true);
    try {
      await LocalPlanStore.respondToJoinRequest(
        requestId: requestId,
        accept: accept,
      );
      final name = item.actorName ?? 'Kullanıcı';
      await LocalNotificationStore.resolveAction(
        notificationId: item.id,
        accepted: accept,
        acceptedTitle: 'Plan isteği onaylandı',
        acceptedBody: '$name planının katılımcı listesine eklendi.',
        declinedTitle: 'Plan isteği reddedildi',
        declinedBody: '$name tarafından gönderilen katılım isteğini reddettin.',
      );
      await _load();
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plan katılım isteği güncellenemedi.')),
      );
    } finally {
      if (mounted) {
        setState(() => _isResolving = false);
      }
    }
  }

  String _formatDate(int epoch) {
    if (epoch <= 0) {
      return '';
    }
    final date = DateTime.fromMillisecondsSinceEpoch(epoch);
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day.$month.${date.year} $hour:$minute';
  }

  String? _countdown(AppNotification item) {
    final target = item.countdownTargetEpoch;
    if (target == null) {
      return null;
    }
    final duration =
        DateTime.fromMillisecondsSinceEpoch(target).difference(DateTime.now());
    if (duration.isNegative) {
      return 'Etkinlik başladı';
    }
    final days = duration.inDays;
    final hours = duration.inHours.remainder(24);
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (days > 0) {
      return '$days gün $hours saat $minutes dk';
    }
    if (duration.inHours > 0) {
      return '$hours saat $minutes dk $seconds sn';
    }
    return '$minutes dk $seconds sn';
  }

  @override
  Widget build(BuildContext context) {
    final hasDeletable = _items.any((item) => !item.isPersistent);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Bildirimler'),
        actions: [
          if (hasDeletable)
            TextButton(
              onPressed: _clearAll,
              child: const Text(
                'Diğerlerini sil',
                style: TextStyle(color: OrtamColors.danger),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            color: OrtamColors.textSecondary,
                            size: 48,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _loadError!,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Tekrar dene'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: EmptyState(
                          icon: Icons.notifications_none_rounded,
                          title: 'Henüz bildirimin yok',
                          message:
                              'Eşleşme, plan ve topluluk hareketleri olduğunda burada görünecek.',
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = _items[index];
                          final card = _NotificationCard(
                            item: item,
                            date: _formatDate(item.createdAtEpoch),
                            countdown: _countdown(item),
                            onTap:
                                _isNavigable(item) ? () => _open(item) : null,
                            onAccept: item.kind ==
                                    AppNotificationKind.friendRequest
                                ? () =>
                                    _respondToFriendRequest(item, accept: true)
                                : item.kind ==
                                        AppNotificationKind.planJoinRequest
                                    ? () => _respondToPlanRequest(item,
                                        accept: true)
                                    : null,
                            onDecline: item.kind ==
                                    AppNotificationKind.friendRequest
                                ? () =>
                                    _respondToFriendRequest(item, accept: false)
                                : item.kind ==
                                        AppNotificationKind.planJoinRequest
                                    ? () => _respondToPlanRequest(item,
                                        accept: false)
                                    : null,
                            isResolving: _isResolving,
                          );
                          if (item.isPersistent) {
                            return card;
                          }
                          return Dismissible(
                            key: ValueKey(item.id),
                            direction: DismissDirection.horizontal,
                            background: const _DeleteBackground(
                              alignment: Alignment.centerLeft,
                            ),
                            secondaryBackground: const _DeleteBackground(
                              alignment: Alignment.centerRight,
                            ),
                            onDismissed: (_) => _delete(item),
                            child: card,
                          );
                        },
                      ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.item,
    required this.date,
    required this.countdown,
    required this.onTap,
    required this.onAccept,
    required this.onDecline,
    required this.isResolving,
  });

  final AppNotification item;
  final String date;
  final String? countdown;
  final VoidCallback? onTap;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;
  final bool isResolving;

  IconData get _icon => switch (item.kind) {
        AppNotificationKind.eventReminder => Icons.event_available_rounded,
        AppNotificationKind.system => Icons.verified_rounded,
        AppNotificationKind.friendRequest => Icons.person_add_alt_1_rounded,
        AppNotificationKind.planJoinRequest => Icons.group_add_rounded,
        AppNotificationKind.general => Icons.notifications_rounded,
      };

  Color get _color => switch (item.kind) {
        AppNotificationKind.eventReminder => OrtamColors.neighborhood,
        AppNotificationKind.system => OrtamColors.brand,
        AppNotificationKind.friendRequest => OrtamColors.duo,
        AppNotificationKind.planJoinRequest => OrtamColors.neighborhood,
        AppNotificationKind.general => OrtamColors.duo,
      };

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: item.isPersistent
              ? _color.withValues(alpha: 0.52)
              : OrtamColors.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: _color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(_icon, color: _color),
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
                        item.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (item.isPersistent)
                      Icon(
                        Icons.push_pin_rounded,
                        size: 17,
                        color: _color,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  item.body,
                  style: const TextStyle(
                    color: OrtamColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                if (item.hasPendingAction &&
                    onAccept != null &&
                    onDecline != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: isResolving ? null : onAccept,
                          icon: const Icon(Icons.check_rounded),
                          label: const Text('Onayla'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Reddet',
                        onPressed: isResolving ? null : onDecline,
                        icon: const Icon(Icons.close_rounded),
                        style: IconButton.styleFrom(
                          foregroundColor: OrtamColors.danger,
                          side: const BorderSide(color: OrtamColors.danger),
                        ),
                      ),
                    ],
                  ),
                ],
                if (countdown != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _color.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.timer_outlined, size: 16, color: _color),
                        const SizedBox(width: 6),
                        Text(
                          countdown!,
                          style: TextStyle(
                            color: _color,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  date,
                  style: const TextStyle(
                    color: OrtamColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Material(
      color: OrtamColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(20),
              child: content,
            ),
    );
  }
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground({required this.alignment});

  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: OrtamColors.danger,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.delete_outline_rounded, color: Colors.white),
          SizedBox(height: 3),
          Text(
            'Sil',
            style: TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
