import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/calls/application/call_coordinator.dart';
import 'package:ortam_app/features/calls/data/live_call_store.dart';
import 'package:ortam_app/features/calls/domain/call_models.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({
    required this.roomId,
    required this.peerName,
    required this.type,
    this.incomingCallId,
    this.isIncoming = false,
    super.key,
  });

  final String roomId;
  final String peerName;
  final OrtamCallType type;
  final String? incomingCallId;
  final bool isIncoming;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  OrtamCallSession? _session;
  Timer? _connectTimer;
  Timer? _durationTimer;
  Timer? _ringTimeout;
  StreamSubscription<OrtamCallStatus?>? _statusSubscription;
  Duration _elapsed = Duration.zero;
  bool _microphoneMuted = false;
  bool _cameraEnabled = true;
  bool _speakerEnabled = true;
  InAppWebViewController? _mediaController;
  bool _mediaLoaded = false;
  String? _mediaError;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final incomingId = widget.incomingCallId;
    final session = widget.isIncoming && incomingId != null
        ? await OrtamCallCoordinator.acceptIncoming(
            callId: incomingId,
            roomId: widget.roomId,
            peerName: widget.peerName,
            type: widget.type,
          )
        : await OrtamCallCoordinator.createOutgoing(
            roomId: widget.roomId,
            peerName: widget.peerName,
            type: widget.type,
          );
    if (!mounted) return;
    setState(() => _session = session);

    if (session.status == OrtamCallStatus.connected) {
      _startDurationTimer();
    }
    if (!widget.isIncoming && session.status == OrtamCallStatus.ringing) {
      _ringTimeout = Timer(const Duration(minutes: 2), () async {
        final current = _session;
        if (!mounted ||
            current == null ||
            current.status != OrtamCallStatus.ringing) {
          return;
        }
        try {
          final missed = await OrtamCallCoordinator.updateStatus(
            current,
            OrtamCallStatus.missed,
          );
          if (mounted) setState(() => _session = missed);
        } catch (_) {
          if (mounted) {
            setState(
                () => _mediaError = 'Cevapsız arama durumu kaydedilemedi.');
          }
        }
      });
    }
    if (session.isDemo && session.status == OrtamCallStatus.ringing) {
      _connectTimer = Timer(const Duration(seconds: 2), () async {
        if (!mounted || _session == null) return;
        final connected = await OrtamCallCoordinator.updateStatus(
          _session!,
          OrtamCallStatus.connected,
        );
        if (!mounted) return;
        setState(() => _session = connected);
        _startDurationTimer();
      });
    } else if (await BackendMode.isLive() &&
        session.status != OrtamCallStatus.failed) {
      _statusSubscription = LiveCallStore.watchStatus(session.id).listen(
        (status) {
          if (!mounted || status == null || _session == null) return;
          final wasConnected = _session!.status == OrtamCallStatus.connected;
          setState(() => _session = _session!.copyWith(status: status));
          if (!wasConnected && status == OrtamCallStatus.connected) {
            _ringTimeout?.cancel();
            _startDurationTimer();
          }
          if (_isTerminal(status)) _durationTimer?.cancel();
        },
      );
    }
  }

  void _startDurationTimer() {
    if (_durationTimer != null) return;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed += const Duration(seconds: 1));
    });
  }

  bool _isTerminal(OrtamCallStatus status) {
    return status == OrtamCallStatus.rejected ||
        status == OrtamCallStatus.missed ||
        status == OrtamCallStatus.busy ||
        status == OrtamCallStatus.cancelled ||
        status == OrtamCallStatus.ended ||
        status == OrtamCallStatus.failed;
  }

  Future<void> _end() async {
    final session = _session;
    if (session != null) {
      try {
        await OrtamCallCoordinator.updateStatus(
          session,
          session.status == OrtamCallStatus.connected
              ? OrtamCallStatus.ended
              : OrtamCallStatus.cancelled,
        );
      } catch (_) {
        if (mounted) {
          setState(() => _mediaError = 'Arama sonlandırılamadı. Tekrar dene.');
        }
        return;
      }
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _setMediaControl(String method, bool enabled) async {
    final controller = _mediaController;
    if (controller == null) return;
    try {
      await controller.evaluateJavascript(
        source:
            'window.ORTAMCallBridge?.$method(${enabled ? 'true' : 'false'});',
      );
    } catch (_) {
      if (mounted) {
        setState(() => _mediaError = 'Medya denetimi uygulanamadı.');
      }
    }
  }

  bool _validJoinUrl(String? value) {
    final uri = Uri.tryParse(value ?? '');
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  @override
  void dispose() {
    _connectTimer?.cancel();
    _durationTimer?.cancel();
    _ringTimeout?.cancel();
    _statusSubscription?.cancel();
    super.dispose();
  }

  String _durationLabel() {
    final minutes = _elapsed.inMinutes.toString().padLeft(2, '0');
    final seconds = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String _statusLabel(OrtamCallSession? session) {
    if (session == null) return 'Arama hazırlanıyor';
    return switch (session.status) {
      OrtamCallStatus.creating => 'Arama hazırlanıyor',
      OrtamCallStatus.ringing => 'Aranıyor',
      OrtamCallStatus.connecting => 'Bağlanıyor',
      OrtamCallStatus.connected => _durationLabel(),
      OrtamCallStatus.rejected => 'Arama reddedildi',
      OrtamCallStatus.missed => 'Cevapsız arama',
      OrtamCallStatus.busy => 'Meşgul',
      OrtamCallStatus.cancelled => 'Arama iptal edildi',
      OrtamCallStatus.ended => 'Arama sona erdi',
      OrtamCallStatus.failed => 'Bağlantı kurulamadı',
    };
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final failed = session != null && _isTerminal(session.status);
    final isVideo = widget.type == OrtamCallType.video;
    final hasMedia = !failed && _validJoinUrl(session?.joinUrl);

    return Scaffold(
      backgroundColor: const Color(0xFF05080B),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: _end,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                  const Spacer(),
                  Text(
                    isVideo ? 'Görüntülü arama' : 'Sesli arama',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  const SizedBox(width: 48),
                ],
              ),
              const Spacer(),
              if (hasMedia)
                Container(
                  width: double.infinity,
                  height: isVideo ? 300 : 150,
                  decoration: BoxDecoration(
                    color: OrtamColors.surface,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: OrtamColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      InAppWebView(
                        initialUrlRequest: URLRequest(
                          url: WebUri(session!.joinUrl!),
                        ),
                        initialSettings: InAppWebViewSettings(
                          javaScriptEnabled: true,
                          mediaPlaybackRequiresUserGesture: false,
                          allowsInlineMediaPlayback: true,
                          transparentBackground: true,
                          supportZoom: false,
                        ),
                        onWebViewCreated: (controller) {
                          _mediaController = controller;
                        },
                        onLoadStop: (_, __) {
                          if (mounted) setState(() => _mediaLoaded = true);
                        },
                        onReceivedError: (_, __, error) {
                          if (mounted) {
                            setState(() => _mediaError = error.description);
                          }
                        },
                        onPermissionRequest: (_, request) async =>
                            PermissionResponse(
                          resources: request.resources,
                          action: PermissionResponseAction.GRANT,
                        ),
                      ),
                      if (!_mediaLoaded)
                        const Center(child: CircularProgressIndicator()),
                    ],
                  ),
                )
              else if (isVideo && !failed)
                Container(
                  width: double.infinity,
                  height: 300,
                  decoration: BoxDecoration(
                    color: OrtamColors.surface,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: OrtamColors.border),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.videocam_off_outlined,
                      size: 72,
                      color: OrtamColors.textMuted,
                    ),
                  ),
                )
              else
                CircleAvatar(
                  radius: 70,
                  backgroundColor: OrtamColors.brand.withValues(alpha: 0.14),
                  child: Text(
                    widget.peerName.isEmpty
                        ? '?'
                        : widget.peerName.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      color: OrtamColors.brand,
                      fontSize: 54,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              Text(
                widget.peerName,
                style:
                    const TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(
                _statusLabel(session),
                style: TextStyle(
                  color:
                      failed ? OrtamColors.danger : OrtamColors.textSecondary,
                  fontSize: 15,
                ),
              ),
              if (session?.isDemo == true) ...[
                const SizedBox(height: 10),
                const Text(
                  'Demo arama • gerçek ses/görüntü aktarımı yapılmaz',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: OrtamColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
              if (session != null &&
                  !session.isDemo &&
                  !failed &&
                  !hasMedia) ...[
                const SizedBox(height: 10),
                const Text(
                  'Güvenli medya bağlantısı alınamadı.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: OrtamColors.textMuted,
                    fontSize: 10,
                    height: 1.35,
                  ),
                ),
              ],
              if (_mediaError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _mediaError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: OrtamColors.warning,
                    fontSize: 10,
                  ),
                ),
              ],
              if (failed && session.failureMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  session.failureMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: OrtamColors.textMuted,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
              const Spacer(),
              if (!failed)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _CallControl(
                      icon: _microphoneMuted
                          ? Icons.mic_off_rounded
                          : Icons.mic_rounded,
                      label: _microphoneMuted ? 'Mikrofon kapalı' : 'Mikrofon',
                      active: _microphoneMuted,
                      onTap: () {
                        final enabled = _microphoneMuted;
                        setState(() => _microphoneMuted = !enabled);
                        _setMediaControl('setMicrophoneEnabled', enabled);
                      },
                    ),
                    if (isVideo)
                      _CallControl(
                        icon: _cameraEnabled
                            ? Icons.videocam_rounded
                            : Icons.videocam_off_rounded,
                        label: _cameraEnabled ? 'Kamera' : 'Kamera kapalı',
                        active: !_cameraEnabled,
                        onTap: () {
                          final enabled = !_cameraEnabled;
                          setState(() => _cameraEnabled = enabled);
                          _setMediaControl('setCameraEnabled', enabled);
                        },
                      ),
                    _CallControl(
                      icon: _speakerEnabled
                          ? Icons.volume_up_rounded
                          : Icons.volume_off_rounded,
                      label: 'Hoparlör',
                      active: _speakerEnabled,
                      onTap: () {
                        final enabled = !_speakerEnabled;
                        setState(() => _speakerEnabled = enabled);
                        _setMediaControl('setSpeakerEnabled', enabled);
                      },
                    ),
                  ],
                ),
              const SizedBox(height: 26),
              IconButton.filled(
                onPressed: _end,
                icon: const Icon(Icons.call_end_rounded, size: 30),
                style: IconButton.styleFrom(
                  backgroundColor: OrtamColors.danger,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(68, 68),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControl extends StatelessWidget {
  const _CallControl({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IconButton.filledTonal(
          onPressed: onTap,
          icon: Icon(icon),
          style: IconButton.styleFrom(
            backgroundColor: active
                ? OrtamColors.brand.withValues(alpha: 0.18)
                : OrtamColors.surfaceRaised,
            foregroundColor:
                active ? OrtamColors.brand : OrtamColors.textPrimary,
            minimumSize: const Size(56, 56),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 10)),
      ],
    );
  }
}
