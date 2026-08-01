import 'dart:math';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/friends/domain/friend_request.dart';
import 'package:ortam_app/features/profile/domain/public_profile.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LiveFriendStore {
  static RealtimeChannel watch(void Function() onChange) => BackendMode.client
      .channel('friends-${BackendMode.currentUserId}')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'friend_requests',
        callback: (_) => onChange(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'friendships',
        callback: (_) => onChange(),
      )
      .subscribe();

  static Future<Set<String>> loadFriendIds() async {
    final rows = await BackendMode.client
        .from('friendships')
        .select('friend_id')
        .eq('user_id', BackendMode.currentUserId);
    return BackendParsers.rows(rows)
        .map((row) => BackendParsers.string(row['friend_id']))
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  static Future<List<PublicProfile>> loadFriendProfiles() async {
    final ids = await loadFriendIds();
    if (ids.isEmpty) return const [];
    final rows = await BackendMode.client
        .from('profiles')
        .select(
          'id,display_name,age,university_label,district,bio,interests,verification_status',
        )
        .inFilter('id', ids.toList(growable: false));
    return BackendParsers.rows(rows)
        .map(_profileFromRow)
        .toList(growable: false);
  }

  static Future<PublicProfile?> loadProfileById(String userId) async {
    final response = await BackendMode.client.rpc(
      'get_public_profile',
      params: {'target_user_id': userId},
    );
    final rows = BackendParsers.rows(response);
    if (rows.isEmpty) return null;
    return _profileFromRow(rows.first);
  }

  static Future<List<PublicProfile>> searchProfiles(String query) async {
    final normalized = query.trim();
    if (normalized.length < 2) return const [];
    final userId = BackendMode.currentUserId;
    final rows = await BackendMode.client.rpc(
      'search_profiles',
      params: {'search_query': normalized, 'result_limit': 30},
    );
    return BackendParsers.rows(rows)
        .where((row) => BackendParsers.string(row['id']) != userId)
        .map(_profileFromRow)
        .toList(growable: false);
  }

  static Future<List<FriendRequestRecord>> loadRequests() async {
    final userId = BackendMode.currentUserId;
    final rows = await BackendMode.client
        .from('friend_requests')
        .select('id,sender_id,receiver_id,status,created_at,responded_at')
        .or('sender_id.eq.$userId,receiver_id.eq.$userId')
        .order('created_at', ascending: false);
    final maps = BackendParsers.rows(rows);
    final profileIds = <String>{};
    for (final row in maps) {
      final sender = BackendParsers.string(row['sender_id']);
      final receiver = BackendParsers.string(row['receiver_id']);
      profileIds.add(sender == userId ? receiver : sender);
    }
    final names = await _profileNames(profileIds);
    return maps.map((row) {
      final sender = BackendParsers.string(row['sender_id']);
      final receiver = BackendParsers.string(row['receiver_id']);
      final otherId = sender == userId ? receiver : sender;
      final direction = sender == userId
          ? FriendRequestDirection.outgoing
          : FriendRequestDirection.incoming;
      return FriendRequestRecord(
        id: BackendParsers.string(row['id']),
        userId: otherId,
        displayName: names[otherId] ?? 'ORTAM kullanıcısı',
        direction: direction,
        status: _requestStatus(BackendParsers.string(row['status'], 'pending')),
        createdAtEpoch: BackendParsers.epoch(row['created_at']),
        respondedAtEpoch: BackendParsers.dateTime(row['responded_at'])
            ?.millisecondsSinceEpoch,
      );
    }).toList(growable: false);
  }

  static Future<FriendRequestRecord?> pendingRequestForUser(
    String targetUserId,
  ) async {
    final requests = await loadRequests();
    for (final request in requests) {
      if (request.userId == targetUserId && request.isPending) return request;
    }
    return null;
  }

  static Future<FriendRequestRecord> sendRequest({
    required String userId,
    required String displayName,
  }) async {
    final current = BackendMode.currentUserId;
    if (current == userId) {
      throw StateError('Kendine arkadaşlık isteği gönderemezsin.');
    }
    final existing = await pendingRequestForUser(userId);
    if (existing != null) return existing;
    final raw = await BackendMode.client.rpc(
      'send_friend_request',
      params: {'target_user_id': userId},
    );
    final inserted = raw is Map
        ? Map<String, dynamic>.from(raw)
        : BackendParsers.rows(raw).firstOrNull;
    if (inserted == null) {
      throw StateError('Arkadaşlık isteği oluşturulamadı.');
    }
    return FriendRequestRecord(
      id: BackendParsers.string(inserted['id']),
      userId: userId,
      displayName:
          displayName.trim().isEmpty ? 'ORTAM kullanıcısı' : displayName.trim(),
      direction: FriendRequestDirection.outgoing,
      status: FriendRequestStatus.pending,
      createdAtEpoch: BackendParsers.epoch(inserted['created_at']),
    );
  }

  static Future<FriendRequestRecord> respondToRequest({
    required String requestId,
    required bool accept,
  }) async {
    final raw = await BackendMode.client.rpc(
      'respond_friend_request',
      params: {
        'target_request_id': requestId,
        'accept_request': accept,
      },
    );
    final row = raw is Map
        ? Map<String, dynamic>.from(raw)
        : BackendParsers.rows(raw).firstOrNull;
    if (row == null) throw StateError('Arkadaşlık isteği yanıtlanamadı.');
    final userId = BackendMode.currentUserId;
    final sender = BackendParsers.string(row['sender_id']);
    final receiver = BackendParsers.string(row['receiver_id']);
    final otherId = sender == userId ? receiver : sender;
    final names = await _profileNames({otherId});
    return FriendRequestRecord(
      id: BackendParsers.string(row['id']),
      userId: otherId,
      displayName: names[otherId] ?? 'ORTAM kullanıcısı',
      direction: sender == userId
          ? FriendRequestDirection.outgoing
          : FriendRequestDirection.incoming,
      status: _requestStatus(BackendParsers.string(row['status'], 'pending')),
      createdAtEpoch: BackendParsers.epoch(row['created_at']),
      respondedAtEpoch:
          BackendParsers.dateTime(row['responded_at'])?.millisecondsSinceEpoch,
    );
  }

  static Future<void> cancelOutgoingRequest(String requestId) async {
    await BackendMode.client
        .from('friend_requests')
        .update({
          'status': 'cancelled',
          'responded_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', requestId)
        .eq('sender_id', BackendMode.currentUserId)
        .eq('status', 'pending');
  }

  static Future<void> removeFriend(String userId) async {
    await BackendMode.client.rpc(
      'remove_friendship_with',
      params: {'target_user_id': userId},
    );
  }

  static Future<String> getOrCreateFriendCode() async {
    final current = BackendMode.currentUserId;
    final existing = await BackendMode.client
        .from('friend_invites')
        .select('invite_token,expires_at')
        .eq('inviter_id', current)
        .eq('status', 'pending')
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (existing != null) {
      final expires = BackendParsers.dateTime(existing['expires_at']);
      if (expires != null && expires.isAfter(DateTime.now())) {
        return BackendParsers.string(existing['invite_token']);
      }
    }

    final token = _token(8);
    await BackendMode.client.from('friend_invites').insert({
      'inviter_id': current,
      'invite_token': token,
      'status': 'pending',
      'expires_at': DateTime.now()
          .toUtc()
          .add(const Duration(days: 30))
          .toIso8601String(),
    });
    return token;
  }

  static Future<PublicProfile?> previewInvite(String token) async {
    final raw = await BackendMode.client.rpc(
      'preview_friend_invite',
      params: {'target_token': token},
    );
    final rows = BackendParsers.rows(raw);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return PublicProfile(
      id: BackendParsers.string(row['inviter_id']),
      displayName:
          BackendParsers.string(row['inviter_name'], 'ORTAM kullanıcısı'),
      age: 18,
      university: 'ORTAM',
      district: '',
      bio: '',
      interests: const [],
      isVerified: true,
    );
  }

  static Future<FriendRequestRecord> requestFromInvite(String token) async {
    final raw = await BackendMode.client.rpc(
      'request_friendship_from_invite',
      params: {'target_token': token},
    );
    final row = raw is Map
        ? Map<String, dynamic>.from(raw)
        : BackendParsers.rows(raw).firstOrNull;
    if (row == null) throw StateError('Davet kullanılamadı.');
    final inviterId = BackendParsers.string(row['receiver_id']);
    final names = await _profileNames({inviterId});
    return FriendRequestRecord(
      id: BackendParsers.string(row['id']),
      userId: inviterId,
      displayName: names[inviterId] ?? 'ORTAM kullanıcısı',
      direction: FriendRequestDirection.outgoing,
      status: FriendRequestStatus.pending,
      createdAtEpoch: BackendParsers.epoch(row['created_at']),
    );
  }

  static PublicProfile _profileFromRow(Map<String, dynamic> row) {
    final interests = row['interests'];
    final verification = BackendParsers.string(row['verification_status']);
    return PublicProfile(
      id: BackendParsers.string(row['id']),
      displayName:
          BackendParsers.string(row['display_name'], 'ORTAM kullanıcısı'),
      age: BackendParsers.integer(row['age'], 18),
      university: BackendParsers.string(row['university_label'], 'ORTAM'),
      district: BackendParsers.string(row['district']),
      bio: BackendParsers.string(row['bio']),
      interests: interests is List
          ? interests.whereType<String>().toList(growable: false)
          : const [],
      isVerified: verification == 'verified',
      isUniversityVerified: verification == 'verified',
      avatarUrl: BackendParsers.string(row['avatar_url']),
      distanceKm: row['distance_km'] is num
          ? (row['distance_km'] as num).toDouble()
          : double.tryParse(BackendParsers.string(row['distance_km'])),
      isOnline: row['is_online'] as bool?,
    );
  }

  static Future<Map<String, String>> _profileNames(Set<String> ids) async {
    if (ids.isEmpty) return const {};
    final rows = await BackendMode.client
        .from('profiles')
        .select('id,display_name')
        .inFilter('id', ids.toList(growable: false));
    return {
      for (final row in BackendParsers.rows(rows))
        BackendParsers.string(row['id']):
            BackendParsers.string(row['display_name'], 'ORTAM kullanıcısı'),
    };
  }

  static FriendRequestStatus _requestStatus(String value) {
    return switch (value) {
      'accepted' => FriendRequestStatus.accepted,
      'declined' => FriendRequestStatus.declined,
      'cancelled' => FriendRequestStatus.cancelled,
      _ => FriendRequestStatus.pending,
    };
  }

  static String _token(int length) {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
  }
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
