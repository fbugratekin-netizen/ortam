enum DuoStage { waitingFriend, duoReady, searching, approval, matched }

class DuoFlowState {
  const DuoFlowState({
    this.stage = DuoStage.waitingFriend,
    this.purpose = 'Yeni arkadaş',
    this.minimumAge = 18,
    this.maximumAge = 27,
    this.neighborhoodId = 'konyaalti',
    this.maximumDistanceKm = 8,
    this.verifiedOnly = true,
    this.isLiveMode = false,
    this.lobbyId,
    this.matchId,
    this.conversationId,
    this.approvedCount = 0,
    this.requiredApprovalCount = 4,
    this.currentUserApproved = false,
    this.errorMessage,
  });

  final DuoStage stage;
  final String purpose;
  final int minimumAge;
  final int maximumAge;
  final String neighborhoodId;
  final int maximumDistanceKm;
  final bool verifiedOnly;
  final bool isLiveMode;
  final String? lobbyId;
  final String? matchId;
  final String? conversationId;
  final int approvedCount;
  final int requiredApprovalCount;
  final bool currentUserApproved;
  final String? errorMessage;

  DuoFlowState copyWith({
    DuoStage? stage,
    String? purpose,
    int? minimumAge,
    int? maximumAge,
    String? neighborhoodId,
    int? maximumDistanceKm,
    bool? verifiedOnly,
    bool? isLiveMode,
    String? lobbyId,
    String? matchId,
    String? conversationId,
    int? approvedCount,
    int? requiredApprovalCount,
    bool? currentUserApproved,
    String? errorMessage,
    bool clearMatch = false,
    bool clearError = false,
  }) {
    return DuoFlowState(
      stage: stage ?? this.stage,
      purpose: purpose ?? this.purpose,
      minimumAge: minimumAge ?? this.minimumAge,
      maximumAge: maximumAge ?? this.maximumAge,
      neighborhoodId: neighborhoodId ?? this.neighborhoodId,
      maximumDistanceKm: maximumDistanceKm ?? this.maximumDistanceKm,
      verifiedOnly: verifiedOnly ?? this.verifiedOnly,
      isLiveMode: isLiveMode ?? this.isLiveMode,
      lobbyId: clearMatch ? null : lobbyId ?? this.lobbyId,
      matchId: clearMatch ? null : matchId ?? this.matchId,
      conversationId: clearMatch ? null : conversationId ?? this.conversationId,
      approvedCount: clearMatch ? 0 : approvedCount ?? this.approvedCount,
      requiredApprovalCount:
          requiredApprovalCount ?? this.requiredApprovalCount,
      currentUserApproved:
          clearMatch ? false : currentUserApproved ?? this.currentUserApproved,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}
