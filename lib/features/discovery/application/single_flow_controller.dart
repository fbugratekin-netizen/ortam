import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/discovery/data/live_single_match_approval_store.dart';
import 'package:ortam_app/features/discovery/domain/single_flow_state.dart';
import 'package:ortam_app/features/profile/data/local_discovery_preferences_store.dart';
import 'package:uuid/uuid.dart';

final singleFlowProvider =
    StateNotifierProvider.autoDispose<SingleFlowController, SingleFlowState>(
  (ref) => SingleFlowController(loadSavedPreferences: true),
);

class SingleFlowController extends StateNotifier<SingleFlowState> {
  SingleFlowController({bool loadSavedPreferences = false})
      : super(const SingleFlowState()) {
    if (loadSavedPreferences) {
      unawaited(refreshSavedPreferences());
    }
  }

  static const _uuid = Uuid();
  Timer? _timer;
  Timer? _approvalExpiryTimer;
  StreamSubscription<SingleSearchSnapshot?>? _searchSubscription;
  StreamSubscription<SingleMatchApprovalSnapshot>? _approvalSubscription;
  int _searchGeneration = 0;

  Future<void> refreshSavedPreferences() async {
    final saved = await LocalDiscoveryPreferencesStore.load();
    final liveMode = await BackendMode.isLive();
    if (!mounted || state.stage != SingleStage.idle) return;

    state = state.copyWith(
      purpose: saved.purpose,
      verifiedOnly: saved.verifiedOnly,
      minimumAge: saved.minimumAge,
      maximumAge: saved.maximumAge,
      maximumDistanceKm: saved.maximumDistanceKm,
      neighborhoodId: saved.neighborhoodId,
      isLiveMode: liveMode,
    );
  }

  void setPurpose(String value) {
    if (state.stage != SingleStage.idle) return;
    state = state.copyWith(purpose: value);
  }

  void setVerifiedOnly(bool value) {
    if (state.stage != SingleStage.idle) return;
    state = state.copyWith(verifiedOnly: value);
  }

  void startSearch() {
    final generation = ++_searchGeneration;
    final wasLive = state.isLiveMode;
    final previousStage = state.stage;

    _cancelTimers();
    state = state.copyWith(
      stage: SingleStage.searching,
      clearMatch: true,
      currentUserApproved: false,
      peerApproved: false,
      clearError: true,
    );

    if (!wasLive) {
      _startDemoSearch(generation);
      return;
    }

    unawaited(
      _startLiveSearch(
        generation: generation,
        previousStage: previousStage,
      ),
    );
  }

  void _startDemoSearch(int generation) {
    final matchId = _uuid.v4();
    _timer = Timer(const Duration(seconds: 2), () {
      if (!_isCurrentSearch(generation) ||
          state.stage != SingleStage.searching) {
        return;
      }
      state = state.copyWith(
        stage: SingleStage.candidate,
        matchId: matchId,
        candidateId: 'lara',
        candidateName: 'Demo profil',
      );
    });
  }

  Future<void> _startLiveSearch({
    required int generation,
    required SingleStage previousStage,
  }) async {
    await _approvalSubscription?.cancel();
    _approvalSubscription = null;
    if (!_isCurrentSearch(generation)) return;

    await _searchSubscription?.cancel();
    _searchSubscription = null;
    if (!_isCurrentSearch(generation)) return;

    if (previousStage != SingleStage.idle) {
      try {
        await LiveSingleMatchApprovalStore.cancelSearch();
      } catch (_) {
        // Starting a fresh search is still allowed if no previous queue row exists.
      }
      if (!_isCurrentSearch(generation)) return;
    }

    try {
      final snapshot = await LiveSingleMatchApprovalStore.startSearch(
        purpose: state.purpose,
        minimumAge: state.minimumAge,
        maximumAge: state.maximumAge,
        maximumDistanceKm: state.maximumDistanceKm,
        verifiedOnly: state.verifiedOnly,
        neighborhoodId: state.neighborhoodId,
      );
      if (!_isCurrentSearch(generation)) return;
      _applySearchSnapshot(snapshot);
      _searchSubscription = LiveSingleMatchApprovalStore.watchSearch().listen(
        (snapshot) {
          if (_isCurrentSearch(generation)) {
            _applySearchSnapshot(snapshot);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!_isCurrentSearch(generation) ||
              state.stage == SingleStage.room) {
            return;
          }
          state = state.copyWith(
            errorMessage: 'Eşleşme bağlantısı kesildi. Tekrar dene.',
          );
        },
      );
    } catch (error) {
      if (!_isCurrentSearch(generation)) return;
      state = state.copyWith(
        stage: SingleStage.idle,
        clearMatch: true,
        errorMessage: _friendlyError(error),
      );
    }
  }

  bool _isCurrentSearch(int generation) {
    return mounted && _searchGeneration == generation;
  }

  void _applySearchSnapshot(SingleSearchSnapshot? snapshot) {
    if (!mounted || snapshot == null || state.stage == SingleStage.room) return;
    switch (snapshot.status) {
      case SingleSearchStatus.waiting:
        if (state.stage == SingleStage.approval ||
            state.stage == SingleStage.candidate) {
          state = state.copyWith(
            stage: SingleStage.searching,
            clearMatch: true,
            currentUserApproved: false,
            peerApproved: false,
            errorMessage: 'Karşı taraf eşleşmeden ayrıldı. Yeni biri aranıyor.',
          );
        }
        return;
      case SingleSearchStatus.matched:
      case SingleSearchStatus.ready:
        if (!snapshot.hasCandidate) return;
        final sameMatch = state.matchId == snapshot.matchId;
        if (sameMatch && state.stage == SingleStage.approval) return;
        state = state.copyWith(
          stage: SingleStage.candidate,
          matchId: snapshot.matchId,
          candidateId: snapshot.participantId,
          candidateName: snapshot.participantName,
          currentUserApproved: false,
          peerApproved: false,
          clearTaste: true,
          clearError: true,
        );
        unawaited(
          _loadTasteSimilarity(
            candidateId: snapshot.participantId!,
            matchId: snapshot.matchId!,
          ),
        );
        return;
      case SingleSearchStatus.cancelled:
        if (state.stage != SingleStage.idle) {
          state = state.copyWith(
            stage: SingleStage.idle,
            clearMatch: true,
            currentUserApproved: false,
            peerApproved: false,
          );
        }
        return;
    }
  }

  Future<void> _loadTasteSimilarity({
    required String candidateId,
    required String matchId,
  }) async {
    try {
      final similarity =
          await LiveSingleMatchApprovalStore.loadTasteSimilarity(candidateId);
      if (!mounted || state.matchId != matchId || similarity == null) return;
      state = state.copyWith(
        tasteCompatibilityScore: similarity.overallScore,
        tasteConfidence: similarity.confidence,
      );
    } catch (_) {
      // Similarity is optional. A network or sparse-data failure must never
      // invent a score or prevent the base candidate from being shown.
    }
  }

  void skipCandidate() {
    startSearch();
  }

  void approveCandidate() {
    unawaited(_approveCandidate());
  }

  Future<void> _approveCandidate() async {
    if (state.stage != SingleStage.candidate || state.currentUserApproved) {
      return;
    }
    final matchId = state.matchId;
    if (matchId == null || matchId.isEmpty) return;

    _timer?.cancel();
    state = state.copyWith(
      stage: SingleStage.approval,
      currentUserApproved: true,
      peerApproved: false,
      clearError: true,
    );
    _startApprovalExpiry();

    if (!state.isLiveMode) {
      _timer = Timer(const Duration(seconds: 2), () {
        if (!mounted || state.stage != SingleStage.approval) return;
        state = state.copyWith(peerApproved: true);
      });
      return;
    }

    try {
      final initial = await LiveSingleMatchApprovalStore.approve(matchId);
      if (!mounted || state.matchId != matchId) return;
      _applyApprovalSnapshot(initial);
      await _approvalSubscription?.cancel();
      _approvalSubscription =
          LiveSingleMatchApprovalStore.watchApproval(matchId)
              .listen(_applyApprovalSnapshot, onError: (_) {});
    } catch (error) {
      if (!mounted || state.matchId != matchId) return;
      state = state.copyWith(
        stage: SingleStage.candidate,
        currentUserApproved: false,
        peerApproved: false,
        errorMessage: _friendlyError(error),
      );
    }
  }

  void _applyApprovalSnapshot(SingleMatchApprovalSnapshot snapshot) {
    if (!mounted || state.stage != SingleStage.approval) return;
    state = state.copyWith(
      currentUserApproved: snapshot.currentUserApproved,
      peerApproved: snapshot.peerApproved,
      conversationId: snapshot.conversationId,
    );
  }

  void openApprovedRoom() {
    unawaited(_openApprovedRoom());
  }

  Future<void> _openApprovedRoom() async {
    if (state.stage != SingleStage.approval || !state.bothApproved) return;
    final matchId = state.matchId;
    if (matchId == null) return;
    if (state.isLiveMode) {
      try {
        final verified =
            await LiveSingleMatchApprovalStore.openConversation(matchId);
        if (!mounted || state.matchId != matchId) return;
        state = state.copyWith(conversationId: verified.conversationId);
      } catch (error) {
        if (mounted) {
          state = state.copyWith(errorMessage: _friendlyError(error));
        }
        return;
      }
    }
    _cancelTimers();
    state = state.copyWith(stage: SingleStage.room);
  }

  void cancelApproval() {
    startSearch();
  }

  void reset() {
    _searchGeneration++;
    final live = state.isLiveMode;
    _cancelTimers();
    unawaited(_searchSubscription?.cancel());
    unawaited(_approvalSubscription?.cancel());
    _searchSubscription = null;
    _approvalSubscription = null;
    if (live) {
      unawaited(LiveSingleMatchApprovalStore.cancelSearch());
    }
    state = state.copyWith(
      stage: SingleStage.idle,
      clearMatch: true,
      currentUserApproved: false,
      peerApproved: false,
      clearError: true,
    );
  }

  void _startApprovalExpiry() {
    _approvalExpiryTimer?.cancel();
    _approvalExpiryTimer = Timer(const Duration(minutes: 2), () {
      if (!mounted || state.stage != SingleStage.approval) return;
      reset();
    });
  }

  void _cancelTimers() {
    _timer?.cancel();
    _approvalExpiryTimer?.cancel();
    _timer = null;
    _approvalExpiryTimer = null;
  }

  String _friendlyError(Object error) {
    final text = error.toString().replaceFirst('Bad state: ', '');
    if (text.contains('taste_candidate_not_found')) {
      return 'Seçtiğin zevk uyumu için şu anda uygun biri bulunamadı.';
    }
    if (text.contains('candidate_not_found')) {
      return 'Şu anda tercihlerine uygun biri bulunamadı.';
    }
    if (text.contains('match_approval_expired')) {
      return 'Karşılıklı onay süresi doldu. Yeni birini ara.';
    }
    return text;
  }

  @override
  void dispose() {
    _searchGeneration++;
    _cancelTimers();
    unawaited(_searchSubscription?.cancel());
    unawaited(_approvalSubscription?.cancel());
    super.dispose();
  }
}
