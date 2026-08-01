import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';

class NeighborhoodInfo {
  const NeighborhoodInfo({
    required this.id,
    required this.name,
    required this.status,
    required this.description,
    required this.color,
    required this.icon,
  });

  final String id;
  final String name;
  final String status;
  final String description;
  final Color color;
  final IconData icon;
}

enum PlanVisibility { public, private }

enum PlanJoinRequestStatus { pending, accepted, declined, cancelled }

class PlanJoinRequest {
  const PlanJoinRequest({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.createdAtEpoch,
    this.status = PlanJoinRequestStatus.pending,
    this.respondedAtEpoch,
  });

  final String id;
  final String userId;
  final String displayName;
  final int createdAtEpoch;
  final PlanJoinRequestStatus status;
  final int? respondedAtEpoch;

  bool get isPending => status == PlanJoinRequestStatus.pending;

  PlanJoinRequest copyWith({
    PlanJoinRequestStatus? status,
    int? respondedAtEpoch,
  }) {
    return PlanJoinRequest(
      id: id,
      userId: userId,
      displayName: displayName,
      createdAtEpoch: createdAtEpoch,
      status: status ?? this.status,
      respondedAtEpoch: respondedAtEpoch ?? this.respondedAtEpoch,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'userId': userId,
        'displayName': displayName,
        'createdAtEpoch': createdAtEpoch,
        'status': status.name,
        'respondedAtEpoch': respondedAtEpoch,
      };

  factory PlanJoinRequest.fromJson(Map<String, Object?> json) {
    final statusName =
        json['status'] as String? ?? PlanJoinRequestStatus.pending.name;
    return PlanJoinRequest(
      id: json['id'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'Kullanıcı',
      createdAtEpoch: (json['createdAtEpoch'] as num?)?.toInt() ?? 0,
      status: PlanJoinRequestStatus.values.firstWhere(
        (item) => item.name == statusName,
        orElse: () => PlanJoinRequestStatus.pending,
      ),
      respondedAtEpoch: (json['respondedAtEpoch'] as num?)?.toInt(),
    );
  }
}

class PlanParticipant {
  const PlanParticipant({
    required this.id,
    required this.displayName,
    this.isHost = false,
    this.isCurrentUser = false,
  });

  final String id;
  final String displayName;
  final bool isHost;
  final bool isCurrentUser;

  Map<String, Object?> toJson() => {
        'id': id,
        'displayName': displayName,
        'isHost': isHost,
        'isCurrentUser': isCurrentUser,
      };

  factory PlanParticipant.fromJson(Map<String, Object?> json) {
    return PlanParticipant(
      id: json['id'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'Katılımcı',
      isHost: json['isHost'] as bool? ?? false,
      isCurrentUser: json['isCurrentUser'] as bool? ?? false,
    );
  }
}

class PlanInfo {
  const PlanInfo({
    required this.id,
    required this.neighborhoodId,
    required this.title,
    required this.category,
    required this.time,
    required this.venue,
    required this.participants,
    required this.capacity,
    required this.host,
    this.joined = false,
    this.participantProfiles = const [],
    this.createdByCurrentUser = false,
    this.bannedParticipantIds = const [],
    this.visibility = PlanVisibility.public,
    this.isSharedToCommunity = false,
    this.joinRequests = const [],
  });

  final String id;
  final String neighborhoodId;
  final String title;
  final String category;
  final String time;
  final String venue;
  final int participants;
  final int capacity;
  final String host;
  final bool joined;
  final List<PlanParticipant> participantProfiles;
  final bool createdByCurrentUser;
  final List<String> bannedParticipantIds;
  final PlanVisibility visibility;
  final bool isSharedToCommunity;
  final List<PlanJoinRequest> joinRequests;

  bool get isPublic => visibility == PlanVisibility.public;

  PlanJoinRequest? requestForUser(String userId) {
    for (final request in joinRequests.reversed) {
      if (request.userId == userId) return request;
    }
    return null;
  }

  PlanInfo copyWith({
    String? id,
    String? neighborhoodId,
    String? title,
    String? category,
    String? time,
    String? venue,
    int? participants,
    int? capacity,
    String? host,
    bool? joined,
    List<PlanParticipant>? participantProfiles,
    bool? createdByCurrentUser,
    List<String>? bannedParticipantIds,
    PlanVisibility? visibility,
    bool? isSharedToCommunity,
    List<PlanJoinRequest>? joinRequests,
  }) {
    return PlanInfo(
      id: id ?? this.id,
      neighborhoodId: neighborhoodId ?? this.neighborhoodId,
      title: title ?? this.title,
      category: category ?? this.category,
      time: time ?? this.time,
      venue: venue ?? this.venue,
      participants: participants ?? this.participants,
      capacity: capacity ?? this.capacity,
      host: host ?? this.host,
      joined: joined ?? this.joined,
      participantProfiles: participantProfiles ?? this.participantProfiles,
      createdByCurrentUser: createdByCurrentUser ?? this.createdByCurrentUser,
      bannedParticipantIds: bannedParticipantIds ?? this.bannedParticipantIds,
      visibility: visibility ?? this.visibility,
      isSharedToCommunity: isSharedToCommunity ?? this.isSharedToCommunity,
      joinRequests: joinRequests ?? this.joinRequests,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'neighborhoodId': neighborhoodId,
        'title': title,
        'category': category,
        'time': time,
        'venue': venue,
        'participants': participants,
        'capacity': capacity,
        'host': host,
        'joined': joined,
        'participantProfiles':
            participantProfiles.map((item) => item.toJson()).toList(),
        'createdByCurrentUser': createdByCurrentUser,
        'bannedParticipantIds': bannedParticipantIds,
        'visibility': visibility.name,
        'isSharedToCommunity': isSharedToCommunity,
        'joinRequests': joinRequests.map((item) => item.toJson()).toList(),
      };

  factory PlanInfo.fromJson(Map<String, Object?> json) {
    final rawProfiles = json['participantProfiles'];
    final rawBanned = json['bannedParticipantIds'];
    final rawRequests = json['joinRequests'];
    final visibilityName =
        json['visibility'] as String? ?? PlanVisibility.public.name;
    return PlanInfo(
      id: json['id'] as String? ?? '',
      neighborhoodId: json['neighborhoodId'] as String? ?? 'konyaalti',
      title: json['title'] as String? ?? 'Açık plan',
      category: json['category'] as String? ?? 'Sosyalleşme',
      time: json['time'] as String? ?? 'Bugün',
      venue: json['venue'] as String? ?? 'Buluşma noktası',
      participants: (json['participants'] as num?)?.toInt() ?? 1,
      capacity: (json['capacity'] as num?)?.toInt() ?? 6,
      host: json['host'] as String? ?? 'Kullanıcı',
      joined: json['joined'] as bool? ?? false,
      participantProfiles: rawProfiles is List
          ? rawProfiles
              .whereType<Map>()
              .map(
                (item) => PlanParticipant.fromJson(
                  Map<String, Object?>.from(item),
                ),
              )
              .toList(growable: false)
          : const [],
      createdByCurrentUser: json['createdByCurrentUser'] as bool? ?? false,
      bannedParticipantIds: rawBanned is List
          ? rawBanned.whereType<String>().toList(growable: false)
          : const [],
      visibility: PlanVisibility.values.firstWhere(
        (item) => item.name == visibilityName,
        orElse: () => PlanVisibility.public,
      ),
      isSharedToCommunity: json['isSharedToCommunity'] as bool? ?? false,
      joinRequests: rawRequests is List
          ? rawRequests
              .whereType<Map>()
              .map(
                (item) => PlanJoinRequest.fromJson(
                  Map<String, Object?>.from(item),
                ),
              )
              .where((item) => item.id.isNotEmpty)
              .toList(growable: false)
          : const [],
    );
  }
}

abstract final class NeighborhoodSeed {
  static const neighborhoods = [
    NeighborhoodInfo(
      id: 'konyaalti',
      name: 'Konyaaltı',
      status: 'Çok hareketli',
      description: 'Kahve, sahil ve yürüyüş planları',
      color: OrtamColors.single,
      icon: Icons.waves_rounded,
    ),
    NeighborhoodInfo(
      id: 'kaleici',
      name: 'Kaleiçi',
      status: 'Hareketli',
      description: 'Kahve, müzik ve akşam planları',
      color: OrtamColors.neighborhood,
      icon: Icons.castle_rounded,
    ),
    NeighborhoodInfo(
      id: 'kepez',
      name: 'Kepez',
      status: 'Canlanıyor',
      description: 'Açık planlar ve semt sohbeti',
      color: OrtamColors.duo,
      icon: Icons.location_city_rounded,
    ),
    NeighborhoodInfo(
      id: 'lara',
      name: 'Lara',
      status: 'Yeni planlar var',
      description: 'Sahil, brunch ve spor planları',
      color: OrtamColors.uni,
      icon: Icons.beach_access_rounded,
    ),
  ];

  static const plans = [
    PlanInfo(
      id: 'coffee_walk',
      neighborhoodId: 'konyaalti',
      title: 'Kahve + sahil yürüyüşü',
      category: 'Kahve',
      time: 'Bugün 19:30',
      venue: 'Konyaaltı Sahili',
      participants: 3,
      capacity: 6,
      host: 'Ece',
      participantProfiles: [
        PlanParticipant(id: 'ece', displayName: 'Ece', isHost: true),
        PlanParticipant(id: 'mert', displayName: 'Mert'),
        PlanParticipant(id: 'deniz', displayName: 'Deniz'),
      ],
    ),
    PlanInfo(
      id: 'sunset',
      neighborhoodId: 'konyaalti',
      title: 'Gün batımında sohbet',
      category: 'Sosyalleşme',
      time: 'Bugün 20:15',
      venue: 'Beach Park',
      participants: 4,
      capacity: 8,
      host: 'Mert',
      participantProfiles: [
        PlanParticipant(id: 'mert', displayName: 'Mert', isHost: true),
        PlanParticipant(id: 'ela', displayName: 'Ela'),
        PlanParticipant(id: 'can', displayName: 'Can'),
        PlanParticipant(id: 'selin_demo', displayName: 'Selin'),
      ],
    ),
    PlanInfo(
      id: 'live_music',
      neighborhoodId: 'kaleici',
      title: 'Canlı müzik akşamı',
      category: 'Müzik',
      time: 'Bu akşam 21:00',
      venue: 'Kaleiçi',
      participants: 5,
      capacity: 8,
      host: 'Deniz',
      participantProfiles: [
        PlanParticipant(id: 'deniz', displayName: 'Deniz', isHost: true),
        PlanParticipant(id: 'ece', displayName: 'Ece'),
        PlanParticipant(id: 'kaan', displayName: 'Kaan'),
        PlanParticipant(id: 'alara', displayName: 'Alara'),
        PlanParticipant(id: 'arda', displayName: 'Arda'),
      ],
    ),
    PlanInfo(
      id: 'board_game',
      neighborhoodId: 'kepez',
      title: 'Kutu oyunu buluşması',
      category: 'Oyun',
      time: 'Yarın 18:30',
      venue: 'Kepez Park',
      participants: 2,
      capacity: 6,
      host: 'Bora',
      participantProfiles: [
        PlanParticipant(id: 'bora', displayName: 'Bora', isHost: true),
        PlanParticipant(id: 'ayse', displayName: 'Ayşe'),
      ],
    ),
    PlanInfo(
      id: 'brunch',
      neighborhoodId: 'lara',
      title: 'Pazar brunch ekibi',
      category: 'Yemek',
      time: 'Pazar 11:30',
      venue: 'Lara',
      participants: 4,
      capacity: 7,
      host: 'Selin',
      participantProfiles: [
        PlanParticipant(id: 'selin_host', displayName: 'Selin', isHost: true),
        PlanParticipant(id: 'derin', displayName: 'Derin'),
        PlanParticipant(id: 'emre', displayName: 'Emre'),
        PlanParticipant(id: 'yagmur', displayName: 'Yağmur'),
      ],
    ),
  ];

  static NeighborhoodInfo neighborhoodById(String id) {
    return neighborhoods.firstWhere(
      (item) => item.id == id,
      orElse: () => neighborhoods.first,
    );
  }

  static PlanInfo planById(String id) {
    return plans.firstWhere(
      (item) => item.id == id,
      orElse: () => plans.first,
    );
  }
}
