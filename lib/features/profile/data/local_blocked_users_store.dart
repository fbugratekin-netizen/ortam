import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/profile/data/live_blocked_users_store.dart';
import 'package:ortam_app/features/profile/domain/blocked_user.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalBlockedUsersStore {
  static const storageKey = 'blocked_users_v1';

  static Future<List<BlockedUser>> load() async {
    if (await BackendMode.isLive()) return LiveBlockedUsersStore.load();
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(storageKey);
    if (encoded == null || encoded.isEmpty) return const [];

    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => BlockedUser.fromJson(Map<String, Object?>.from(item)))
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  static Future<void> save(List<BlockedUser> users) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      storageKey,
      jsonEncode(users.map((item) => item.toJson()).toList()),
    );
    if (!saved) throw StateError('Engellenenler listesi kaydedilemedi.');
  }

  static Future<void> block(
      {required String id, required String displayName}) async {
    if (await BackendMode.isLive()) {
      await LiveBlockedUsersStore.block(id: id, displayName: displayName);
      return;
    }
    final users = [...await load()];
    if (users.any((item) => item.id == id)) return;
    users.insert(
      0,
      BlockedUser(id: id, displayName: displayName, blockedAt: DateTime.now()),
    );
    await save(users);
  }

  static Future<void> unblock(String id) async {
    if (await BackendMode.isLive()) {
      await LiveBlockedUsersStore.unblock(id);
      return;
    }
    final users = [...await load()]..removeWhere((item) => item.id == id);
    await save(users);
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(storageKey);
  }
}
