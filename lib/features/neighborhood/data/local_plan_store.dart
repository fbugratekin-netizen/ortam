import 'dart:async';
import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/neighborhood/data/live_plan_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PlanLocalState {
  const _PlanLocalState({
    required this.overrides,
    required this.deletedIds,
  });

  final Map<String, PlanInfo> overrides;
  final Set<String> deletedIds;
}

abstract final class LocalPlanStore {
  static const storageKey = 'local_plan_state_v2';
  static const _legacyStorageKey = 'local_plan_overrides_v1';

  static final StreamController<int> _changes =
      StreamController<int>.broadcast();
  static int _revision = 0;

  static Stream<int> get changes => _changes.stream;

  static void _notify() {
    _revision += 1;
    _changes.add(_revision);
  }

  static void notifyExternalChange() => _notify();

  static Future<_PlanLocalState> _loadState() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();

    final encoded = storage.getString(storageKey);
    if (encoded != null && encoded.isNotEmpty) {
      try {
        final decoded = jsonDecode(encoded);
        if (decoded is Map) {
          final rawOverrides = decoded['overrides'];
          final rawDeletedIds = decoded['deletedIds'];
          final overrides = <String, PlanInfo>{};
          if (rawOverrides is List) {
            for (final raw in rawOverrides.whereType<Map>()) {
              final plan = PlanInfo.fromJson(
                Map<String, Object?>.from(raw),
              );
              if (plan.id.isNotEmpty) overrides[plan.id] = plan;
            }
          }
          final deletedIds = rawDeletedIds is List
              ? rawDeletedIds.whereType<String>().toSet()
              : <String>{};
          return _PlanLocalState(
            overrides: overrides,
            deletedIds: deletedIds,
          );
        }
      } on FormatException {
        // Corrupt local state is ignored.
      }
    }

    final legacy = storage.getString(_legacyStorageKey);
    final overrides = <String, PlanInfo>{};
    if (legacy != null && legacy.isNotEmpty) {
      try {
        final decoded = jsonDecode(legacy);
        if (decoded is List) {
          for (final raw in decoded.whereType<Map>()) {
            final plan = PlanInfo.fromJson(
              Map<String, Object?>.from(raw),
            );
            if (plan.id.isNotEmpty) overrides[plan.id] = plan;
          }
        }
      } on FormatException {
        overrides.clear();
      }
    }
    final state = _PlanLocalState(
      overrides: overrides,
      deletedIds: <String>{},
    );
    await _saveState(state, notify: false);
    return state;
  }

  static Future<void> _saveState(
    _PlanLocalState state, {
    bool notify = true,
  }) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      storageKey,
      jsonEncode({
        'overrides': state.overrides.values
            .map((item) => item.toJson())
            .toList(growable: false),
        'deletedIds': state.deletedIds.toList(growable: false),
      }),
    );
    if (!saved) throw StateError('Plan yerel depolamaya yazılamadı.');
    await storage.remove(_legacyStorageKey);
    if (notify) _notify();
  }

  static Future<List<PlanInfo>> loadAll() async {
    if (await BackendMode.isLive()) return LivePlanStore.loadAll();
    final state = await _loadState();
    final merged = <String, PlanInfo>{};
    for (final entry in state.overrides.entries) {
      if (!state.deletedIds.contains(entry.key)) {
        merged[entry.key] = entry.value;
      }
    }
    return merged.values.toList(growable: false);
  }

  static Future<List<PlanInfo>> loadForNeighborhood(
    String neighborhoodId,
  ) async {
    if (await BackendMode.isLive()) {
      return LivePlanStore.loadForNeighborhood(neighborhoodId);
    }
    final plans = await loadAll();
    return plans
        .where(
          (item) =>
              item.neighborhoodId == neighborhoodId &&
              (item.isPublic || item.createdByCurrentUser || item.joined),
        )
        .toList(growable: false)
      ..sort((a, b) {
        if (a.createdByCurrentUser != b.createdByCurrentUser) {
          return a.createdByCurrentUser ? -1 : 1;
        }
        return a.title.compareTo(b.title);
      });
  }

  static Future<PlanInfo?> findById(String id) async {
    if (await BackendMode.isLive()) return LivePlanStore.findById(id);
    final plans = await loadAll();
    for (final plan in plans) {
      if (plan.id == id) return plan;
    }
    return null;
  }

  static Future<PlanInfo> loadById(String id) async {
    final plan = await findById(id);
    if (plan == null) throw StateError('Plan bulunamadı.');
    return plan;
  }

  static Future<void> save(PlanInfo plan) async {
    if (await BackendMode.isLive()) {
      await LivePlanStore.save(plan);
      _notify();
      return;
    }
    final state = await _loadState();
    final overrides = {...state.overrides, plan.id: plan};
    final deletedIds = {...state.deletedIds}..remove(plan.id);
    await _saveState(
      _PlanLocalState(overrides: overrides, deletedIds: deletedIds),
    );
  }

  static Future<void> delete(String planId) async {
    if (await BackendMode.isLive()) {
      await LivePlanStore.delete(planId);
      _notify();
      return;
    }
    final state = await _loadState();
    final overrides = {...state.overrides}..remove(planId);
    final deletedIds = {...state.deletedIds, planId};
    await _saveState(
      _PlanLocalState(overrides: overrides, deletedIds: deletedIds),
    );
  }

  static Future<PlanInfo> removeParticipant({
    required String planId,
    required String participantId,
    required bool banFromPlan,
  }) async {
    if (await BackendMode.isLive()) {
      final plan = await LivePlanStore.removeParticipant(
        planId: planId,
        participantId: participantId,
        banFromPlan: banFromPlan,
      );
      _notify();
      return plan;
    }
    final current = await findById(planId);
    if (current == null) throw StateError('Plan bulunamadı.');
    final participant = current.participantProfiles.firstWhere(
      (item) => item.id == participantId,
      orElse: () => const PlanParticipant(id: '', displayName: ''),
    );
    if (participant.id.isEmpty ||
        participant.isHost ||
        participant.isCurrentUser) {
      throw StateError('Bu katılımcı plandan çıkarılamaz.');
    }

    final profiles = [...current.participantProfiles]
      ..removeWhere((item) => item.id == participantId);
    final banned = {...current.bannedParticipantIds};
    if (banFromPlan) banned.add(participantId);

    final updated = current.copyWith(
      participants: profiles.length,
      participantProfiles: profiles,
      bannedParticipantIds: banned.toList(growable: false),
    );
    await save(updated);
    return updated;
  }

  static Future<PlanInfo> create({
    required String neighborhoodId,
    required String title,
    required String category,
    required String time,
    required String venue,
    required int capacity,
    required String hostName,
    PlanVisibility visibility = PlanVisibility.public,
  }) async {
    if (await BackendMode.isLive()) {
      final plan = await LivePlanStore.create(
        neighborhoodId: neighborhoodId,
        title: title,
        category: category,
        time: time,
        venue: venue,
        capacity: capacity,
        hostName: hostName,
        visibility: visibility,
      );
      _notify();
      return plan;
    }
    final plan = PlanInfo(
      id: 'local_${DateTime.now().microsecondsSinceEpoch}',
      neighborhoodId: neighborhoodId,
      title: title.trim(),
      category: category,
      time: time,
      venue: venue.trim(),
      participants: 1,
      capacity: capacity,
      host: hostName,
      joined: true,
      createdByCurrentUser: true,
      visibility: visibility,
      participantProfiles: [
        PlanParticipant(
          id: 'current_user',
          displayName: hostName,
          isHost: true,
          isCurrentUser: true,
        ),
      ],
    );
    await save(plan);
    return plan;
  }

  static Future<PlanInfo> markSharedToCommunity(String planId) async {
    if (await BackendMode.isLive()) {
      final plan = await LivePlanStore.markSharedToCommunity(planId);
      _notify();
      return plan;
    }
    final plan = await loadById(planId);
    if (!plan.createdByCurrentUser) {
      throw StateError('Yalnızca kendi planını paylaşabilirsin.');
    }
    if (!plan.isPublic) {
      throw StateError('Özel plan açık toplulukta paylaşılamaz.');
    }
    final updated = plan.copyWith(isSharedToCommunity: true);
    await save(updated);
    return updated;
  }

  static Future<PlanJoinRequest> requestToJoin({
    required String planId,
    required String userId,
    required String displayName,
  }) async {
    if (await BackendMode.isLive()) {
      final request = await LivePlanStore.requestToJoin(
        planId: planId,
        userId: userId,
        displayName: displayName,
      );
      _notify();
      return request;
    }
    final plan = await loadById(planId);
    if (plan.createdByCurrentUser || plan.joined) {
      throw StateError('Bu plana zaten erişimin var.');
    }
    if (plan.bannedParticipantIds.contains(userId)) {
      throw StateError('Bu plana istek gönderemezsin.');
    }
    if (plan.participants >= plan.capacity) {
      throw StateError('Plan kapasitesi dolu.');
    }
    final existing = plan.requestForUser(userId);
    if (existing != null && existing.isPending) return existing;

    final request = PlanJoinRequest(
      id: 'plan_request_${DateTime.now().microsecondsSinceEpoch}',
      userId: userId,
      displayName:
          displayName.trim().isEmpty ? 'Kullanıcı' : displayName.trim(),
      createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await save(plan.copyWith(joinRequests: [...plan.joinRequests, request]));
    return request;
  }

  /// Used by Supabase/Realtime adapters when another user requests to join a
  /// plan owned by the current user.
  static Future<PlanJoinRequest> receiveJoinRequest({
    required String planId,
    required String userId,
    required String displayName,
    String? requestId,
  }) async {
    final plan = await loadById(planId);
    if (!plan.createdByCurrentUser) {
      throw StateError('Bu cihaz plan sahibi değil.');
    }
    final existing = plan.requestForUser(userId);
    if (existing != null && existing.isPending) return existing;
    final request = PlanJoinRequest(
      id: requestId ?? 'plan_request_${DateTime.now().microsecondsSinceEpoch}',
      userId: userId,
      displayName:
          displayName.trim().isEmpty ? 'Kullanıcı' : displayName.trim(),
      createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await save(plan.copyWith(joinRequests: [...plan.joinRequests, request]));
    return request;
  }

  static Future<PlanInfo> respondToJoinRequest({
    required String requestId,
    required bool accept,
  }) async {
    if (await BackendMode.isLive()) {
      final plan = await LivePlanStore.respondToJoinRequest(
        requestId: requestId,
        accept: accept,
      );
      _notify();
      return plan;
    }
    final plans = await loadAll();
    for (final plan in plans) {
      final index = plan.joinRequests.indexWhere(
        (item) => item.id == requestId,
      );
      if (index == -1) continue;
      final request = plan.joinRequests[index];
      if (!request.isPending) throw StateError('Bu istek artık yanıtlanamaz.');
      if (!plan.createdByCurrentUser) {
        throw StateError('Bu isteği yalnızca plan sahibi yanıtlayabilir.');
      }

      final requests = [...plan.joinRequests];
      requests[index] = request.copyWith(
        status: accept
            ? PlanJoinRequestStatus.accepted
            : PlanJoinRequestStatus.declined,
        respondedAtEpoch: DateTime.now().millisecondsSinceEpoch,
      );
      final participants = [...plan.participantProfiles];
      if (accept &&
          !participants.any((item) => item.id == request.userId) &&
          participants.length < plan.capacity) {
        participants.add(
          PlanParticipant(
            id: request.userId,
            displayName: request.displayName,
          ),
        );
      }
      final updated = plan.copyWith(
        joinRequests: requests,
        participantProfiles: participants,
        participants: participants.length,
      );
      await save(updated);
      return updated;
    }
    throw StateError('Plan katılım isteği bulunamadı.');
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(storageKey);
    await storage.remove(_legacyStorageKey);
    _notify();
  }
}
