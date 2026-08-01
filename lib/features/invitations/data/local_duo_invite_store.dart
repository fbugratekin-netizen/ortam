import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/invitations/data/live_duo_invite_store.dart';
import 'package:ortam_app/features/invitations/domain/duo_invite.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalDuoInviteStore {
  static const storageKey = 'duo_invites_v1';
  static final StreamController<void> _changes =
      StreamController<void>.broadcast();

  static Stream<void> get changes => _changes.stream;

  static void notifyExternalChange() => _changes.add(null);

  static Future<List<DuoInvite>> loadAll() async {
    if (await BackendMode.isLive()) return LiveDuoInviteStore.loadAll();
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(storageKey);
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      final invites = decoded
          .whereType<Map>()
          .map((item) => DuoInvite.fromJson(Map<String, Object?>.from(item)))
          .where((item) => item.code.isNotEmpty)
          .toList();
      invites.sort((a, b) => b.createdAtEpoch.compareTo(a.createdAtEpoch));
      return invites;
    } on FormatException {
      return const [];
    }
  }

  static Future<DuoInvite?> latestCreatedBy(String inviterName) async {
    if (await BackendMode.isLive()) {
      return LiveDuoInviteStore.latestCreatedBy(inviterName);
    }
    final invites = await loadAll();
    for (final invite in invites) {
      if (invite.inviterName == inviterName) return invite;
    }
    return null;
  }

  static Future<DuoInvite?> findByCode(String code) async {
    if (await BackendMode.isLive()) return LiveDuoInviteStore.findByCode(code);
    final invites = await loadAll();
    for (final invite in invites) {
      if (invite.code.toUpperCase() == code.toUpperCase()) return invite;
    }
    return null;
  }

  static Future<DuoInvite> create(String inviterName) async {
    if (await BackendMode.isLive()) {
      final invite = await LiveDuoInviteStore.create(inviterName);
      _changes.add(null);
      return invite;
    }
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final code = List.generate(
      6,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
    final invite = DuoInvite(
      code: code,
      inviterName: inviterName,
      createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await upsert(invite);
    return invite;
  }

  static Future<DuoInvite> accept({
    required String code,
    required String inviterName,
    required String joinedFriendName,
  }) async {
    if (await BackendMode.isLive()) {
      final invite = await LiveDuoInviteStore.accept(
        code: code,
        inviterName: inviterName,
        joinedFriendName: joinedFriendName,
      );
      _changes.add(null);
      return invite;
    }
    final existing = await findByCode(code);
    final invite = (existing ??
            DuoInvite(
              code: code.toUpperCase(),
              inviterName: inviterName,
              createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
            ))
        .copyWith(
      status: DuoInviteStatus.accepted,
      joinedFriendName: joinedFriendName,
    );
    await upsert(invite);
    return invite;
  }

  static Future<void> upsert(DuoInvite invite) async {
    final invites = [...await loadAll()];
    final index = invites.indexWhere((item) => item.code == invite.code);
    if (index == -1) {
      invites.add(invite);
    } else {
      invites[index] = invite;
    }
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      storageKey,
      jsonEncode(invites.map((item) => item.toJson()).toList()),
    );
    if (!saved) throw StateError('Duo daveti kaydedilemedi.');
    _changes.add(null);
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(storageKey);
    _changes.add(null);
  }
}
