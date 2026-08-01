import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/notifications/data/local_notification_store.dart';

class NotificationButton extends StatefulWidget {
  const NotificationButton({this.onTap, super.key});

  final VoidCallback? onTap;

  @override
  State<NotificationButton> createState() => _NotificationButtonState();
}

class _NotificationButtonState extends State<NotificationButton> {
  int _unreadCount = 0;
  bool _isOpening = false;
  StreamSubscription<void>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = LocalNotificationStore.changes.listen((_) => _refresh());
    _refresh();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final count = await LocalNotificationStore.unreadCount();
    if (mounted) {
      setState(() => _unreadCount = count);
    }
  }

  Future<void> _open() async {
    if (_isOpening) {
      return;
    }
    setState(() => _isOpening = true);
    try {
      if (widget.onTap != null) {
        widget.onTap!();
        return;
      }
      await context.push(AppRoutes.notifications);
      await _refresh();
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bildirimler şu anda açılamadı. Tekrar dene.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isOpening = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: _unreadCount > 0
          ? 'Bildirimler, $_unreadCount okunmamış'
          : 'Bildirimler',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            tooltip: 'Bildirimler',
            onPressed: _isOpening ? null : _open,
            icon: const Icon(Icons.notifications_none_rounded, size: 28),
          ),
          if (_unreadCount > 0)
            Positioned(
              right: 5,
              top: 4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: const BoxDecoration(
                  color: OrtamColors.brand,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  _unreadCount > 9 ? '9+' : '$_unreadCount',
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
