import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class ProfileReportService {
  static const _demoKey = 'demo_profile_reports_v1';

  static Future<void> submit({
    required String targetUserId,
    required String reason,
    required String details,
  }) async {
    final normalizedReason = reason.trim();
    final normalizedDetails = details.trim();
    if (normalizedReason.isEmpty) {
      throw ArgumentError('Bildirim nedeni gerekli.');
    }
    if (normalizedDetails.length > 1000) {
      throw ArgumentError('Açıklama en fazla 1000 karakter olabilir.');
    }
    if (await BackendMode.isLive()) {
      if (targetUserId == BackendMode.currentUserId) {
        throw StateError('Kendi profilini bildiremezsin.');
      }
      await BackendMode.client.from('reports').insert({
        'reporter_id': BackendMode.currentUserId,
        'target_user_id': targetUserId,
        'target_type': 'profile',
        'target_id': targetUserId,
        'reason': normalizedReason,
        'details': normalizedDetails.isEmpty ? null : normalizedDetails,
      });
      return;
    }
    final storage = await SharedPreferences.getInstance();
    final encoded = storage.getString(_demoKey);
    final reports = encoded == null
        ? <Object?>[]
        : (jsonDecode(encoded) as List).cast<Object?>();
    reports.add({
      'target_user_id': targetUserId,
      'reason': normalizedReason,
      'details': normalizedDetails,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    if (!await storage.setString(_demoKey, jsonEncode(reports))) {
      throw StateError('Bildirim kaydedilemedi.');
    }
  }
}
