import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/ortam_subpage_header.dart';
import 'package:ortam_app/features/university/data/university_access_store.dart';
import 'package:ortam_app/features/university/domain/university_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class UniversityScreen extends StatefulWidget {
  const UniversityScreen({super.key});

  @override
  State<UniversityScreen> createState() => _UniversityScreenState();
}

class _UniversityScreenState extends State<UniversityScreen> {
  UniversityAccess? _access;
  Object? _error;
  bool _busy = false;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _watch();
  }

  Future<void> _watch() async {
    if (await BackendMode.isLive() && mounted) {
      _channel = UniversityAccessStore.watch(_load);
    }
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) {
      BackendMode.client.removeChannel(channel);
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final access = await UniversityAccessStore.load();
      if (mounted) {
        setState(() {
          _access = access;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    }
  }

  Future<void> _selectAndVerify(UniversityInfo university) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await UniversityAccessStore.selectUniversity(university.databaseId);
      await _load();
      if (mounted) await context.push(AppRoutes.verification);
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Üniversite seçimi kaydedilemedi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    final selected = access?.selected;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              const OrtamSubpageHeader(
                title: 'Uni',
                subtitle: 'Doğrulanmış üniversite topluluğun',
                accentColor: OrtamColors.uni,
              ),
              const SizedBox(height: 24),
              if (access == null && _error == null)
                const Center(child: CircularProgressIndicator())
              else if (_error != null)
                _ErrorCard(onRetry: _load)
              else ...[
                _AccessCard(
                  university: selected,
                  onVerify: selected == null ||
                          selected.verificationStatus == 'verified'
                      ? null
                      : () => context.push(AppRoutes.verification),
                ),
                if (access!.verified) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => context.push(AppRoutes.preferences),
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('Uni tanışma tercihlerini düzenle'),
                  ),
                ],
                const SizedBox(height: 20),
                Text(
                  access.verified ? 'Kampüsün' : 'Üniversiteni seç',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 12),
                for (final university in access.universities) ...[
                  _UniversityCard(
                    university: university,
                    busy: _busy,
                    onTap: university.verificationStatus == 'verified'
                        ? () => context.push('/campus/${university.id}')
                        : university.selected
                            ? () => context.push(AppRoutes.verification)
                            : () => _selectAndVerify(university),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AccessCard extends StatelessWidget {
  const _AccessCard({required this.university, required this.onVerify});
  final UniversityInfo? university;
  final VoidCallback? onVerify;

  @override
  Widget build(BuildContext context) {
    final verified = university?.verificationStatus == 'verified';
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [
          (verified ? OrtamColors.success : OrtamColors.uni)
              .withValues(alpha: 0.15),
          OrtamColors.surface,
        ]),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: (verified ? OrtamColors.success : OrtamColors.uni)
              .withValues(alpha: 0.38),
        ),
      ),
      child: Row(children: [
        Icon(
          verified ? Icons.verified_user_rounded : Icons.school_outlined,
          color: verified ? OrtamColors.success : OrtamColors.uni,
          size: 34,
        ),
        const SizedBox(width: 13),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              university?.status ?? 'Üniversite doğrulaması gerekli',
              style: TextStyle(
                color: university?.statusColor ?? OrtamColors.uni,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              university?.name ?? 'Kampüsüne erişmek için üniversiteni seç.',
              style: const TextStyle(color: OrtamColors.textSecondary),
            ),
          ]),
        ),
        if (onVerify != null)
          TextButton(onPressed: onVerify, child: const Text('Doğrula'))
        else if (verified)
          const Icon(Icons.check_circle_rounded, color: OrtamColors.success),
      ]),
    );
  }
}

class _UniversityCard extends StatelessWidget {
  const _UniversityCard({
    required this.university,
    required this.onTap,
    required this.busy,
  });
  final UniversityInfo university;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.all(12),
          onTap: busy ? null : onTap,
          leading: CircleAvatar(
            backgroundColor: OrtamColors.uni.withValues(alpha: 0.12),
            child: Icon(university.icon, color: OrtamColors.uni),
          ),
          title: Text(university.name,
              style: const TextStyle(fontWeight: FontWeight.w900)),
          subtitle: Text(
            [university.city, university.status]
                .where((value) => value.isNotEmpty)
                .join(' • '),
            style: TextStyle(color: university.statusColor),
          ),
          trailing: Icon(
            university.verificationStatus == 'verified'
                ? Icons.arrow_forward_rounded
                : university.selected
                    ? Icons.pending_rounded
                    : Icons.add_rounded,
            color: university.statusColor,
          ),
        ),
      );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: const Icon(Icons.cloud_off_rounded),
          title: const Text('Uni bilgileri yüklenemedi'),
          subtitle: const Text('Bağlantını kontrol edip yeniden dene.'),
          trailing: TextButton(onPressed: onRetry, child: const Text('Yenile')),
        ),
      );
}
