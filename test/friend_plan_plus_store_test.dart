import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/friends/data/local_friend_store.dart';
import 'package:ortam_app/features/friends/domain/friend_request.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:ortam_app/features/notifications/data/local_notification_store.dart';
import 'package:ortam_app/features/notifications/domain/app_notification.dart';
import 'package:ortam_app/features/plus/data/local_plus_store.dart';
import 'package:ortam_app/features/plus/domain/plus_entitlement.dart';
import 'package:ortam_app/features/university/data/local_campus_feed_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('outgoing friend request stays pending and does not add friendship',
      () async {
    SharedPreferences.setMockInitialValues({});

    final request = await LocalFriendStore.sendRequest(
      userId: 'deniz',
      displayName: 'Deniz',
    );

    expect(request.direction, FriendRequestDirection.outgoing);
    expect(request.status, FriendRequestStatus.pending);
    expect(await LocalFriendStore.loadFriendIds(), isNot(contains('deniz')));
  });

  test('incoming friend request notification resolves after acceptance',
      () async {
    SharedPreferences.setMockInitialValues({});

    final request = await LocalFriendStore.receiveRequest(
      userId: 'ela',
      displayName: 'Ela',
      requestId: 'friend_req_ela',
    );
    await LocalNotificationStore.upsertFriendRequest(
      requestId: request.id,
      actorUserId: request.userId,
      actorName: request.displayName,
    );

    final notification = (await LocalNotificationStore.load()).firstWhere(
      (item) => item.kind == AppNotificationKind.friendRequest,
    );
    expect(notification.hasPendingAction, isTrue);

    await LocalFriendStore.respondToRequest(
      requestId: request.id,
      accept: true,
    );
    await LocalNotificationStore.resolveAction(
      notificationId: notification.id,
      accepted: true,
      acceptedTitle: 'Artık arkadaşsınız',
      acceptedBody: 'Ela arkadaş listene eklendi.',
      declinedTitle: 'Reddedildi',
      declinedBody: 'İstek reddedildi.',
    );

    expect(await LocalFriendStore.loadFriendIds(), contains('ela'));
    final resolved = (await LocalNotificationStore.load()).firstWhere(
      (item) => item.id == notification.id,
    );
    expect(resolved.actionState, NotificationActionState.accepted);
  });

  test('public plan can be shared and join request requires owner approval',
      () async {
    SharedPreferences.setMockInitialValues({});

    var plan = await LocalPlanStore.create(
      neighborhoodId: 'konyaalti',
      title: 'Sahil yürüyüşü',
      category: 'Sosyalleşme',
      time: 'Bugün 20:00',
      venue: 'Beach Park',
      capacity: 6,
      hostName: 'Selin',
      visibility: PlanVisibility.public,
    );
    await LocalCampusFeedStore.sharePlanToOpenCommunity(
      authorId: 'current_user',
      authorName: 'Selin',
      planId: plan.id,
      planTitle: plan.title,
    );
    plan = await LocalPlanStore.markSharedToCommunity(plan.id);
    expect(plan.isSharedToCommunity, isTrue);

    final request = await LocalPlanStore.receiveJoinRequest(
      planId: plan.id,
      userId: 'mert',
      displayName: 'Mert',
      requestId: 'plan_req_mert',
    );
    await LocalNotificationStore.upsertPlanJoinRequest(
      requestId: request.id,
      planId: plan.id,
      planTitle: plan.title,
      actorUserId: request.userId,
      actorName: request.displayName,
    );

    plan = await LocalPlanStore.loadById(plan.id);
    expect(plan.participantProfiles.any((item) => item.id == 'mert'), isFalse);

    plan = await LocalPlanStore.respondToJoinRequest(
      requestId: request.id,
      accept: true,
    );
    expect(plan.participantProfiles.any((item) => item.id == 'mert'), isTrue);
    expect(plan.participants, 2);
  });

  test('private plan is not listed publicly', () async {
    SharedPreferences.setMockInitialValues({});

    final plan = await LocalPlanStore.create(
      neighborhoodId: 'lara',
      title: 'Özel masa oyunu',
      category: 'Oyun',
      time: 'Yarın 19:00',
      venue: 'Lara',
      capacity: 4,
      hostName: 'Selin',
      visibility: PlanVisibility.private,
    );

    expect(plan.isPublic, isFalse);
    expect(
      (await LocalPlanStore.loadForNeighborhood('lara'))
          .any((item) => item.id == plan.id),
      isTrue,
      reason: 'Owner can still see their own private plan.',
    );
  });

  test('Plus preview entitlement persists and can be cleared', () async {
    SharedPreferences.setMockInitialValues({});

    final entitlement = await LocalPlusStore.activatePreview(
      PlusBillingPeriod.yearly,
    );
    expect(entitlement.isActive, isTrue);
    expect(entitlement.isPreview, isTrue);
    expect((await LocalPlusStore.load()).period, PlusBillingPeriod.yearly);

    await LocalPlusStore.clear();
    expect((await LocalPlusStore.load()).isActive, isFalse);
  });
}
