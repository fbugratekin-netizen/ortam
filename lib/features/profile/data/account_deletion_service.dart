import 'dart:convert';

import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AccountDeletionResult {
  const AccountDeletionResult({required this.remoteAccountDeleted});

  final bool remoteAccountDeleted;
}

abstract final class AccountDeletionService {
  static Future<void> signOut() => LocalSessionStore.signOut();

  static Future<AccountDeletionResult> deleteCurrentAccount() async {
    var remoteDeleted = false;

    if (SupabaseBootstrap.isInitialized) {
      final client = Supabase.instance.client;
      if (client.auth.currentSession != null) {
        await client.functions.invoke('delete-account');
        remoteDeleted = true;
        try {
          await client.auth.signOut();
        } catch (_) {
          // Kullanıcı sunucuda silindiyse uzak oturum zaten geçersizdir.
        }
      }
    }

    final storage = await SharedPreferences.getInstance();
    final cleared = await storage.clear();
    if (!cleared) {
      throw StateError('Cihazdaki uygulama verileri temizlenemedi.');
    }

    return AccountDeletionResult(remoteAccountDeleted: remoteDeleted);
  }

  static Future<String> exportMyData() async {
    if (!await LocalSessionStore.isDemoMode() &&
        SupabaseBootstrap.isInitialized) {
      final client = Supabase.instance.client;
      if (client.auth.currentSession == null) {
        throw StateError('Veri indirmek için oturum gerekli.');
      }
      final response = await client.functions.invoke('export-my-data');
      if (response.status < 200 || response.status >= 300) {
        throw StateError('Sunucu veri paketini hazırlayamadı.');
      }
      return const JsonEncoder.withIndent('  ').convert(response.data);
    }
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final data = <String, Object?>{};
    for (final key in storage.getKeys()) {
      data[key] = storage.get(key);
    }
    return const JsonEncoder.withIndent('  ').convert(data);
  }
}
