enum SingleStage { idle, searching, candidate, approval, room }

class SingleFlowState {
  const SingleFlowState({
    this.stage = SingleStage.idle,
    this.purpose = 'Şimdi sohbet',
    this.verifiedOnly = true,
    this.minimumAge = 18,
    this.maximumAge = 27,
    this.maximumDistanceKm = 8,
    this.neighborhoodId = 'konyaalti',
    this.isLiveMode = false,
    this.matchId,
    this.candidateId,
    this.candidateName,
    this.tasteCompatibilityScore,
    this.tasteConfidence = 0,
    this.conversationId,
    this.currentUserApproved = false,
    this.peerApproved = false,
    this.errorMessage,
  });

  final SingleStage stage;
  final String purpose;
  final bool verifiedOnly;
  final int minimumAge;
  final int maximumAge;
  final int maximumDistanceKm;
  final String neighborhoodId;
  final bool isLiveMode;
  final String? matchId;
  final String? candidateId;
  final String? candidateName;
  final double? tasteCompatibilityScore;
  final double tasteConfidence;
  final String? conversationId;
  final bool currentUserApproved;
  final bool peerApproved;
  final String? errorMessage;

  bool get bothApproved => currentUserApproved && peerApproved;

  SingleFlowState copyWith({
    SingleStage? stage,
    String? purpose,
    bool? verifiedOnly,
    int? minimumAge,
    int? maximumAge,
    int? maximumDistanceKm,
    String? neighborhoodId,
    bool? isLiveMode,
    String? matchId,
    String? candidateId,
    String? candidateName,
    double? tasteCompatibilityScore,
    double? tasteConfidence,
    String? conversationId,
    bool clearMatch = false,
    bool clearTaste = false,
    bool? currentUserApproved,
    bool? peerApproved,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SingleFlowState(
      stage: stage ?? this.stage,
      purpose: purpose ?? this.purpose,
      verifiedOnly: verifiedOnly ?? this.verifiedOnly,
      minimumAge: minimumAge ?? this.minimumAge,
      maximumAge: maximumAge ?? this.maximumAge,
      maximumDistanceKm: maximumDistanceKm ?? this.maximumDistanceKm,
      neighborhoodId: neighborhoodId ?? this.neighborhoodId,
      isLiveMode: isLiveMode ?? this.isLiveMode,
      matchId: clearMatch ? null : matchId ?? this.matchId,
      candidateId: clearMatch ? null : candidateId ?? this.candidateId,
      candidateName: clearMatch ? null : candidateName ?? this.candidateName,
      tasteCompatibilityScore: clearMatch || clearTaste
          ? null
          : tasteCompatibilityScore ?? this.tasteCompatibilityScore,
      tasteConfidence: clearMatch || clearTaste
          ? 0
          : tasteConfidence ?? this.tasteConfidence,
      conversationId: clearMatch ? null : conversationId ?? this.conversationId,
      currentUserApproved: currentUserApproved ?? this.currentUserApproved,
      peerApproved: peerApproved ?? this.peerApproved,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}
