import 'package:flutter/material.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';
import 'package:ortam_app/features/university/domain/university_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class UniversityAccess {
  const UniversityAccess({required this.universities, required this.groups});
  final List<UniversityInfo> universities;
  final List<CampusGroup> groups;

  UniversityInfo? get selected {
    for (final university in universities) {
      if (university.selected) return university;
    }
    return null;
  }

  bool get verified => selected?.verificationStatus == 'verified';
}

abstract final class UniversityAccessStore {
  static Future<UniversityAccess> load() async {
    if (!await BackendMode.isLive()) {
      return const UniversityAccess(
        universities: UniversitySeed.universities,
        groups: [...UniversitySeed.faculties, ...UniversitySeed.communities],
      );
    }
    final raw = await BackendMode.client.rpc('get_my_university_access');
    final data =
        raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};
    final universities = BackendParsers.rows(data['universities']).map((row) {
      final status = BackendParsers.string(
        row['verification_status'],
        'not_requested',
      );
      return UniversityInfo(
        id: BackendParsers.string(row['external_key']),
        databaseId: BackendParsers.string(row['id']),
        name: BackendParsers.string(row['name']),
        city: BackendParsers.string(row['city']),
        status: _statusLabel(status),
        verificationStatus: status,
        selected: BackendParsers.boolean(row['is_selected']),
        statusColor: _statusColor(status),
        icon: Icons.account_balance_rounded,
      );
    }).toList(growable: false);
    final groups = BackendParsers.rows(data['groups']).map((row) {
      final type = BackendParsers.string(row['group_type']);
      final count = BackendParsers.integer(row['member_count']);
      return CampusGroup(
        id: BackendParsers.string(row['external_key']),
        title: BackendParsers.string(row['name']),
        subtitle: count == 0 ? 'Henüz katılan yok' : '$count üye',
        icon: type == 'faculty'
            ? Icons.account_balance_outlined
            : Icons.groups_outlined,
        kind: type == 'faculty' ? ChatRoomKind.faculty : ChatRoomKind.community,
      );
    }).toList(growable: false);
    return UniversityAccess(universities: universities, groups: groups);
  }

  static Future<void> selectUniversity(String databaseId) async {
    if (!await BackendMode.isLive()) return;
    await BackendMode.client.rpc(
      'set_my_university',
      params: {'target_university_id': databaseId},
    );
  }

  static RealtimeChannel watch(VoidCallback onChange) => BackendMode.client
      .channel('my-university-access-${BackendMode.currentUserId}')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'university_memberships',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: BackendMode.currentUserId,
        ),
        callback: (_) => onChange(),
      )
      .subscribe();

  static String _statusLabel(String status) => switch (status) {
        'verified' => 'Öğrenci doğrulandı',
        'pending' => 'Doğrulama bekliyor',
        'rejected' => 'Doğrulama reddedildi',
        _ => 'Doğrulama gerekli',
      };

  static Color _statusColor(String status) => switch (status) {
        'verified' => OrtamColors.success,
        'pending' => OrtamColors.warning,
        'rejected' => OrtamColors.danger,
        _ => OrtamColors.textSecondary,
      };
}
