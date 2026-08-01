import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/friends/data/live_friend_store.dart';
import 'package:ortam_app/features/friends/domain/friend_request.dart';
import 'package:ortam_app/features/profile/data/public_profile_seed.dart';
import 'package:ortam_app/features/profile/domain/public_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalFriendStore {
  static const _friendIdsKey = 'friend_ids_v1';
  static const _friendCodeKey = 'friend_code_v1';
  static const _requestsKey = 'friend_requests_v1';

  static final StreamController<int> _changes =
      StreamController<int>.broadcast();
  static int _revision = 0;

  static Stream<int> get changes => _changes.stream;

  static void _notify() {
    _revision += 1;
    _changes.add(_revision);
  }

  static void notifyExternalChange() => _notify();

  static Future<Set<String>> loadFriendIds() async {
    if (await BackendMode.isLive()) return LiveFriendStore.loadFriendIds();
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_friendIdsKey);
    if (encoded == null || encoded.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return <String>{};
      return decoded.whereType<String>().toSet();
    } on FormatException {
      return <String>{};
    }
  }

  static Future<List<FriendRequestRecord>> loadRequests() async {
    if (await BackendMode.isLive()) return LiveFriendStore.loadRequests();
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_requestsKey);
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      final requests = decoded
          .whereType<Map>()
          .map(
            (item) => FriendRequestRecord.fromJson(
              Map<String, Object?>.from(item),
            ),
          )
          .where((item) => item.id.isNotEmpty && item.userId.isNotEmpty)
          .toList();
      requests.sort(
        (a, b) => b.createdAtEpoch.compareTo(a.createdAtEpoch),
      );
      return requests;
    } on FormatException {
      return const [];
    }
  }

  static Future<FriendRequestRecord?> pendingRequestForUser(
    String userId,
  ) async {
    if (await BackendMode.isLive()) {
      return LiveFriendStore.pendingRequestForUser(userId);
    }
    final requests = await loadRequests();
    for (final request in requests) {
      if (request.userId == userId && request.isPending) return request;
    }
    return null;
  }

  static Future<FriendRequestRecord> sendRequest({
    required String userId,
    required String displayName,
  }) async {
    if (await BackendMode.isLive()) {
      final request = await LiveFriendStore.sendRequest(
        userId: userId,
        displayName: displayName,
      );
      _notify();
      return request;
    }
    final friends = await loadFriendIds();
    if (friends.contains(userId)) {
      throw StateError('Bu kullanıcı zaten arkadaşın.');
    }

    final requests = [...await loadRequests()];
    for (final request in requests) {
      if (request.userId == userId && request.isPending) return request;
    }

    final request = FriendRequestRecord(
      id: 'friend_request_${DateTime.now().microsecondsSinceEpoch}',
      userId: userId,
      displayName:
          displayName.trim().isEmpty ? 'Kullanıcı' : displayName.trim(),
      direction: FriendRequestDirection.outgoing,
      status: FriendRequestStatus.pending,
      createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    requests.insert(0, request);
    await _saveRequests(requests);
    return request;
  }

  /// Used when a remote/backend event reaches this device. It does not create
  /// a friendship until the user explicitly accepts the request.
  static Future<FriendRequestRecord> receiveRequest({
    required String userId,
    required String displayName,
    String? requestId,
  }) async {
    final friends = await loadFriendIds();
    if (friends.contains(userId)) {
      throw StateError('Bu kullanıcı zaten arkadaşın.');
    }

    final requests = [...await loadRequests()];
    for (final request in requests) {
      if (request.userId == userId && request.isPending) return request;
    }

    final request = FriendRequestRecord(
      id: requestId ??
          'friend_request_${DateTime.now().microsecondsSinceEpoch}',
      userId: userId,
      displayName:
          displayName.trim().isEmpty ? 'Kullanıcı' : displayName.trim(),
      direction: FriendRequestDirection.incoming,
      status: FriendRequestStatus.pending,
      createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    requests.insert(0, request);
    await _saveRequests(requests);
    return request;
  }

  static Future<FriendRequestRecord> respondToRequest({
    required String requestId,
    required bool accept,
  }) async {
    if (await BackendMode.isLive()) {
      final request = await LiveFriendStore.respondToRequest(
        requestId: requestId,
        accept: accept,
      );
      _notify();
      return request;
    }
    final requests = [...await loadRequests()];
    final index = requests.indexWhere((item) => item.id == requestId);
    if (index == -1) throw StateError('Arkadaşlık isteği bulunamadı.');
    final current = requests[index];
    if (!current.isPending ||
        current.direction != FriendRequestDirection.incoming) {
      throw StateError('Bu istek artık yanıtlanamaz.');
    }

    final updated = current.copyWith(
      status:
          accept ? FriendRequestStatus.accepted : FriendRequestStatus.declined,
      respondedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    requests[index] = updated;
    if (accept) {
      final ids = await loadFriendIds();
      ids.add(current.userId);
      await _saveFriendIds(ids, notify: false);
    }
    await _saveRequests(requests);
    return updated;
  }

  static Future<void> cancelOutgoingRequest(String requestId) async {
    if (await BackendMode.isLive()) {
      await LiveFriendStore.cancelOutgoingRequest(requestId);
      _notify();
      return;
    }
    final requests = [...await loadRequests()];
    final index = requests.indexWhere((item) => item.id == requestId);
    if (index == -1) return;
    final current = requests[index];
    if (!current.isPending ||
        current.direction != FriendRequestDirection.outgoing) {
      return;
    }
    requests[index] = current.copyWith(
      status: FriendRequestStatus.cancelled,
      respondedAtEpoch: DateTime.now().millisecondsSinceEpoch,
    );
    await _saveRequests(requests);
  }

  static Future<void> removeFriend(String userId) async {
    if (await BackendMode.isLive()) {
      await LiveFriendStore.removeFriend(userId);
      _notify();
      return;
    }
    final ids = await loadFriendIds();
    ids.remove(userId);
    await _saveFriendIds(ids);
  }

  static Future<String> getOrCreateFriendCode() async {
    if (await BackendMode.isLive()) {
      return LiveFriendStore.getOrCreateFriendCode();
    }
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final existing = storage.getString(_friendCodeKey);
    if (existing != null && existing.isNotEmpty) return existing;

    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final code = List.generate(
      8,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
    final saved = await storage.setString(_friendCodeKey, code);
    if (!saved) throw StateError('Arkadaş kodu kaydedilemedi.');
    return code;
  }

  static Future<void> _saveFriendIds(
    Set<String> ids, {
    bool notify = true,
  }) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      _friendIdsKey,
      jsonEncode(ids.toList(growable: false)),
    );
    if (!saved) throw StateError('Arkadaş listesi kaydedilemedi.');
    if (notify) _notify();
  }

  static Future<void> _saveRequests(
    List<FriendRequestRecord> requests,
  ) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      _requestsKey,
      jsonEncode(requests.map((item) => item.toJson()).toList()),
    );
    if (!saved) throw StateError('Arkadaşlık istekleri kaydedilemedi.');
    _notify();
  }

  static Future<List<PublicProfile>> searchProfiles(String query) async {
    if (await BackendMode.isLive()) {
      return LiveFriendStore.searchProfiles(query);
    }
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return const [];
    return PublicProfileSeed.profiles.where((profile) {
      return profile.displayName.toLowerCase().contains(normalized) ||
          profile.id.toLowerCase().contains(normalized) ||
          profile.district.toLowerCase().contains(normalized);
    }).toList(growable: false);
  }

  static Future<List<PublicProfile>> loadFriendProfiles() async {
    if (await BackendMode.isLive()) {
      return LiveFriendStore.loadFriendProfiles();
    }
    final ids = await loadFriendIds();
    return ids
        .map((id) => PublicProfileSeed.byIdOrName(id))
        .toList(growable: false);
  }

  static Future<PublicProfile?> previewInvite(String token) async {
    if (await BackendMode.isLive()) {
      return LiveFriendStore.previewInvite(token);
    }
    return null;
  }

  static Future<FriendRequestRecord> requestFromInvite({
    required String token,
    required String fallbackInviterName,
  }) async {
    if (await BackendMode.isLive()) {
      final request = await LiveFriendStore.requestFromInvite(token);
      _notify();
      return request;
    }
    return sendRequest(
      userId: PublicProfileSeed.idForName(fallbackInviterName),
      displayName: fallbackInviterName,
    );
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(_friendIdsKey);
    await storage.remove(_friendCodeKey);
    await storage.remove(_requestsKey);
    _notify();
  }
}
