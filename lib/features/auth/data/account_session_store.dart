import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/auth/domain/account_session.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

abstract final class AccountSessionStore {
  static const _deviceIdKey = 'ortam_device_id_v1';

  static Future<void> register() async {
    if (!await BackendMode.isLive()) return;
    final preferences = await SharedPreferences.getInstance();
    var deviceId = preferences.getString(_deviceIdKey);
    if (deviceId == null) {
      deviceId = const Uuid().v4();
      await preferences.setString(_deviceIdKey, deviceId);
    }
    final platform = _platform();
    final response = await BackendMode.client.functions.invoke(
      'session-management',
      body: {
        'action': 'register',
        'device_id': deviceId,
        'device_label': 'ORTAM • ${platform.toUpperCase()}',
        'platform': platform,
      },
    );
    if (response.status < 200 || response.status >= 300) {
      throw StateError('Cihaz oturumu kaydedilemedi.');
    }
  }

  static Future<List<AccountSession>> load() async {
    final currentSessionId = _currentSessionId();
    final rows = await BackendMode.client
        .from('account_sessions')
        .select(
          'id,auth_session_id,device_label,platform,last_seen_at,revoked_at',
        )
        .eq('user_id', BackendMode.currentUserId)
        .order('last_seen_at', ascending: false);
    return rows.whereType<Map>().map((row) {
      final authSessionId = row['auth_session_id'] as String? ?? '';
      return AccountSession(
        id: row['id'] as String? ?? '',
        authSessionId: authSessionId,
        deviceLabel: row['device_label'] as String? ?? 'Bilinmeyen cihaz',
        platform: row['platform'] as String? ?? 'unknown',
        lastSeenAt: DateTime.tryParse(row['last_seen_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        revokedAt: DateTime.tryParse(row['revoked_at'] as String? ?? ''),
        current: authSessionId == currentSessionId,
      );
    }).toList(growable: false);
  }

  static Future<void> signOutOthers() async {
    final response = await BackendMode.client.functions.invoke(
      'session-management',
      body: {'action': 'sign_out_others'},
    );
    if (response.status < 200 || response.status >= 300) {
      throw StateError('Diğer oturumlar kapatılamadı.');
    }
  }

  static String _currentSessionId() {
    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    if (token == null) return '';
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(token.split('.')[1]))),
      ) as Map<String, dynamic>;
      return payload['session_id'] as String? ?? '';
    } catch (_) {
      return '';
    }
  }

  static String _platform() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      _ => 'unknown',
    };
  }
}
