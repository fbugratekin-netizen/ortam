import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/chat/domain/chat_models.dart';

class UniversityInfo {
  const UniversityInfo({
    required this.id,
    this.databaseId = '',
    required this.name,
    this.city = '',
    required this.status,
    this.verificationStatus = 'not_requested',
    this.selected = false,
    required this.statusColor,
    required this.icon,
  });

  final String id;
  final String databaseId;
  final String name;
  final String city;
  final String status;
  final String verificationStatus;
  final bool selected;
  final Color statusColor;
  final IconData icon;
}

class CampusGroup {
  const CampusGroup({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.kind,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final ChatRoomKind kind;
}

abstract final class UniversitySeed {
  static const universities = [
    UniversityInfo(
      id: 'akdeniz',
      databaseId: 'akdeniz',
      name: 'Akdeniz Üniversitesi',
      status: 'Çok aktif',
      statusColor: OrtamColors.single,
      verificationStatus: 'verified',
      selected: true,
      icon: Icons.account_balance_rounded,
    ),
    UniversityInfo(
      id: 'antalya_bilim',
      databaseId: 'antalya_bilim',
      name: 'Antalya Bilim Üniversitesi',
      status: 'Canlanıyor',
      statusColor: OrtamColors.neighborhood,
      icon: Icons.school_outlined,
    ),
  ];

  static const faculties = [
    CampusGroup(
      id: 'tip',
      title: 'Tıp Fakültesi',
      subtitle: '1.240 doğrulanmış öğrenci',
      icon: Icons.medical_services_outlined,
      kind: ChatRoomKind.faculty,
    ),
    CampusGroup(
      id: 'muhendislik',
      title: 'Mühendislik Fakültesi',
      subtitle: '980 doğrulanmış öğrenci',
      icon: Icons.engineering_outlined,
      kind: ChatRoomKind.faculty,
    ),
    CampusGroup(
      id: 'edebiyat',
      title: 'Edebiyat Fakültesi',
      subtitle: '620 doğrulanmış öğrenci',
      icon: Icons.menu_book_outlined,
      kind: ChatRoomKind.faculty,
    ),
  ];

  static const communities = [
    CampusGroup(
      id: 'muzik',
      title: 'Müzik Topluluğu',
      subtitle: 'Bu hafta 2 etkinlik',
      icon: Icons.music_note_rounded,
      kind: ChatRoomKind.community,
    ),
    CampusGroup(
      id: 'spor',
      title: 'Spor Topluluğu',
      subtitle: 'Açık basketbol planı var',
      icon: Icons.sports_basketball_outlined,
      kind: ChatRoomKind.community,
    ),
    CampusGroup(
      id: 'teknoloji',
      title: 'Teknoloji Topluluğu',
      subtitle: 'Yeni üyelere açık',
      icon: Icons.computer_rounded,
      kind: ChatRoomKind.community,
    ),
  ];

  static UniversityInfo byId(String id) {
    return universities.firstWhere(
      (item) => item.id == id,
      orElse: () => universities.first,
    );
  }
}
