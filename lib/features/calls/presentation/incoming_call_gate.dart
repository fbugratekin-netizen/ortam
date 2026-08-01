import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/calls/application/call_coordinator.dart';
import 'package:ortam_app/features/calls/data/live_call_store.dart';

class IncomingCallGate extends StatefulWidget {
  const IncomingCallGate({
    required this.navigatorKey,
    required this.child,
    super.key,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<IncomingCallGate> createState() => _IncomingCallGateState();
}

class _IncomingCallGateState extends State<IncomingCallGate> {
  StreamSubscription<List<IncomingCallInvite>>? _subscription;
  String? _presentedCallId;

  @override
  void initState() {
    super.initState();
    unawaited(_listen());
  }

  Future<void> _listen() async {
    if (!await BackendMode.isLive() || !mounted) return;
    await LiveCallStore.expireStale();
    _subscription = LiveCallStore.watchIncoming().listen(
      (invites) {
        if (!mounted || invites.isEmpty) return;
        final invite = invites.first;
        if (_presentedCallId == invite.id) return;
        _presentedCallId = invite.id;
        unawaited(_showInvite(invite));
      },
      onError: (_) {
        // Anlık ağ hatası uygulamayı kapatmaz; Supabase stream yeniden bağlanır.
      },
    );
  }

  Future<void> _showInvite(IncomingCallInvite invite) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final overlayContext = widget.navigatorKey.currentContext;
    if (overlayContext == null || !overlayContext.mounted) {
      _presentedCallId = null;
      return;
    }

    final accepted = await showModalBottomSheet<bool>(
          context: overlayContext,
          useRootNavigator: true,
          isDismissible: false,
          enableDrag: false,
          backgroundColor: OrtamColors.surface,
          builder: (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 38,
                    backgroundColor: OrtamColors.brand.withValues(alpha: 0.15),
                    child: Text(
                      invite.callerName.isEmpty
                          ? '?'
                          : invite.callerName.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: OrtamColors.brand,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    invite.callerName,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    invite.type.name == 'video'
                        ? 'Gelen görüntülü arama'
                        : 'Gelen sesli arama',
                    style: const TextStyle(color: OrtamColors.textSecondary),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => Navigator.pop(sheetContext, false),
                          icon: const Icon(Icons.call_end_rounded),
                          label: const Text('Reddet'),
                          style: FilledButton.styleFrom(
                            backgroundColor: OrtamColors.danger,
                            minimumSize: const Size.fromHeight(52),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => Navigator.pop(sheetContext, true),
                          icon: const Icon(Icons.call_rounded),
                          label: const Text('Kabul et'),
                          style: FilledButton.styleFrom(
                            backgroundColor: OrtamColors.brand,
                            foregroundColor: Colors.black,
                            minimumSize: const Size.fromHeight(52),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ) ??
        false;

    if (!mounted || !overlayContext.mounted) return;
    if (!accepted) {
      final rejected = await OrtamCallCoordinator.rejectIncoming(invite.id);
      if (!rejected && overlayContext.mounted) {
        ScaffoldMessenger.of(overlayContext).showSnackBar(
          const SnackBar(
            content: Text('Arama reddedilemedi. Bağlantını kontrol et.'),
          ),
        );
      }
      _presentedCallId = null;
      return;
    }

    final name = Uri.encodeQueryComponent(invite.callerName);
    final route = '/call/${invite.roomId}'
        '?type=${invite.type.name}'
        '&name=$name'
        '&incoming=true'
        '&callId=${invite.id}';
    await GoRouter.of(overlayContext).push(route);
    _presentedCallId = null;
  }

  @override
  void dispose() {
    final subscription = _subscription;
    if (subscription != null) unawaited(subscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
