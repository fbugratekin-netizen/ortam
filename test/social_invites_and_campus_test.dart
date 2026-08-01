import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/events/data/local_city_event_store.dart';
import 'package:ortam_app/features/friends/data/local_friend_store.dart';
import 'package:ortam_app/features/invitations/data/local_duo_invite_store.dart';
import 'package:ortam_app/features/invitations/domain/duo_invite.dart';
import 'package:ortam_app/features/university/data/local_campus_feed_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('friendship requires an accepted incoming request', () async {
    SharedPreferences.setMockInitialValues({});

    final firstCode = await LocalFriendStore.getOrCreateFriendCode();
    final secondCode = await LocalFriendStore.getOrCreateFriendCode();
    expect(firstCode, secondCode);
    expect(firstCode, hasLength(8));

    final request = await LocalFriendStore.receiveRequest(
      userId: 'lara',
      displayName: 'Lara',
      requestId: 'request_lara',
    );
    expect(await LocalFriendStore.loadFriendIds(), isNot(contains('lara')));

    await LocalFriendStore.respondToRequest(
      requestId: request.id,
      accept: true,
    );
    expect(await LocalFriendStore.loadFriendIds(), contains('lara'));

    await LocalFriendStore.removeFriend('lara');
    expect(await LocalFriendStore.loadFriendIds(), isNot(contains('lara')));
  });

  test('duo invite is created and accepted by code', () async {
    SharedPreferences.setMockInitialValues({});

    final invite = await LocalDuoInviteStore.create('Furkan');
    expect(invite.status, DuoInviteStatus.pending);
    expect(invite.code, hasLength(6));

    final accepted = await LocalDuoInviteStore.accept(
      code: invite.code,
      inviterName: invite.inviterName,
      joinedFriendName: 'Mert',
    );
    expect(accepted.status, DuoInviteStatus.accepted);
    expect(accepted.joinedFriendName, 'Mert');
  });

  test('campus post, nested comments, likes and deletes persist', () async {
    SharedPreferences.setMockInitialValues({});

    final post = await LocalCampusFeedStore.createPost(
      universityId: 'akdeniz',
      authorId: 'current_user',
      authorName: 'Furkan',
      body: 'Kampüs paylaşımı',
    );
    final liked = await LocalCampusFeedStore.toggleLike(post.id);
    expect(liked.likedByMe, isTrue);
    expect(liked.likeCount, 1);

    var updated = await LocalCampusFeedStore.addComment(
      postId: post.id,
      authorId: 'current_user',
      authorName: 'Furkan',
      body: 'Ana yorum',
    );
    final root = updated.comments.single;
    updated = await LocalCampusFeedStore.addComment(
      postId: post.id,
      authorId: 'current_user',
      authorName: 'Furkan',
      body: 'Alt yanıt',
      parentCommentId: root.id,
    );
    expect(updated.comments, hasLength(2));
    expect(updated.comments.last.parentCommentId, root.id);

    updated = await LocalCampusFeedStore.toggleCommentLike(
      postId: post.id,
      commentId: root.id,
    );
    expect(updated.comments.first.likedByMe, isTrue);
    expect(updated.comments.first.likeCount, 1);

    updated = await LocalCampusFeedStore.deleteComment(
      postId: post.id,
      commentId: root.id,
    );
    expect(updated.comments, isEmpty);

    await LocalCampusFeedStore.deletePost(post.id);
    expect(await LocalCampusFeedStore.findById(post.id), isNull);
  });

  test('city event save state persists and toggles', () async {
    SharedPreferences.setMockInitialValues({});

    expect(await LocalCityEventStore.loadSavedEventIds(), isEmpty);
    expect(await LocalCityEventStore.toggleSaved('event_1'), isTrue);
    expect(await LocalCityEventStore.loadSavedEventIds(), contains('event_1'));
    expect(await LocalCityEventStore.toggleSaved('event_1'), isFalse);
    expect(await LocalCityEventStore.loadSavedEventIds(), isEmpty);
  });

  test('legacy campus migration removes demo seeds and preserves user posts',
      () async {
    SharedPreferences.setMockInitialValues({
      'campus_posts_v1': jsonEncode([
        {
          'id': 'akdeniz_post_coffee',
          'universityId': 'akdeniz',
          'authorId': 'deniz',
          'authorName': 'Deniz',
          'body': 'Eski demo',
          'createdAtEpoch': 1,
          'likeCount': 0,
          'likedByMe': false,
          'comments': [],
        },
        {
          'id': 'user_post',
          'universityId': 'akdeniz',
          'authorId': 'current_user',
          'authorName': 'Furkan',
          'body': 'Kullanıcının gerçek yerel gönderisi',
          'createdAtEpoch': 2,
          'likeCount': 0,
          'likedByMe': false,
          'comments': [],
        },
      ]),
    });

    final posts = await LocalCampusFeedStore.loadAll();
    expect(posts, hasLength(1));
    expect(posts.single.id, 'user_post');
  });
}
