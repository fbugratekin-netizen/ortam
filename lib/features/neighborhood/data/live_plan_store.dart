import 'package:intl/intl.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';

abstract final class LivePlanStore {
  static Future<List<PlanInfo>> loadAll() async {
    final userId = BackendMode.currentUserId;
    final planRows = BackendParsers.rows(
      await BackendMode.client
          .from('plans')
          .select(
            'id,owner_id,neighborhood_id,title,category,venue_name,starts_at,capacity,status,visibility,shared_to_open_community_at,created_at',
          )
          .neq('status', 'cancelled')
          .order('starts_at', ascending: true),
    );
    if (planRows.isEmpty) return const [];
    final planIds = planRows
        .map((row) => BackendParsers.string(row['id']))
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    final neighborhoodIds = planRows
        .map((row) => BackendParsers.string(row['neighborhood_id']))
        .where((id) => id.isNotEmpty)
        .toSet();
    final ownerIds = planRows
        .map((row) => BackendParsers.string(row['owner_id']))
        .where((id) => id.isNotEmpty)
        .toSet();

    final neighborhoods = neighborhoodIds.isEmpty
        ? const <Map<String, dynamic>>[]
        : BackendParsers.rows(
            await BackendMode.client
                .from('neighborhoods')
                .select('id,slug,name')
                .inFilter('id', neighborhoodIds.toList(growable: false)),
          );
    final neighborhoodSlugById = {
      for (final row in neighborhoods)
        BackendParsers.string(row['id']):
            BackendParsers.string(row['slug'], 'konyaalti'),
    };

    final memberRows = BackendParsers.rows(
      await BackendMode.client
          .from('plan_members')
          .select('plan_id,user_id,status,joined_at')
          .inFilter('plan_id', planIds),
    );
    final joinRows = BackendParsers.rows(
      await BackendMode.client
          .from('plan_join_requests')
          .select('id,plan_id,requester_id,status,created_at,responded_at')
          .inFilter('plan_id', planIds),
    );
    final banRows = BackendParsers.rows(
      await BackendMode.client
          .from('plan_member_bans')
          .select('plan_id,user_id')
          .inFilter('plan_id', planIds),
    );

    final profileIds = <String>{...ownerIds};
    for (final row in memberRows) {
      profileIds.add(BackendParsers.string(row['user_id']));
    }
    for (final row in joinRows) {
      profileIds.add(BackendParsers.string(row['requester_id']));
    }
    final profileNames = await _profileNames(profileIds);

    final membersByPlan = <String, List<Map<String, dynamic>>>{};
    for (final row in memberRows) {
      membersByPlan
          .putIfAbsent(BackendParsers.string(row['plan_id']), () => [])
          .add(row);
    }
    final requestsByPlan = <String, List<Map<String, dynamic>>>{};
    for (final row in joinRows) {
      requestsByPlan
          .putIfAbsent(BackendParsers.string(row['plan_id']), () => [])
          .add(row);
    }
    final bansByPlan = <String, List<String>>{};
    for (final row in banRows) {
      bansByPlan
          .putIfAbsent(BackendParsers.string(row['plan_id']), () => [])
          .add(BackendParsers.string(row['user_id']));
    }

    final result = <PlanInfo>[];
    for (final row in planRows) {
      final planId = BackendParsers.string(row['id']);
      final ownerId = BackendParsers.string(row['owner_id']);
      final memberMaps = (membersByPlan[planId] ?? const [])
          .where(
              (member) => BackendParsers.string(member['status']) == 'accepted')
          .toList(growable: false);
      final participants = memberMaps.map((member) {
        final memberId = BackendParsers.string(member['user_id']);
        return PlanParticipant(
          id: memberId,
          displayName: memberId == userId
              ? 'Sen'
              : profileNames[memberId] ?? 'ORTAM kullanıcısı',
          isHost: memberId == ownerId,
          isCurrentUser: memberId == userId,
        );
      }).toList();
      if (!participants.any((item) => item.id == ownerId)) {
        participants.insert(
          0,
          PlanParticipant(
            id: ownerId,
            displayName: ownerId == userId
                ? 'Sen'
                : profileNames[ownerId] ?? 'ORTAM kullanıcısı',
            isHost: true,
            isCurrentUser: ownerId == userId,
          ),
        );
      }
      final requests = (requestsByPlan[planId] ?? const []).map((request) {
        final requesterId = BackendParsers.string(request['requester_id']);
        return PlanJoinRequest(
          id: BackendParsers.string(request['id']),
          userId: requesterId,
          displayName: requesterId == userId
              ? 'Sen'
              : profileNames[requesterId] ?? 'ORTAM kullanıcısı',
          createdAtEpoch: BackendParsers.epoch(request['created_at']),
          status: _requestStatus(
            BackendParsers.string(request['status'], 'pending'),
          ),
          respondedAtEpoch: BackendParsers.dateTime(request['responded_at'])
              ?.millisecondsSinceEpoch,
        );
      }).toList(growable: false);
      final startsAt =
          BackendParsers.dateTime(row['starts_at']) ?? DateTime.now();
      result.add(
        PlanInfo(
          id: planId,
          neighborhoodId: neighborhoodSlugById[
                  BackendParsers.string(row['neighborhood_id'])] ??
              'konyaalti',
          title: BackendParsers.string(row['title'], 'Açık plan'),
          category: BackendParsers.string(row['category'], 'Sosyalleşme'),
          time: _displayTime(startsAt),
          venue: BackendParsers.string(row['venue_name'], 'Buluşma noktası'),
          participants: participants.length,
          capacity: BackendParsers.integer(row['capacity'], 6),
          host: ownerId == userId
              ? 'Sen'
              : profileNames[ownerId] ?? 'ORTAM kullanıcısı',
          joined: ownerId == userId ||
              memberMaps.any(
                (member) => BackendParsers.string(member['user_id']) == userId,
              ),
          participantProfiles: participants,
          createdByCurrentUser: ownerId == userId,
          bannedParticipantIds: bansByPlan[planId] ?? const [],
          visibility: BackendParsers.string(row['visibility']) == 'private'
              ? PlanVisibility.private
              : PlanVisibility.public,
          isSharedToCommunity: row['shared_to_open_community_at'] != null,
          joinRequests: requests,
        ),
      );
    }
    return result;
  }

  static Future<List<PlanInfo>> loadForNeighborhood(
    String neighborhoodId,
  ) async {
    final plans = await loadAll();
    return plans
        .where(
          (plan) =>
              plan.neighborhoodId == neighborhoodId &&
              (plan.isPublic || plan.createdByCurrentUser || plan.joined),
        )
        .toList(growable: false);
  }

  static Future<PlanInfo?> findById(String id) async {
    final plans = await loadAll();
    for (final plan in plans) {
      if (plan.id == id) return plan;
    }
    return null;
  }

  static Future<void> save(PlanInfo plan) async {
    final current = await findById(plan.id);
    if (current == null) throw StateError('Plan bulunamadı.');
    final userId = BackendMode.currentUserId;
    if (current.createdByCurrentUser) {
      await BackendMode.client
          .from('plans')
          .update({
            'title': plan.title,
            'category': plan.category,
            'venue_name': plan.venue,
            'capacity': plan.capacity,
            'visibility': plan.visibility.name,
            'shared_to_open_community_at': plan.isSharedToCommunity
                ? DateTime.now().toUtc().toIso8601String()
                : null,
          })
          .eq('id', plan.id)
          .eq('owner_id', userId);
    }

    if (plan.joined != current.joined && !current.createdByCurrentUser) {
      if (plan.joined) {
        await BackendMode.client.rpc(
          'join_public_plan',
          params: {'target_plan_id': plan.id},
        );
      } else {
        await BackendMode.client.rpc(
          'leave_plan',
          params: {'target_plan_id': plan.id},
        );
      }
    }
  }

  static Future<void> delete(String planId) async {
    await BackendMode.client
        .from('plans')
        .delete()
        .eq('id', planId)
        .eq('owner_id', BackendMode.currentUserId);
  }

  static Future<PlanInfo> removeParticipant({
    required String planId,
    required String participantId,
    required bool banFromPlan,
  }) async {
    await BackendMode.client.rpc(
      'moderate_plan_member',
      params: {
        'target_plan_id': planId,
        'target_user_id': participantId,
        'ban_from_plan': banFromPlan,
      },
    );
    return await findById(planId) ?? (throw StateError('Plan güncellenemedi.'));
  }

  static Future<PlanInfo> create({
    required String neighborhoodId,
    required String title,
    required String category,
    required String time,
    required String venue,
    required int capacity,
    required String hostName,
    required PlanVisibility visibility,
  }) async {
    final neighborhood = await BackendMode.client
        .from('neighborhoods')
        .select('id')
        .eq('slug', neighborhoodId)
        .maybeSingle();
    final inserted = await BackendMode.client
        .from('plans')
        .insert({
          'owner_id': BackendMode.currentUserId,
          'neighborhood_id': neighborhood?['id'],
          'title': title.trim(),
          'category': category,
          'venue_name': venue.trim(),
          'starts_at': _parseDisplayTime(time).toUtc().toIso8601String(),
          'capacity': capacity,
          'status': 'active',
          'visibility': visibility.name,
        })
        .select('id')
        .single();
    final planId = BackendParsers.string(inserted['id']);
    await BackendMode.client.from('plan_members').upsert({
      'plan_id': planId,
      'user_id': BackendMode.currentUserId,
      'status': 'accepted',
      'joined_at': DateTime.now().toUtc().toIso8601String(),
    });
    return await findById(planId) ??
        (throw StateError('Plan oluşturuldu ancak okunamadı.'));
  }

  static Future<PlanInfo> markSharedToCommunity(String planId) async {
    await BackendMode.client
        .from('plans')
        .update({
          'shared_to_open_community_at':
              DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', planId)
        .eq('owner_id', BackendMode.currentUserId)
        .eq('visibility', 'public');
    return await findById(planId) ?? (throw StateError('Plan güncellenemedi.'));
  }

  static Future<PlanJoinRequest> requestToJoin({
    required String planId,
    required String userId,
    required String displayName,
  }) async {
    final raw = await BackendMode.client.rpc(
      'request_plan_join',
      params: {'target_plan_id': planId},
    );
    final inserted = raw is Map
        ? Map<String, dynamic>.from(raw)
        : BackendParsers.rows(raw).first;
    return PlanJoinRequest(
      id: BackendParsers.string(inserted['id']),
      userId: BackendMode.currentUserId,
      displayName: displayName,
      createdAtEpoch: BackendParsers.epoch(inserted['created_at']),
      status: _requestStatus(
        BackendParsers.string(inserted['status'], 'pending'),
      ),
    );
  }

  static Future<PlanInfo> respondToJoinRequest({
    required String requestId,
    required bool accept,
  }) async {
    final raw = await BackendMode.client.rpc(
      'respond_plan_join_request',
      params: {
        'target_request_id': requestId,
        'accept_request': accept,
      },
    );
    final row = raw is Map
        ? Map<String, dynamic>.from(raw)
        : BackendParsers.rows(raw).firstOrNull;
    final planId = row == null ? '' : BackendParsers.string(row['plan_id']);
    if (planId.isEmpty) throw StateError('Katılım isteği güncellenemedi.');
    return await findById(planId) ?? (throw StateError('Plan yenilenemedi.'));
  }

  static Future<Map<String, String>> _profileNames(Set<String> ids) async {
    ids.removeWhere((id) => id.isEmpty);
    if (ids.isEmpty) return const {};
    final rows = BackendParsers.rows(
      await BackendMode.client
          .from('profiles')
          .select('id,display_name')
          .inFilter('id', ids.toList(growable: false)),
    );
    return {
      for (final row in rows)
        BackendParsers.string(row['id']):
            BackendParsers.string(row['display_name'], 'ORTAM kullanıcısı'),
    };
  }

  static PlanJoinRequestStatus _requestStatus(String status) {
    return switch (status) {
      'accepted' => PlanJoinRequestStatus.accepted,
      'declined' => PlanJoinRequestStatus.declined,
      'cancelled' => PlanJoinRequestStatus.cancelled,
      _ => PlanJoinRequestStatus.pending,
    };
  }

  static String _displayTime(DateTime date) {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfDate = DateTime(date.year, date.month, date.day);
    final difference = startOfDate.difference(startOfToday).inDays;
    final day = switch (difference) {
      0 => 'Bugün',
      1 => 'Yarın',
      _ => DateFormat('dd.MM.yyyy').format(date),
    };
    return '$day ${DateFormat('HH:mm').format(date)}';
  }

  static DateTime _parseDisplayTime(String value) {
    final now = DateTime.now();
    final parts = value.trim().split(RegExp(r'\s+'));
    final timePart = parts.isEmpty ? '20:00' : parts.last;
    final time = timePart.split(':');
    final hour = int.tryParse(time.first) ?? 20;
    final minute = time.length > 1 ? int.tryParse(time[1]) ?? 0 : 0;
    if (value.startsWith('Bugün')) {
      return DateTime(now.year, now.month, now.day, hour, minute);
    }
    if (value.startsWith('Yarın')) {
      final tomorrow = now.add(const Duration(days: 1));
      return DateTime(
        tomorrow.year,
        tomorrow.month,
        tomorrow.day,
        hour,
        minute,
      );
    }
    final date = parts.first.split('.');
    if (date.length == 3) {
      return DateTime(
        int.tryParse(date[2]) ?? now.year,
        int.tryParse(date[1]) ?? now.month,
        int.tryParse(date[0]) ?? now.day,
        hour,
        minute,
      );
    }
    return now.add(const Duration(hours: 2));
  }
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
