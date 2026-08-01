import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/config/link_config.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/info_banner.dart';
import 'package:ortam_app/core/widgets/ortam_choice_chip.dart';
import 'package:ortam_app/core/widgets/ortam_subpage_header.dart';
import 'package:ortam_app/core/widgets/primary_action_button.dart';
import 'package:ortam_app/core/widgets/secondary_action_button.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/discovery/application/duo_flow_controller.dart';
import 'package:ortam_app/features/discovery/domain/duo_flow_state.dart';
import 'package:ortam_app/features/invitations/data/local_duo_invite_store.dart';
import 'package:ortam_app/features/invitations/data/live_duo_invite_store.dart';
import 'package:ortam_app/features/invitations/domain/duo_invite.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';

class DuoModeScreen extends ConsumerStatefulWidget {
  const DuoModeScreen({super.key});

  @override
  ConsumerState<DuoModeScreen> createState() => _DuoModeScreenState();
}

class _DuoModeScreenState extends ConsumerState<DuoModeScreen> {
  StreamSubscription<void>? _inviteSubscription;
  DuoInvite? _invite;
  String _currentUserName = 'Sen';
  bool _isInviteBusy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_subscribeInviteChanges());
    _loadInvite();
  }

  Future<void> _subscribeInviteChanges() async {
    await _inviteSubscription?.cancel();
    final changes = await BackendMode.isLive()
        ? LiveDuoInviteStore.watchMine()
        : LocalDuoInviteStore.changes;
    _inviteSubscription = changes.listen((_) => _loadInvite());
  }

  @override
  void dispose() {
    _inviteSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadInvite() async {
    final profile = await LocalProfileStore.load();
    final invite = await LocalDuoInviteStore.latestCreatedBy(
      profile.displayName,
    );
    if (!mounted) return;
    setState(() {
      _currentUserName = profile.displayName;
      _invite = invite;
    });
    ref.read(duoFlowProvider.notifier).attachLobby(
          invite?.lobbyId,
          accepted: invite?.status == DuoInviteStatus.accepted,
        );
  }

  String _inviteLink(DuoInvite invite) {
    return LinkConfig.duoInvite(invite.code);
  }

  Future<void> _copyInvite() async {
    if (_isInviteBusy) return;
    setState(() => _isInviteBusy = true);
    try {
      var invite = _invite;
      if (invite == null || invite.status != DuoInviteStatus.pending) {
        invite = await LocalDuoInviteStore.create(_currentUserName);
      }
      final link = _inviteLink(invite);
      await Clipboard.setData(ClipboardData(text: link));
      if (!mounted) return;
      setState(() {
        _invite = invite;
        _isInviteBusy = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Davet bağlantısı kopyalandı: ${invite.code}'),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isInviteBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Davet bağlantısı kopyalanamadı.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(duoFlowProvider);
    final controller = ref.read(duoFlowProvider.notifier);

    Future<void> openPreferences() async {
      await context.push(AppRoutes.preferences);
      await controller.refreshSavedPreferences();
    }

    Future<void> openRoom() async {
      final friendName = _invite?.joinedFriendName ?? 'Arkadaşın';
      final room = await LocalChatStore.ensureDuoRoom(
        participantNames: ['Sen', friendName],
        conversationId: state.conversationId,
      );
      if (context.mounted) {
        await context.push('/chat/room/${room.id}');
      }
    }

    final neighborhood = NeighborhoodSeed.neighborhoodById(
      state.neighborhoodId,
    );
    final friendName = _invite?.joinedFriendName ?? 'Arkadaşın';

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
          children: [
            const OrtamSubpageHeader(
              title: 'Duo',
              subtitle: 'Arkadaşını getir, 2’ye 2 eşleş',
              accentColor: OrtamColors.duo,
            ),
            const SizedBox(height: 24),
            _LobbyCard(stage: state.stage, friendName: friendName),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tercihler',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                ),
                TextButton.icon(
                  onPressed: openPreferences,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Düzenle'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final purpose in const [
                  'Yeni arkadaş',
                  'Şimdi sohbet',
                  'Kahve',
                  'Bu akşam çık',
                  'Sosyalleş',
                ])
                  OrtamChoiceChip(
                    label: purpose,
                    selected: state.purpose == purpose,
                    onSelected: (_) => controller.setPurpose(purpose),
                    accentColor: OrtamColors.duo,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _SettingTile(
              icon: Icons.location_on_outlined,
              label: 'Semt',
              value: neighborhood.name,
              onTap: openPreferences,
            ),
            const SizedBox(height: 8),
            _SettingTile(
              icon: Icons.calendar_month_outlined,
              label: 'Yaş aralığı',
              value: '${state.minimumAge}–${state.maximumAge}',
              onTap: openPreferences,
            ),
            const SizedBox(height: 12),
            const InfoBanner(
              message:
                  'Davet bağlantısını açan arkadaşın duona katılır. Başka bir duo ile eşleşince dört kişilik oda oluşturulur.',
              color: OrtamColors.duo,
            ),
            const SizedBox(height: 14),
            if (state.stage == DuoStage.waitingFriend) ...[
              PrimaryActionButton(
                label: _isInviteBusy
                    ? 'Bağlantı hazırlanıyor...'
                    : 'Davet bağlantısını kopyala',
                icon: Icons.link_rounded,
                onPressed: _isInviteBusy ? null : _copyInvite,
              ),
              const SizedBox(height: 10),
              SecondaryActionButton(
                label: 'Davet durumunu yenile',
                icon: Icons.refresh_rounded,
                color: OrtamColors.duo,
                onPressed: _loadInvite,
              ),
              if (_invite != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Aktif davet kodu: ${_invite!.code}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: OrtamColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ] else if (state.stage == DuoStage.duoReady) ...[
              PrimaryActionButton(
                label: 'Duoyu hazırla',
                icon: Icons.groups_rounded,
                onPressed: controller.startSearch,
              ),
              const SizedBox(height: 10),
              SecondaryActionButton(
                label: 'Yeni davet oluştur',
                icon: Icons.link_rounded,
                color: OrtamColors.duo,
                onPressed: _copyInvite,
              ),
            ] else if (state.stage == DuoStage.searching) ...[
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Column(
                    children: [
                      CircularProgressIndicator(color: OrtamColors.duo),
                      SizedBox(height: 16),
                      Text(
                        'Başka bir duo aranıyor...',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
              ),
              SecondaryActionButton(
                label: 'Aramayı iptal et',
                icon: Icons.close_rounded,
                color: OrtamColors.danger,
                onPressed: controller.reset,
              ),
            ] else if (state.stage == DuoStage.approval) ...[
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: OrtamColors.duo.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: OrtamColors.duo.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.groups_2_outlined,
                        color: OrtamColors.duo, size: 40),
                    const SizedBox(height: 10),
                    const Text(
                      'Dört kişilik eşleşme bulundu',
                      style:
                          TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${state.approvedCount}/${state.requiredApprovalCount} kişi onayladı',
                      style: const TextStyle(color: OrtamColors.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: state.approvedCount / state.requiredApprovalCount,
                      color: OrtamColors.duo,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              PrimaryActionButton(
                label: state.currentUserApproved
                    ? 'Diğer kişiler bekleniyor'
                    : 'Eşleşmeyi onayla',
                icon: state.currentUserApproved
                    ? Icons.schedule_rounded
                    : Icons.check_circle_outline,
                onPressed:
                    state.currentUserApproved ? null : controller.approveMatch,
              ),
              const SizedBox(height: 10),
              SecondaryActionButton(
                label: 'Onayı geri çek ve ayrıl',
                icon: Icons.close_rounded,
                color: OrtamColors.danger,
                onPressed: controller.reset,
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: OrtamColors.duo.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: OrtamColors.duo.withValues(alpha: 0.45),
                  ),
                ),
                child: const Column(
                  children: [
                    Icon(
                      Icons.celebration_rounded,
                      color: OrtamColors.duo,
                      size: 40,
                    ),
                    SizedBox(height: 10),
                    Text(
                      'Duo eşleşmesi hazır',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Dört kişi de odaya katılmayı bekliyor.',
                      style: TextStyle(color: OrtamColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              PrimaryActionButton(
                label: 'Dört kişilik odayı aç',
                icon: Icons.forum_outlined,
                onPressed: openRoom,
              ),
              const SizedBox(height: 10),
              SecondaryActionButton(
                label: 'Yeni duo kur',
                icon: Icons.refresh_rounded,
                color: OrtamColors.duo,
                onPressed: controller.reset,
              ),
            ],
            const SizedBox(height: 14),
            if (state.errorMessage != null) ...[
              Text(
                state.errorMessage!,
                style: const TextStyle(color: OrtamColors.danger),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
            ],
            const _TrustStrip(),
          ],
        ),
      ),
    );
  }
}

class _LobbyCard extends StatelessWidget {
  const _LobbyCard({required this.stage, required this.friendName});

  final DuoStage stage;
  final String friendName;

  @override
  Widget build(BuildContext context) {
    final friendReady = stage != DuoStage.waitingFriend;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            OrtamColors.duo.withValues(alpha: 0.20),
            OrtamColors.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: OrtamColors.duo.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        children: [
          const Text(
            'Duon hazır mı?',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: _MemberStatus(
                  name: 'Sen',
                  subtitle: 'Hazır',
                  ready: true,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Icon(
                  Icons.horizontal_rule_rounded,
                  color: OrtamColors.duo,
                ),
              ),
              Expanded(
                child: _MemberStatus(
                  name: friendReady ? friendName : 'Arkadaşın',
                  subtitle: friendReady ? 'Hazır' : 'Davet bekliyor',
                  ready: friendReady,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MemberStatus extends StatelessWidget {
  const _MemberStatus({
    required this.name,
    required this.subtitle,
    required this.ready,
  });

  final String name;
  final String subtitle;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: OrtamColors.duo.withValues(alpha: ready ? 0.22 : 0.06),
            shape: BoxShape.circle,
            border: Border.all(
              color: OrtamColors.duo.withValues(alpha: 0.65),
            ),
          ),
          child: Icon(
            ready ? Icons.person_rounded : Icons.add_rounded,
            color: OrtamColors.duo,
            size: 31,
          ),
        ),
        const SizedBox(height: 9),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: const TextStyle(color: OrtamColors.duo, fontSize: 11),
        ),
      ],
    );
  }
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(17),
        side: const BorderSide(color: OrtamColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(icon, color: OrtamColors.duo, size: 21),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: OrtamColors.duo,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: OrtamColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrustStrip extends StatelessWidget {
  const _TrustStrip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: OrtamColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OrtamColors.border),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _TrustItem(icon: Icons.shield_outlined, label: 'Güvenli'),
          _TrustItem(icon: Icons.bolt_outlined, label: 'Hızlı'),
          _TrustItem(icon: Icons.swipe_outlined, label: 'Kaydırma yok'),
        ],
      ),
    );
  }
}

class _TrustItem extends StatelessWidget {
  const _TrustItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: OrtamColors.textSecondary),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}
