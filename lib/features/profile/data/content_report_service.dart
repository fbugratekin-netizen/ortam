import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class ContentReportService {
  static const _demoKey = 'demo_content_reports_v1';

  static Future<void> submit({
    required String targetType,
    required String targetId,
    required String reason,
    String details = '',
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
      await BackendMode.client.from('reports').insert({
        'reporter_id': BackendMode.currentUserId,
        'target_type': targetType,
        'target_id': targetId,
        'reason': normalizedReason,
        'details': normalizedDetails.isEmpty ? null : normalizedDetails,
      });
      return;
    }
    final storage = await SharedPreferences.getInstance();
    final raw = storage.getString(_demoKey);
    final reports =
        raw == null ? <Object?>[] : (jsonDecode(raw) as List).cast<Object?>();
    reports.add({
      'target_type': targetType,
      'target_id': targetId,
      'reason': normalizedReason,
      'details': normalizedDetails,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    if (!await storage.setString(_demoKey, jsonEncode(reports))) {
      throw StateError('Bildirim kaydedilemedi.');
    }
  }
}
