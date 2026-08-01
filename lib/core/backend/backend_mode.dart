import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class BackendMode {
  static Future<bool> isLive() async {
    if (!SupabaseBootstrap.isInitialized) return false;
    if (await LocalSessionStore.isDemoMode()) return false;
    return Supabase.instance.client.auth.currentUser != null;
  }

  static SupabaseClient get client {
    if (!SupabaseBootstrap.isInitialized) {
      throw StateError('Supabase yapılandırılmadı.');
    }
    return Supabase.instance.client;
  }

  static User get currentUser {
    final user = client.auth.currentUser;
    if (user == null) throw StateError('Bu işlem için oturum açmalısın.');
    return user;
  }

  static String get currentUserId => currentUser.id;
}
