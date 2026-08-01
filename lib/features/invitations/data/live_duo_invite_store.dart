import 'dart:math';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/invitations/domain/duo_invite.dart';

abstract final class LiveDuoInviteStore {
  static Stream<void> watchMine() => BackendMode.client
      .from('duo_invites')
      .stream(primaryKey: ['id']).map((_) {});

  static Future<List<DuoInvite>> loadAll() async {
    final userId = BackendMode.currentUserId;
    final rows = await BackendMode.client
        .from('duo_invites')
        .select(
          'lobby_id,invite_token,status,accepted_by,created_at,inviter_id,profiles!duo_invites_inviter_id_fkey(display_name)',
        )
        .or('inviter_id.eq.$userId,accepted_by.eq.$userId')
        .order('created_at', ascending: false);
    final acceptedIds = <String>{};
    final maps = BackendParsers.rows(rows);
    for (final row in maps) {
      final accepted = BackendParsers.string(row['accepted_by']);
      if (accepted.isNotEmpty) acceptedIds.add(accepted);
    }
    final acceptedNames = await _profileNames(acceptedIds);
    return maps.map((row) {
      final profile = row['profiles'];
      final inviterName = profile is Map
          ? BackendParsers.string(profile['display_name'], 'ORTAM kullanıcısı')
          : 'ORTAM kullanıcısı';
      final acceptedBy = BackendParsers.string(row['accepted_by']);
      return DuoInvite(
        code: BackendParsers.string(row['invite_token']),
        inviterName: inviterName,
        createdAtEpoch: BackendParsers.epoch(row['created_at']),
        status: _status(BackendParsers.string(row['status'], 'pending')),
        joinedFriendName: acceptedNames[acceptedBy],
        lobbyId: BackendParsers.string(row['lobby_id']),
      );
    }).toList(growable: false);
  }

  static Future<DuoInvite?> latestCreatedBy(String inviterName) async {
    final userId = BackendMode.currentUserId;
    final row = await BackendMode.client
        .from('duo_invites')
        .select(
            'lobby_id,invite_token,status,accepted_by,inviter_id,created_at,profiles!duo_invites_inviter_id_fkey(display_name)')
        .or('inviter_id.eq.$userId,accepted_by.eq.$userId')
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    final acceptedBy = BackendParsers.string(row['accepted_by']);
    final names = await _profileNames({if (acceptedBy.isNotEmpty) acceptedBy});
    final inviterId = BackendParsers.string(row['inviter_id']);
    final inviterProfile = row['profiles'];
    final inviterDisplayName = inviterProfile is Map
        ? BackendParsers.string(
            inviterProfile['display_name'],
            'ORTAM kullanıcısı',
          )
        : 'ORTAM kullanıcısı';
    return DuoInvite(
      code: BackendParsers.string(row['invite_token']),
      inviterName: inviterName,
      createdAtEpoch: BackendParsers.epoch(row['created_at']),
      status: _status(BackendParsers.string(row['status'], 'pending')),
      joinedFriendName:
          inviterId == userId ? names[acceptedBy] : inviterDisplayName,
      lobbyId: BackendParsers.string(row['lobby_id']),
    );
  }

  static Future<DuoInvite?> findByCode(String code) async {
    final raw = await BackendMode.client.rpc(
      'preview_duo_invite',
      params: {'target_token': code},
    );
    final rows = BackendParsers.rows(raw);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return DuoInvite(
      code: code.toUpperCase(),
      inviterName:
          BackendParsers.string(row['inviter_name'], 'ORTAM kullanıcısı'),
      createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
      status: _status(BackendParsers.string(row['invite_status'], 'pending')),
    );
  }

  static Future<DuoInvite> create(String inviterName) async {
    final userId = BackendMode.currentUserId;
    final token = _token(8);
    final lobby = await BackendMode.client
        .from('duo_lobbies')
        .insert({
          'owner_id': userId,
          'invite_code': token,
          'status': 'waiting',
          'expires_at': DateTime.now()
              .toUtc()
              .add(const Duration(hours: 24))
              .toIso8601String(),
        })
        .select('id,created_at')
        .single();
    await BackendMode.client.from('duo_lobby_members').insert({
      'lobby_id': lobby['id'],
      'user_id': userId,
    });
    await BackendMode.client.from('duo_invites').insert({
      'lobby_id': lobby['id'],
      'inviter_id': userId,
      'invite_token': token,
      'status': 'pending',
      'expires_at': DateTime.now()
          .toUtc()
          .add(const Duration(hours: 24))
          .toIso8601String(),
    });
    return DuoInvite(
      code: token,
      inviterName: inviterName,
      createdAtEpoch: BackendParsers.epoch(lobby['created_at']),
      lobbyId: BackendParsers.string(lobby['id']),
    );
  }

  static Future<DuoInvite> accept({
    required String code,
    required String inviterName,
    required String joinedFriendName,
  }) async {
    await BackendMode.client.rpc(
      'accept_duo_invite',
      params: {'target_token': code},
    );
    return DuoInvite(
      code: code.toUpperCase(),
      inviterName: inviterName,
      createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
      status: DuoInviteStatus.accepted,
      joinedFriendName: joinedFriendName,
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

  static DuoInviteStatus _status(String value) {
    return switch (value) {
      'accepted' => DuoInviteStatus.accepted,
      'expired' || 'revoked' => DuoInviteStatus.expired,
      _ => DuoInviteStatus.pending,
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
