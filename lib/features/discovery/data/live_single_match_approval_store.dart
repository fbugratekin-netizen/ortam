import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';

enum SingleSearchStatus { waiting, matched, ready, cancelled }

class SingleSearchSnapshot {
  const SingleSearchSnapshot({
    required this.status,
    this.matchId,
    this.participantId,
    this.participantName,
  });

  final SingleSearchStatus status;
  final String? matchId;
  final String? participantId;
  final String? participantName;

  bool get hasCandidate =>
      (status == SingleSearchStatus.matched ||
          status == SingleSearchStatus.ready) &&
      matchId != null &&
      participantId != null;
}

class SingleMatchApprovalSnapshot {
  const SingleMatchApprovalSnapshot({
    required this.currentUserApproved,
    required this.peerApproved,
    this.conversationId,
  });

  final bool currentUserApproved;
  final bool peerApproved;
  final String? conversationId;

  bool get bothApproved => currentUserApproved && peerApproved;
}

class TasteSimilaritySnapshot {
  const TasteSimilaritySnapshot({
    required this.confidence,
    this.overallScore,
  });

  final double? overallScore;
  final double confidence;

  bool get isReliable => overallScore != null && confidence >= 35;
}

abstract final class LiveSingleMatchApprovalStore {
  static Future<TasteSimilaritySnapshot?> loadTasteSimilarity(
    String userId,
  ) async {
    final raw = await BackendMode.client.rpc(
      'get_my_taste_similarity',
      params: {'target_user_id': userId},
    );
    final row = _firstRow(raw);
    if (row.isEmpty) return null;
    return TasteSimilaritySnapshot(
      overallScore: (row['overall_score'] as num?)?.toDouble(),
      confidence: (row['confidence'] as num?)?.toDouble() ?? 0,
    );
  }

  static Future<SingleSearchSnapshot> startSearch({
    required String purpose,
    required int minimumAge,
    required int maximumAge,
    required int maximumDistanceKm,
    required bool verifiedOnly,
    String? neighborhoodId,
  }) async {
    final resolvedNeighborhoodId = await _resolveNeighborhoodId(neighborhoodId);
    final raw = await BackendMode.client.rpc(
      'start_single_search',
      params: {
        'target_purpose': purpose,
        'target_min_age': minimumAge,
        'target_max_age': maximumAge,
        'target_max_distance_km': maximumDistanceKm,
        'target_verified_only': verifiedOnly,
        'target_neighborhood_id': resolvedNeighborhoodId,
      },
    );
    return _searchSnapshotFrom(_firstRow(raw));
  }

  static Future<SingleSearchSnapshot?> loadSearchState() async {
    final raw = await BackendMode.client.rpc('get_single_search_state');
    final row = _firstRow(raw);
    if (row.isEmpty) return null;
    return _searchSnapshotFrom(row);
  }

  static Stream<SingleSearchSnapshot?> watchSearch() {
    final currentUserId = BackendMode.currentUserId;
    return BackendMode.client
        .from('single_search_queue')
        .stream(primaryKey: ['user_id'])
        .eq('user_id', currentUserId)
        .map((rows) {
          if (rows.isEmpty) return null;
          return _searchSnapshotFrom(
            Map<String, Object?>.from(rows.first),
          );
        });
  }

  static Future<SingleMatchApprovalSnapshot> approve(String matchId) async {
    final raw = await BackendMode.client.rpc(
      'approve_single_match',
      params: {'target_match_id': matchId},
    );
    return _approvalSnapshotFrom(_firstRow(raw));
  }

  static Stream<SingleMatchApprovalSnapshot> watchApproval(String matchId) {
    final currentUserId = BackendMode.currentUserId;
    return BackendMode.client
        .from('single_match_approvals')
        .stream(primaryKey: ['match_id'])
        .eq('match_id', matchId)
        .map((rows) {
          if (rows.isEmpty) {
            return const SingleMatchApprovalSnapshot(
              currentUserApproved: false,
              peerApproved: false,
            );
          }
          final row = rows.first;
          final isA = row['user_a_id'] == currentUserId;
          return SingleMatchApprovalSnapshot(
            currentUserApproved: (isA
                    ? row['user_a_approved']
                    : row['user_b_approved']) as bool? ??
                false,
            peerApproved: (isA
                    ? row['user_b_approved']
                    : row['user_a_approved']) as bool? ??
                false,
            conversationId: row['conversation_id'] as String?,
          );
        });
  }

  static Future<void> cancelSearch() async {
    await BackendMode.client.rpc('cancel_single_search');
  }

  static Future<SingleMatchApprovalSnapshot> openConversation(
    String matchId,
  ) async {
    final raw = await BackendMode.client.rpc(
      'open_approved_single_conversation',
      params: {'target_match_id': matchId},
    );
    final row = _firstRow(raw);
    final conversationId = BackendParsers.string(row['conversation_id']);
    if (conversationId.isEmpty) {
      throw StateError('mutual_approval_required');
    }
    return SingleMatchApprovalSnapshot(
      currentUserApproved: true,
      peerApproved: true,
      conversationId: conversationId,
    );
  }

  static Future<void> cancelMatch(String matchId) async {
    await BackendMode.client.rpc(
      'cancel_single_match',
      params: {'target_match_id': matchId},
    );
  }

  static SingleSearchSnapshot _searchSnapshotFrom(
    Map<String, Object?> row,
  ) {
    final rawStatus = BackendParsers.string(
      row['search_status'] ?? row['status'],
      'waiting',
    );
    final status = SingleSearchStatus.values.firstWhere(
      (item) => item.name == rawStatus,
      orElse: () => SingleSearchStatus.waiting,
    );
    final matchId = BackendParsers.string(row['match_id']);
    final participantId = BackendParsers.string(
      row['participant_id'] ?? row['candidate_id'],
    );
    final participantName = BackendParsers.string(
      row['participant_name'] ?? row['candidate_name'],
    );
    return SingleSearchSnapshot(
      status: status,
      matchId: matchId.isEmpty ? null : matchId,
      participantId: participantId.isEmpty ? null : participantId,
      participantName: participantName.isEmpty ? null : participantName,
    );
  }

  static SingleMatchApprovalSnapshot _approvalSnapshotFrom(
    Map<String, Object?> row,
  ) {
    final conversationId = BackendParsers.string(row['conversation_id']);
    return SingleMatchApprovalSnapshot(
      currentUserApproved: BackendParsers.boolean(row['current_user_approved']),
      peerApproved: BackendParsers.boolean(row['peer_approved']),
      conversationId: conversationId.isEmpty ? null : conversationId,
    );
  }

  static Map<String, Object?> _firstRow(Object? raw) {
    if (raw is List && raw.isNotEmpty && raw.first is Map) {
      return Map<String, Object?>.from(raw.first as Map);
    }
    if (raw is Map) return Map<String, Object?>.from(raw);
    return const {};
  }

  static Future<String?> _resolveNeighborhoodId(String? value) async {
    final normalized = value?.trim() ?? '';
    if (normalized.isEmpty) return null;
    final uuidPattern = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
    );
    if (uuidPattern.hasMatch(normalized)) return normalized;
    try {
      final row = await BackendMode.client
          .from('neighborhoods')
          .select('id')
          .eq('slug', normalized)
          .maybeSingle();
      final id = BackendParsers.string(row?['id']);
      return id.isEmpty ? null : id;
    } catch (_) {
      return null;
    }
  }
}
