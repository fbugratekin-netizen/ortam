import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/info_banner.dart';
import 'package:ortam_app/core/widgets/ortam_subpage_header.dart';
import 'package:ortam_app/core/widgets/primary_action_button.dart';
import 'package:ortam_app/core/widgets/secondary_action_button.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/discovery/application/single_flow_controller.dart';
import 'package:ortam_app/features/discovery/domain/single_flow_state.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:ortam_app/features/taste/presentation/taste_match_badge.dart';

class SingleModeScreen extends ConsumerWidget {
  const SingleModeScreen({super.key});

  static const purposes = [
    ('Şimdi sohbet', Icons.chat_bubble_outline_rounded, OrtamColors.single),
    ('Kahve', Icons.local_cafe_outlined, OrtamColors.neighborhood),
    ('Yeni arkadaş', Icons.group_outlined, OrtamColors.duo),
    ('Bu akşam çık', Icons.local_bar_outlined, OrtamColors.uni),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(singleFlowProvider);
    final controller = ref.read(singleFlowProvider.notifier);

    Future<void> openPreferences() async {
      await context.push(AppRoutes.preferences);
      await controller.refreshSavedPreferences();
    }

    Future<void> openChat() async {
      final room = await LocalChatStore.ensureSingleRoom(
        participantName: state.candidateName ?? 'Lara',
        participantId: state.candidateId ?? 'lara',
        matchId: state.matchId,
        conversationId: state.conversationId,
      );
      if (context.mounted) {
        await context.push('/chat/room/${room.id}');
      }
    }

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
          children: [
            const OrtamSubpageHeader(
              title: 'Tekli',
              subtitle: '1’e 1 hızlı eşleşme',
              accentColor: OrtamColors.single,
            ),
            const SizedBox(height: 26),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: switch (state.stage) {
                SingleStage.idle => _IdleView(
                    state: state,
                    onPurpose: controller.setPurpose,
                    onVerified: controller.setVerifiedOnly,
                    onStart: controller.startSearch,
                    onOpenPreferences: openPreferences,
                  ),
                SingleStage.searching =>
                  _SearchingView(onCancel: controller.reset),
                SingleStage.candidate => _CandidateView(
                    isLiveMode: state.isLiveMode,
                    candidateName: state.candidateName,
                    tasteCompatibilityScore: state.tasteCompatibilityScore,
                    tasteConfidence: state.tasteConfidence,
                    onSkip: controller.skipCandidate,
                    onAccept: controller.approveCandidate,
                  ),
                SingleStage.approval => _ApprovalView(
                    state: state,
                    onCancel: controller.cancelApproval,
                    onOpenRoom: controller.openApprovedRoom,
                  ),
                SingleStage.room => _RoomView(
                    onOpenChat: openChat,
                    onFinish: controller.reset,
                  ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _IdleView extends StatelessWidget {
  const _IdleView({
    required this.state,
    required this.onPurpose,
    required this.onVerified,
    required this.onStart,
    required this.onOpenPreferences,
  });

  final SingleFlowState state;
  final ValueChanged<String> onPurpose;
  final ValueChanged<bool> onVerified;
  final VoidCallback onStart;
  final VoidCallback onOpenPreferences;

  @override
  Widget build(BuildContext context) {
    final neighborhood = NeighborhoodSeed.neighborhoodById(
      state.neighborhoodId,
    );
    return Column(
      key: const ValueKey('single_idle'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ne arıyorsun?',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: SingleModeScreen.purposes.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.55,
          ),
          itemBuilder: (context, index) {
            final item = SingleModeScreen.purposes[index];
            final selected = item.$1 == state.purpose;
            return Material(
              color: selected
                  ? item.$3.withValues(alpha: 0.10)
                  : OrtamColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: selected ? item.$3 : OrtamColors.border,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => onPurpose(item.$1),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(item.$2, color: item.$3, size: 27),
                      const SizedBox(height: 8),
                      Text(
                        item.$1,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: item.$3,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                'Tercihlerin',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
            ),
            TextButton.icon(
              onPressed: onOpenPreferences,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Düzenle'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _PreferenceCard(
                icon: Icons.groups_rounded,
                label: 'Yaş aralığı',
                value: '${state.minimumAge}–${state.maximumAge}',
                onTap: onOpenPreferences,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PreferenceCard(
                icon: Icons.location_on_rounded,
                label: 'Semt',
                value: neighborhood.name,
                onTap: onOpenPreferences,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _PreferenceCard(
                icon: Icons.near_me_rounded,
                label: 'Mesafe',
                value: '0–${state.maximumDistanceKm} km',
                onTap: onOpenPreferences,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _VerifiedPreferenceCard(
                value: state.verifiedOnly,
                onChanged: onVerified,
                onTap: onOpenPreferences,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (state.errorMessage != null) ...[
          InfoBanner(
            message: state.errorMessage!,
            color: OrtamColors.danger,
          ),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                OrtamColors.single.withValues(alpha: 0.13),
                OrtamColors.surface,
              ],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: OrtamColors.single.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      'Hazırsan seni biriyle eşleştirelim',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  TasteMatchBadge(),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Tahmini bekleme: 12 sn',
                style: TextStyle(color: OrtamColors.single),
              ),
              const SizedBox(height: 16),
              PrimaryActionButton(
                label: 'Eşleşmeye başla',
                icon: Icons.bolt_rounded,
                onPressed: onStart,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const InfoBanner(
          message:
              'Eşleşme önce 10 dakikalık deneme odasıyla başlar. İstediğin anda ayrılabilirsin.',
        ),
      ],
    );
  }
}

class _SearchingView extends StatelessWidget {
  const _SearchingView({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('single_searching'),
      children: [
        const SizedBox(height: 34),
        Container(
          width: 130,
          height: 130,
          decoration: BoxDecoration(
            color: OrtamColors.single.withValues(alpha: 0.08),
            shape: BoxShape.circle,
            border: Border.all(
              color: OrtamColors.single.withValues(alpha: 0.35),
            ),
          ),
          child: const Padding(
            padding: EdgeInsets.all(42),
            child: CircularProgressIndicator(
              color: OrtamColors.single,
              strokeWidth: 3,
            ),
          ),
        ),
        const SizedBox(height: 26),
        const Text(
          'Yakınında biri aranıyor',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        const Text(
          'Tercihlerine uygun doğrulanmış profilleri tarıyoruz.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: OrtamColors.textSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 28),
        SecondaryActionButton(
          label: 'Aramayı iptal et',
          icon: Icons.close_rounded,
          color: OrtamColors.danger,
          onPressed: onCancel,
        ),
      ],
    );
  }
}

class _CandidateView extends StatelessWidget {
  const _CandidateView({
    required this.isLiveMode,
    required this.candidateName,
    required this.tasteCompatibilityScore,
    required this.tasteConfidence,
    required this.onSkip,
    required this.onAccept,
  });

  final bool isLiveMode;
  final String? candidateName;
  final double? tasteCompatibilityScore;
  final double tasteConfidence;
  final VoidCallback onSkip;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('single_candidate'),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: OrtamColors.surface,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: OrtamColors.single.withValues(alpha: 0.5),
            ),
          ),
          child: Column(
            children: [
              const CircleAvatar(
                radius: 48,
                backgroundColor: OrtamColors.surfaceRaised,
                child: Icon(
                  Icons.person_rounded,
                  size: 54,
                  color: OrtamColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    candidateName ??
                        (isLiveMode ? 'Uygun profil bulundu' : 'Demo profil'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.verified_rounded,
                    color: OrtamColors.single,
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (tasteCompatibilityScore != null && tasteConfidence >= 35) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: OrtamColors.warning.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: OrtamColors.warning.withValues(alpha: .4),
                    ),
                  ),
                  child: Text(
                    'Zevk uyumu • %${tasteCompatibilityScore!.round()}',
                    style: const TextStyle(
                      color: OrtamColors.warning,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                isLiveMode
                    ? 'Kimlik, yaş ve profil bilgileri sohbet açılırken sunucudan doğrulanır.'
                    : 'Demo modunda eşleşme yalnız bu cihazda çalışır.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: OrtamColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PrimaryActionButton(
          label: 'Deneme odasını aç',
          icon: Icons.chat_bubble_rounded,
          onPressed: onAccept,
        ),
        const SizedBox(height: 10),
        SecondaryActionButton(
          label: 'Başka birini ara',
          icon: Icons.refresh_rounded,
          color: OrtamColors.textSecondary,
          onPressed: onSkip,
        ),
      ],
    );
  }
}

class _ApprovalView extends StatelessWidget {
  const _ApprovalView({
    required this.state,
    required this.onCancel,
    required this.onOpenRoom,
  });

  final SingleFlowState state;
  final VoidCallback onCancel;
  final VoidCallback onOpenRoom;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('single_approval'),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                OrtamColors.single.withValues(alpha: 0.15),
                OrtamColors.surface,
              ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: OrtamColors.single.withValues(alpha: 0.48),
            ),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.handshake_outlined,
                color: OrtamColors.single,
                size: 42,
              ),
              const SizedBox(height: 12),
              const Text(
                'Sohbet için iki tarafın da onayı gerekli',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 18),
              const _ApprovalRow(
                label: 'Sen',
                approved: true,
                waitingText: '',
              ),
              const SizedBox(height: 10),
              _ApprovalRow(
                label: 'Karşı taraf',
                approved: state.peerApproved,
                waitingText: state.isLiveMode
                    ? 'Onay bekleniyor'
                    : 'Demo Realtime onayı bekleniyor',
              ),
              const SizedBox(height: 14),
              Text(
                state.bothApproved
                    ? 'İkiniz de onay verdiniz. Sohbet odasını artık açabilirsin.'
                    : 'Senin onayın gönderildi. Karşı taraf onay verene kadar sohbet açılmaz.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: state.bothApproved
                      ? OrtamColors.single
                      : OrtamColors.textSecondary,
                  height: 1.4,
                  fontWeight:
                      state.bothApproved ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PrimaryActionButton(
          label: state.bothApproved
              ? 'Sohbet odasını aç'
              : 'Karşı tarafın onayı bekleniyor',
          icon: state.bothApproved
              ? Icons.chat_bubble_rounded
              : Icons.hourglass_top_rounded,
          onPressed: state.bothApproved ? onOpenRoom : null,
        ),
        const SizedBox(height: 10),
        SecondaryActionButton(
          label: 'Onayı iptal et ve başka birini ara',
          icon: Icons.refresh_rounded,
          color: OrtamColors.textSecondary,
          onPressed: onCancel,
        ),
      ],
    );
  }
}

class _ApprovalRow extends StatelessWidget {
  const _ApprovalRow({
    required this.label,
    required this.approved,
    required this.waitingText,
  });

  final String label;
  final bool approved;
  final String waitingText;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: approved
            ? OrtamColors.single.withValues(alpha: 0.10)
            : OrtamColors.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: approved
              ? OrtamColors.single.withValues(alpha: 0.45)
              : OrtamColors.border,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
          if (!approved && waitingText.isNotEmpty)
            Flexible(
              child: Text(
                waitingText,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: OrtamColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ),
          const SizedBox(width: 8),
          Icon(
            approved ? Icons.check_circle_rounded : Icons.schedule_rounded,
            color: approved ? OrtamColors.single : OrtamColors.textMuted,
          ),
        ],
      ),
    );
  }
}

class _RoomView extends StatelessWidget {
  const _RoomView({required this.onOpenChat, required this.onFinish});

  final VoidCallback onOpenChat;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('single_room'),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                OrtamColors.single.withValues(alpha: 0.16),
                OrtamColors.surface,
              ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: OrtamColors.single.withValues(alpha: 0.45),
            ),
          ),
          child: const Column(
            children: [
              Icon(
                Icons.bolt_rounded,
                color: OrtamColors.single,
                size: 42,
              ),
              SizedBox(height: 12),
              Text(
                'Deneme odası hazır',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              SizedBox(height: 8),
              Text('09:58 kaldı', style: TextStyle(color: OrtamColors.single)),
              SizedBox(height: 12),
              Text(
                'İkiniz de devam etmek isterseniz sohbet kalıcı olur.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: OrtamColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PrimaryActionButton(
          label: 'Sohbete gir',
          icon: Icons.chat_bubble_outline_rounded,
          onPressed: onOpenChat,
        ),
        const SizedBox(height: 10),
        SecondaryActionButton(
          label: 'Eşleşmeyi bitir',
          icon: Icons.close_rounded,
          color: OrtamColors.danger,
          onPressed: onFinish,
        ),
      ],
    );
  }
}

class _PreferenceCard extends StatelessWidget {
  const _PreferenceCard({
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
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: OrtamColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 80,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, color: OrtamColors.single),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: OrtamColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: OrtamColors.textMuted,
                  size: 19,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VerifiedPreferenceCard extends StatelessWidget {
  const _VerifiedPreferenceCard({
    required this.value,
    required this.onChanged,
    required this.onTap,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: OrtamColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 80,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Icon(
                  Icons.verified_user_rounded,
                  color: OrtamColors.single,
                ),
                const SizedBox(width: 7),
                const Expanded(
                  child: Text(
                    'Doğrulanmış\nprofiller',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                ),
                Switch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
