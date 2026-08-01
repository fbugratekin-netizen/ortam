import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';

abstract final class PublicProfilePhotoStore {
  static Future<List<String>> load(String userId) async {
    if (!await BackendMode.isLive()) return const [];
    final rows = BackendParsers.rows(await BackendMode.client
        .from('profile_photos')
        .select('storage_path')
        .eq('user_id', userId)
        .eq('moderation_status', 'approved')
        .order('display_order'));
    return rows
        .map((row) => BackendParsers.string(row['storage_path']))
        .where((path) => path.isNotEmpty)
        .map((path) =>
            BackendMode.client.storage.from('avatars').getPublicUrl(path))
        .toList(growable: false);
  }
}
