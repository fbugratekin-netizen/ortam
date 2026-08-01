import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';

class DuoMatchSnapshot {
  const DuoMatchSnapshot({
    required this.status,
    this.matchId,
    this.opponentLobbyId,
    this.conversationId,
    this.memberCount = 0,
    this.readyCount = 0,
    this.approvedCount = 0,
    this.requiredCount = 4,
  });
  final String status;
  final String? matchId;
  final String? opponentLobbyId;
  final String? conversationId;
  final int memberCount;
  final int readyCount;
  final int approvedCount;
  final int requiredCount;
}

abstract final class LiveDuoMatchStore {
  static Future<void> setReady(String lobbyId, bool ready) async {
    await BackendMode.client.rpc('set_my_duo_ready', params: {
      'target_lobby_id': lobbyId,
      'target_ready': ready,
    });
  }

  static Future<DuoMatchSnapshot?> loadLobby(String lobbyId) async {
    final rows = BackendParsers.rows(await BackendMode.client.rpc(
      'get_my_duo_lobby_state',
      params: {'target_lobby_id': lobbyId},
    ));
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  static Future<DuoMatchSnapshot> start({
    required String lobbyId,
    required String purpose,
    required int minimumAge,
    required int maximumAge,
    required int maximumDistanceKm,
    required bool verifiedOnly,
    required String neighborhoodSlug,
  }) async {
    final neighborhood = await BackendMode.client
        .from('neighborhoods')
        .select('id')
        .eq('slug', neighborhoodSlug)
        .maybeSingle();
    final rows = BackendParsers.rows(await BackendMode.client.rpc(
      'start_duo_search',
      params: {
        'target_lobby_id': lobbyId,
        'target_purpose': purpose,
        'target_min_age': minimumAge,
        'target_max_age': maximumAge,
        'target_max_distance_km': maximumDistanceKm,
        'target_verified_only': verifiedOnly,
        'target_neighborhood_id': neighborhood?['id'],
      },
    ));
    if (rows.isEmpty) throw StateError('Duo araması başlatılamadı.');
    return _fromRow(rows.first);
  }

  static Stream<DuoMatchSnapshot?> watchQueue(String lobbyId) =>
      BackendMode.client
          .from('duo_search_queue')
          .stream(primaryKey: ['lobby_id'])
          .eq('lobby_id', lobbyId)
          .map((rows) => rows.isEmpty
              ? null
              : _fromRow(Map<String, dynamic>.from(rows.first)));

  static Future<DuoMatchSnapshot> approve(String matchId) async {
    final rows = BackendParsers.rows(await BackendMode.client.rpc(
      'approve_duo_match',
      params: {'target_match_id': matchId},
    ));
    if (rows.isEmpty) throw StateError('Duo onayı kaydedilemedi.');
    return _approvalFrom(rows.first, matchId);
  }

  static Stream<DuoMatchSnapshot> watchApprovals(String matchId) => BackendMode
      .client
      .from('duo_match_approvals')
      .stream(primaryKey: ['match_id', 'user_id'])
      .eq('match_id', matchId)
      .map((rows) {
        final approved = rows.where((row) => row['approved'] == true).length;
        return DuoMatchSnapshot(
          status: approved == 4 ? 'ready' : 'matched',
          matchId: matchId,
          approvedCount: approved,
          requiredCount: rows.isEmpty ? 4 : rows.length,
        );
      });

  static Future<void> cancel(String lobbyId) async {
    await BackendMode.client.rpc('cancel_duo_search', params: {
      'target_lobby_id': lobbyId,
    });
  }

  static DuoMatchSnapshot _fromRow(Map<String, dynamic> row) {
    String? nullable(String key) {
      final value = BackendParsers.string(row[key]);
      return value.isEmpty ? null : value;
    }

    return DuoMatchSnapshot(
      status: BackendParsers.string(
        row['search_status'] ?? row['status'],
        'idle',
      ),
      matchId: nullable('match_id'),
      opponentLobbyId: nullable('opponent_lobby_id'),
      conversationId: nullable('conversation_id'),
      memberCount: BackendParsers.integer(row['member_count']),
      readyCount: BackendParsers.integer(row['ready_count']),
    );
  }

  static DuoMatchSnapshot _approvalFrom(
    Map<String, dynamic> row,
    String matchId,
  ) {
    final conversationId = BackendParsers.string(row['conversation_id']);
    return DuoMatchSnapshot(
      status: conversationId.isEmpty ? 'matched' : 'ready',
      matchId: matchId,
      conversationId: conversationId.isEmpty ? null : conversationId,
      approvedCount: BackendParsers.integer(row['approved_count']),
      requiredCount: BackendParsers.integer(row['required_count'], 4),
    );
  }
}
