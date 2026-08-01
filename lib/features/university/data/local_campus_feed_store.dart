import 'dart:async';
import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/university/data/live_campus_feed_store.dart';
import 'package:ortam_app/features/university/domain/campus_post.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class LocalCampusFeedStore {
  static const openCommunityId = 'open_community';
  static const storageKey = 'campus_posts_v2';
  static const initializedKey = 'campus_posts_initialized_v2';
  static const _legacyStorageKey = 'campus_posts_v1';
  static final StreamController<void> _changes =
      StreamController<void>.broadcast();

  static Stream<void> get changes => _changes.stream;

  static void notifyExternalChange() => _changes.add(null);

  static const _legacyDemoPostIds = <String>{
    'akdeniz_post_coffee',
    'akdeniz_post_games',
  };

  static Future<List<CampusPost>> loadAll() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final initialized = storage.getBool(initializedKey) ?? false;
    final encoded = storage.getString(storageKey);
    if (!initialized && encoded == null) {
      final migrated = _decode(storage.getString(_legacyStorageKey))
          .where((item) => !_legacyDemoPostIds.contains(item.id))
          .toList(growable: false);
      await saveAll(migrated);
      return migrated;
    }
    if (encoded == null || encoded.isEmpty) return const [];
    return _decode(encoded);
  }

  static List<CampusPost> _decode(String? encoded) {
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      final posts = decoded
          .whereType<Map>()
          .map((item) => CampusPost.fromJson(Map<String, Object?>.from(item)))
          .where((item) => item.id.isNotEmpty)
          .toList();
      posts.sort((a, b) => b.createdAtEpoch.compareTo(a.createdAtEpoch));
      return posts;
    } on FormatException {
      return const [];
    }
  }

  static Future<List<CampusPost>> loadForUniversity(String universityId) async {
    if (await BackendMode.isLive()) {
      return LiveCampusFeedStore.loadForUniversity(universityId);
    }
    final posts = await loadAll();
    return posts
        .where((item) => item.universityId == universityId)
        .toList(growable: false);
  }

  static Future<List<CampusPost>> loadOpenCommunity() async {
    if (await BackendMode.isLive()) {
      return LiveCampusFeedStore.loadOpenCommunity();
    }
    return loadForUniversity(openCommunityId);
  }

  static Future<CampusPost?> findById(String postId) async {
    if (await BackendMode.isLive()) {
      return LiveCampusFeedStore.findById(postId);
    }
    final posts = await loadAll();
    for (final post in posts) {
      if (post.id == postId) return post;
    }
    return null;
  }

  static Future<CampusPost> createPost({
    required String universityId,
    required String authorId,
    required String authorName,
    required String body,
    String? sharedPlanId,
  }) async {
    if (await BackendMode.isLive()) {
      final post = sharedPlanId == null
          ? await LiveCampusFeedStore.createPost(
              universityId: universityId,
              body: body,
            )
          : await LiveCampusFeedStore.createOpenCommunityPost(
              body: body,
              sharedPlanId: sharedPlanId,
            );
      _changes.add(null);
      return post;
    }
    final post = CampusPost(
      id: 'post_${DateTime.now().microsecondsSinceEpoch}',
      universityId: universityId,
      authorId: authorId,
      authorName: authorName,
      body: body.trim(),
      createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
      likeCount: 0,
      likedByMe: false,
      comments: const [],
      sharedPlanId: sharedPlanId,
    );
    final posts = [post, ...await loadAll()];
    await saveAll(posts);
    return post;
  }

  static Future<CampusPost> createOpenCommunityPost({
    required String authorId,
    required String authorName,
    required String body,
  }) async {
    if (await BackendMode.isLive()) {
      final post =
          await LiveCampusFeedStore.createOpenCommunityPost(body: body);
      _changes.add(null);
      return post;
    }
    return createPost(
      universityId: openCommunityId,
      authorId: authorId,
      authorName: authorName,
      body: body,
    );
  }

  static Future<CampusPost> sharePlanToOpenCommunity({
    required String authorId,
    required String authorName,
    required String planId,
    required String planTitle,
  }) async {
    if (await BackendMode.isLive()) {
      final post = await LiveCampusFeedStore.createOpenCommunityPost(
        body: '$planTitle planına yeni kişiler arıyorum.',
        sharedPlanId: planId,
      );
      _changes.add(null);
      return post;
    }
    return createPost(
      universityId: openCommunityId,
      authorId: authorId,
      authorName: authorName,
      body: '$planTitle planına yeni kişiler arıyorum.',
      sharedPlanId: planId,
    );
  }

  static Future<void> deletePostsForPlan(String planId) async {
    if (await BackendMode.isLive()) {
      await LiveCampusFeedStore.deletePostsForPlan(planId);
      _changes.add(null);
      return;
    }
    final posts = [...await loadAll()]
      ..removeWhere((item) => item.sharedPlanId == planId);
    await saveAll(posts);
  }

  static Future<void> deletePost(String postId) async {
    if (await BackendMode.isLive()) {
      await LiveCampusFeedStore.deletePost(postId);
      _changes.add(null);
      return;
    }
    final posts = [...await loadAll()];
    final post = posts.where((item) => item.id == postId).firstOrNull;
    if (post == null || !post.mine) {
      throw StateError('Yalnızca kendi gönderini silebilirsin.');
    }
    posts.removeWhere((item) => item.id == postId);
    await saveAll(posts);
  }

  static Future<CampusPost> toggleLike(String postId) async {
    if (await BackendMode.isLive()) {
      final post = await LiveCampusFeedStore.toggleLike(postId);
      _changes.add(null);
      return post;
    }
    final posts = [...await loadAll()];
    final index = posts.indexWhere((item) => item.id == postId);
    if (index == -1) throw StateError('Gönderi bulunamadı.');
    final current = posts[index];
    final liked = !current.likedByMe;
    final updated = current.copyWith(
      likedByMe: liked,
      likeCount:
          (current.likeCount + (liked ? 1 : -1)).clamp(0, 999999).toInt(),
    );
    posts[index] = updated;
    await saveAll(posts);
    return updated;
  }

  static Future<CampusPost> addComment({
    required String postId,
    required String authorId,
    required String authorName,
    required String body,
    String? parentCommentId,
  }) async {
    if (await BackendMode.isLive()) {
      final post = await LiveCampusFeedStore.addComment(
        postId: postId,
        body: body,
        parentCommentId: parentCommentId,
      );
      _changes.add(null);
      return post;
    }
    final posts = [...await loadAll()];
    final index = posts.indexWhere((item) => item.id == postId);
    if (index == -1) throw StateError('Gönderi bulunamadı.');
    final current = posts[index];
    if (parentCommentId != null &&
        !current.comments.any((item) => item.id == parentCommentId)) {
      throw StateError('Yanıtlanacak yorum bulunamadı.');
    }
    final comment = CampusComment(
      id: 'comment_${DateTime.now().microsecondsSinceEpoch}',
      authorId: authorId,
      authorName: authorName,
      body: body.trim(),
      createdAtEpoch: DateTime.now().millisecondsSinceEpoch,
      parentCommentId: parentCommentId,
    );
    final updated = current.copyWith(
      comments: [...current.comments, comment],
    );
    posts[index] = updated;
    await saveAll(posts);
    return updated;
  }

  static Future<CampusPost> toggleCommentLike({
    required String postId,
    required String commentId,
  }) async {
    if (await BackendMode.isLive()) {
      final post = await LiveCampusFeedStore.toggleCommentLike(
        postId: postId,
        commentId: commentId,
      );
      _changes.add(null);
      return post;
    }
    final posts = [...await loadAll()];
    final index = posts.indexWhere((item) => item.id == postId);
    if (index == -1) throw StateError('Gönderi bulunamadı.');
    final current = posts[index];
    final updatedComments = current.comments.map((comment) {
      if (comment.id != commentId) return comment;
      final liked = !comment.likedByMe;
      return comment.copyWith(
        likedByMe: liked,
        likeCount:
            (comment.likeCount + (liked ? 1 : -1)).clamp(0, 999999).toInt(),
      );
    }).toList(growable: false);
    final updated = current.copyWith(comments: updatedComments);
    posts[index] = updated;
    await saveAll(posts);
    return updated;
  }

  static Future<CampusPost> deleteComment({
    required String postId,
    required String commentId,
  }) async {
    if (await BackendMode.isLive()) {
      final post = await LiveCampusFeedStore.deleteComment(
        postId: postId,
        commentId: commentId,
      );
      _changes.add(null);
      return post;
    }
    final posts = [...await loadAll()];
    final index = posts.indexWhere((item) => item.id == postId);
    if (index == -1) throw StateError('Gönderi bulunamadı.');
    final current = posts[index];
    final target =
        current.comments.where((item) => item.id == commentId).firstOrNull;
    if (target == null || target.authorId != 'current_user') {
      throw StateError('Yalnızca kendi yorumunu silebilirsin.');
    }
    final descendants = <String>{commentId};
    var changed = true;
    while (changed) {
      changed = false;
      for (final comment in current.comments) {
        if (comment.parentCommentId != null &&
            descendants.contains(comment.parentCommentId) &&
            descendants.add(comment.id)) {
          changed = true;
        }
      }
    }
    final updated = current.copyWith(
      comments: current.comments
          .where((item) => !descendants.contains(item.id))
          .toList(growable: false),
    );
    posts[index] = updated;
    await saveAll(posts);
    return updated;
  }

  static Future<void> saveAll(List<CampusPost> posts) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      storageKey,
      jsonEncode(posts.map((item) => item.toJson()).toList()),
    );
    if (!saved) throw StateError('Kampüs akışı kaydedilemedi.');
    await storage.setBool(initializedKey, true);
    await storage.remove(_legacyStorageKey);
    _changes.add(null);
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(storageKey);
    await storage.remove(initializedKey);
    await storage.remove(_legacyStorageKey);
    _changes.add(null);
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    if (!iterator.moveNext()) return null;
    return iterator.current;
  }
}
