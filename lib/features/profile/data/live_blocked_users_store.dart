import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/profile/domain/blocked_user.dart';

abstract final class LiveBlockedUsersStore {
  static Future<List<BlockedUser>> load() async {
    final rows = BackendParsers.rows(
      await BackendMode.client
          .from('user_blocks')
          .select('blocked_id,created_at')
          .eq('blocker_id', BackendMode.currentUserId)
          .order('created_at', ascending: false),
    );
    final ids = rows
        .map((row) => BackendParsers.string(row['blocked_id']))
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    if (ids.isEmpty) return const [];
    final profiles = BackendParsers.rows(
      await BackendMode.client
          .from('profiles')
          .select('id,display_name')
          .inFilter('id', ids),
    );
    final names = {
      for (final row in profiles)
        BackendParsers.string(row['id']):
            BackendParsers.string(row['display_name'], 'ORTAM kullanıcısı'),
    };
    return rows.map((row) {
      final id = BackendParsers.string(row['blocked_id']);
      return BlockedUser(
        id: id,
        displayName: names[id] ?? 'ORTAM kullanıcısı',
        blockedAt: BackendParsers.dateTime(row['created_at']) ?? DateTime.now(),
      );
    }).toList(growable: false);
  }

  static Future<void> block({
    required String id,
    required String displayName,
  }) async {
    if (id == BackendMode.currentUserId) {
      throw StateError('Kendini engelleyemezsin.');
    }
    await BackendMode.client.from('user_blocks').upsert({
      'blocker_id': BackendMode.currentUserId,
      'blocked_id': id,
    });
    await BackendMode.client.rpc(
      'remove_friendship_with',
      params: {'target_user_id': id},
    );
  }

  static Future<void> unblock(String id) async {
    await BackendMode.client
        .from('user_blocks')
        .delete()
        .eq('blocker_id', BackendMode.currentUserId)
        .eq('blocked_id', id);
  }
}
