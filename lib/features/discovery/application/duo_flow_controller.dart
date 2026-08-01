import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/discovery/data/live_duo_match_store.dart';
import 'package:ortam_app/features/discovery/domain/duo_flow_state.dart';
import 'package:ortam_app/features/profile/data/local_discovery_preferences_store.dart';

final duoFlowProvider =
    StateNotifierProvider.autoDispose<DuoFlowController, DuoFlowState>(
  (ref) => DuoFlowController(loadSavedPreferences: true),
);

class DuoFlowController extends StateNotifier<DuoFlowState> {
  DuoFlowController({bool loadSavedPreferences = false})
      : super(const DuoFlowState()) {
    if (loadSavedPreferences) {
      unawaited(refreshSavedPreferences());
    }
  }

  Timer? _timer;
  StreamSubscription<DuoMatchSnapshot?>? _queueSubscription;
  StreamSubscription<DuoMatchSnapshot>? _approvalSubscription;
  bool _starting = false;

  Future<void> refreshSavedPreferences() async {
    final saved = await LocalDiscoveryPreferencesStore.load();
    final live = await BackendMode.isLive();
    if (!mounted ||
        (state.stage != DuoStage.waitingFriend &&
            state.stage != DuoStage.duoReady)) {
      return;
    }
    state = state.copyWith(
      purpose: saved.purpose,
      minimumAge: saved.minimumAge,
      maximumAge: saved.maximumAge,
      neighborhoodId: saved.neighborhoodId,
      maximumDistanceKm: saved.maximumDistanceKm,
      verifiedOnly: saved.verifiedOnly,
      isLiveMode: live,
    );
  }

  void attachLobby(String? lobbyId, {required bool accepted}) {
    if (!mounted) return;
    state = state.copyWith(
      lobbyId: lobbyId,
      stage: accepted ? DuoStage.duoReady : DuoStage.waitingFriend,
      clearError: true,
    );
  }

  void setPurpose(String value) {
    if (state.stage == DuoStage.waitingFriend ||
        state.stage == DuoStage.duoReady) {
      state = state.copyWith(purpose: value);
    }
  }

  void simulateFriendJoined() =>
      state = state.copyWith(stage: DuoStage.duoReady);

  void startSearch() => unawaited(_startSearch());

  Future<void> _startSearch() async {
    if (_starting) return;
    if (!state.isLiveMode) {
      _timer?.cancel();
      state = state.copyWith(stage: DuoStage.searching);
      _timer = Timer(const Duration(seconds: 2), () {
        if (mounted) state = state.copyWith(stage: DuoStage.matched);
      });
      return;
    }
    final lobbyId = state.lobbyId;
    if (lobbyId == null || lobbyId.isEmpty) {
      state =
          state.copyWith(errorMessage: 'Önce arkadaşınla geçerli bir Duo kur.');
      return;
    }
    _starting = true;
    state = state.copyWith(
        stage: DuoStage.searching, clearMatch: true, clearError: true);
    try {
      await LiveDuoMatchStore.setReady(lobbyId, true);
      await _attemptStart(lobbyId);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 2), (_) {
        unawaited(_pollAndStart(lobbyId));
      });
    } catch (error) {
      state = state.copyWith(
          stage: DuoStage.duoReady, errorMessage: _friendly(error));
    } finally {
      _starting = false;
    }
  }

  Future<void> _pollAndStart(String lobbyId) async {
    if (!mounted || state.stage != DuoStage.searching || _starting) return;
    final lobby = await LiveDuoMatchStore.loadLobby(lobbyId);
    if (lobby?.status == 'matched' || lobby?.status == 'ready') {
      _apply(lobby!);
      return;
    }
    if ((lobby?.readyCount ?? 0) == 2) await _attemptStart(lobbyId);
  }

  Future<void> _attemptStart(String lobbyId) async {
    try {
      final snapshot = await LiveDuoMatchStore.start(
        lobbyId: lobbyId,
        purpose: state.purpose,
        minimumAge: state.minimumAge,
        maximumAge: state.maximumAge,
        maximumDistanceKm: state.maximumDistanceKm,
        verifiedOnly: state.verifiedOnly,
        neighborhoodSlug: state.neighborhoodId,
      );
      _apply(snapshot);
      await _queueSubscription?.cancel();
      _queueSubscription =
          LiveDuoMatchStore.watchQueue(lobbyId).listen((value) {
        if (value != null) _apply(value);
      });
    } catch (error) {
      if (!error.toString().contains('duo_not_ready')) rethrow;
    }
  }

  void _apply(DuoMatchSnapshot snapshot) {
    if (!mounted) return;
    if (snapshot.status == 'matched' && snapshot.matchId != null) {
      _timer?.cancel();
      state = state.copyWith(
          stage: DuoStage.approval,
          matchId: snapshot.matchId,
          conversationId: snapshot.conversationId);
      _timer = Timer(const Duration(minutes: 3), () {
        unawaited(_expireApproval());
      });
      _watchApprovals(snapshot.matchId!);
    } else if (snapshot.status == 'ready' && snapshot.conversationId != null) {
      _timer?.cancel();
      state = state.copyWith(
          stage: DuoStage.matched,
          conversationId: snapshot.conversationId,
          approvedCount: 4);
    } else if (snapshot.status == 'cancelled') {
      state = state.copyWith(stage: DuoStage.duoReady, clearMatch: true);
    }
  }

  void approveMatch() => unawaited(_approveMatch());
  Future<void> _approveMatch() async {
    final matchId = state.matchId;
    if (matchId == null || state.currentUserApproved) return;
    try {
      final snapshot = await LiveDuoMatchStore.approve(matchId);
      if (!mounted || state.matchId != matchId) return;
      state = state.copyWith(
          currentUserApproved: true,
          approvedCount: snapshot.approvedCount,
          requiredApprovalCount: snapshot.requiredCount,
          conversationId: snapshot.conversationId);
      if (snapshot.conversationId != null) {
        state = state.copyWith(stage: DuoStage.matched);
      }
    } catch (error) {
      if (mounted) state = state.copyWith(errorMessage: _friendly(error));
    }
  }

  void _watchApprovals(String matchId) {
    unawaited(_approvalSubscription?.cancel());
    _approvalSubscription =
        LiveDuoMatchStore.watchApprovals(matchId).listen((snapshot) {
      if (!mounted || state.matchId != matchId) return;
      state = state.copyWith(
          approvedCount: snapshot.approvedCount,
          requiredApprovalCount: snapshot.requiredCount);
      if (snapshot.approvedCount == snapshot.requiredCount) {
        unawaited(_refreshReadyConversation());
      }
    });
  }

  Future<void> _refreshReadyConversation() async {
    final lobbyId = state.lobbyId;
    if (lobbyId == null) return;
    final snapshot = await LiveDuoMatchStore.loadLobby(lobbyId);
    if (snapshot?.conversationId != null && mounted) {
      state = state.copyWith(
          stage: DuoStage.matched,
          conversationId: snapshot!.conversationId,
          approvedCount: 4);
    }
  }

  Future<void> _expireApproval() async {
    if (!mounted || state.stage != DuoStage.approval) return;
    await _reset();
    if (mounted) {
      state = state.copyWith(
        errorMessage: 'Dört kişilik onay süresi doldu. Yeniden ara.',
      );
    }
  }

  void reset() {
    if (!state.isLiveMode) {
      _timer?.cancel();
      state = state.copyWith(
        stage:
            state.lobbyId == null ? DuoStage.waitingFriend : DuoStage.duoReady,
        clearMatch: true,
        clearError: true,
      );
      return;
    }
    unawaited(_reset());
  }

  Future<void> _reset() async {
    _timer?.cancel();
    await _queueSubscription?.cancel();
    await _approvalSubscription?.cancel();
    _queueSubscription = null;
    _approvalSubscription = null;
    final lobbyId = state.lobbyId;
    if (state.isLiveMode && lobbyId != null) {
      try {
        await LiveDuoMatchStore.setReady(lobbyId, false);
      } catch (_) {}
    }
    if (mounted) {
      state = state.copyWith(
          stage: lobbyId == null ? DuoStage.waitingFriend : DuoStage.duoReady,
          clearMatch: true,
          clearError: true);
    }
  }

  String _friendly(Object error) {
    final value = error.toString();
    if (value.contains('duo_approval_expired')) {
      return 'Dört kişilik onay süresi doldu. Yeniden ara.';
    }
    if (value.contains('duo_not_ready')) {
      return 'Arkadaşının da Duo için hazır olması gerekiyor.';
    }
    return value.replaceFirst('Bad state: ', '');
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_queueSubscription?.cancel());
    unawaited(_approvalSubscription?.cancel());
    super.dispose();
  }
}
