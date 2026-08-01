import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/info_banner.dart';
import 'package:ortam_app/features/profile/data/verification_request_store.dart';
import 'package:ortam_app/features/profile/domain/verification_request.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});
  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  List<VerificationRequestRecord> _requests = const [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final requests = await VerificationRequestStore.load();
      if (mounted) {
        setState(() {
          _requests = requests;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        _message('Doğrulama talepleri yüklenemedi.');
      }
    }
  }

  Future<void> _create(VerificationType type) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await VerificationRequestStore.create(type);
      await _load();
      if (mounted) _message('Doğrulama talebin güvenli biçimde gönderildi.');
    } catch (error) {
      if (mounted) _message(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(VerificationRequestRecord request) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await VerificationRequestStore.cancel(request.id);
      await _load();
    } catch (_) {
      if (mounted) _message('Talep iptal edilemedi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: const Text('Profil doğrulama')),
        body: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
              children: [
                const InfoBanner(
                    message:
                        'Belgelerin özel alanda saklanır; diğer kullanıcılar belgeyi değil yalnız onay rozetini görür.',
                    color: OrtamColors.uni),
                const SizedBox(height: 16),
                for (final type in VerificationType.values) ...[
                  _VerificationTypeCard(
                    type: type,
                    active: _requests.any((request) =>
                        request.type == type &&
                        request.status == VerificationRequestStatus.pending),
                    busy: _busy,
                    onTap: () => _create(type),
                  ),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 12),
                const Text('Taleplerim',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                if (_loading)
                  const Center(child: CircularProgressIndicator())
                else if (_requests.isEmpty)
                  const Text('Henüz doğrulama talebin yok.',
                      style: TextStyle(color: OrtamColors.textSecondary))
                else
                  for (final request in _requests)
                    Card(
                        child: ListTile(
                      leading: Icon(_statusIcon(request.status),
                          color: _statusColor(request.status)),
                      title: Text(_typeLabel(request.type)),
                      subtitle: Text(
                          '${_statusLabel(request.status)} • ${DateFormat('dd.MM.yyyy HH:mm', 'tr').format(request.createdAt.toLocal())}${request.reviewerNotes == null ? '' : '\n${request.reviewerNotes}'}'),
                      trailing: request.status ==
                              VerificationRequestStatus.pending
                          ? TextButton(
                              onPressed: _busy ? null : () => _cancel(request),
                              child: const Text('İptal'))
                          : null,
                    )),
              ],
            )),
      );
}

class _VerificationTypeCard extends StatelessWidget {
  const _VerificationTypeCard(
      {required this.type,
      required this.active,
      required this.busy,
      required this.onTap});
  final VerificationType type;
  final bool active;
  final bool busy;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
          child: ListTile(
        leading: Icon(
            switch (type) {
              VerificationType.selfie => Icons.face_retouching_natural,
              VerificationType.identity => Icons.badge_outlined,
              VerificationType.university => Icons.school_outlined
            },
            color: OrtamColors.brand),
        title: Text(_typeLabel(type),
            style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(switch (type) {
          VerificationType.selfie =>
            'Canlı selfie ile gerçek kişi olduğunu doğrula.',
          VerificationType.identity => 'Kimlik belgeni özel alana yükle.',
          VerificationType.university =>
            'Öğrenci belgesi veya kartıyla üniversiteni doğrula.'
        }),
        trailing: active
            ? const Chip(label: Text('İnceleniyor'))
            : FilledButton(
                onPressed: busy ? null : onTap, child: const Text('Başlat')),
      ));
}

String _typeLabel(VerificationType type) => switch (type) {
      VerificationType.selfie => 'Selfie doğrulaması',
      VerificationType.identity => 'Kimlik doğrulaması',
      VerificationType.university => 'Üniversite doğrulaması'
    };
String _statusLabel(VerificationRequestStatus status) => switch (status) {
      VerificationRequestStatus.pending => 'İnceleniyor',
      VerificationRequestStatus.approved => 'Onaylandı',
      VerificationRequestStatus.rejected => 'Reddedildi',
      VerificationRequestStatus.cancelled => 'İptal edildi'
    };
IconData _statusIcon(VerificationRequestStatus status) => switch (status) {
      VerificationRequestStatus.pending => Icons.schedule_rounded,
      VerificationRequestStatus.approved => Icons.verified_rounded,
      VerificationRequestStatus.rejected => Icons.cancel_rounded,
      VerificationRequestStatus.cancelled => Icons.remove_circle_outline
    };
Color _statusColor(VerificationRequestStatus status) => switch (status) {
      VerificationRequestStatus.pending => OrtamColors.warning,
      VerificationRequestStatus.approved => OrtamColors.success,
      VerificationRequestStatus.rejected => OrtamColors.danger,
      VerificationRequestStatus.cancelled => OrtamColors.textSecondary
    };
