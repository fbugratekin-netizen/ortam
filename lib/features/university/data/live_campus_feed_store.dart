import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/university/domain/campus_post.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LiveCampusFeedStore {
  static const openCommunityId = 'open_community';

  static RealtimeChannel watch({
    required bool openCommunity,
    required void Function() onChange,
  }) =>
      BackendMode.client
          .channel(
            '${openCommunity ? 'open-community' : 'campus-feed'}-${BackendMode.currentUserId}',
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: openCommunity ? 'open_community_posts' : 'campus_posts',
            callback: (_) => onChange(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: openCommunity
                ? 'open_community_post_likes'
                : 'campus_post_likes',
            callback: (_) => onChange(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: openCommunity
                ? 'open_community_comments'
                : 'campus_post_comments',
            callback: (_) => onChange(),
          )
          .subscribe();

  static Future<List<CampusPost>> loadForUniversity(
      String universityKey) async {
    final university = await BackendMode.client
        .from('universities')
        .select('id')
        .eq('external_key', universityKey)
        .maybeSingle();
    if (university == null) return const [];
    return _loadCampusPosts(
        BackendParsers.string(university['id']), universityKey);
  }

  static Future<List<CampusPost>> loadOpenCommunity() async {
    final postRows = BackendParsers.rows(
      await BackendMode.client
          .from('open_community_posts')
          .select('id,author_id,body,shared_plan_id,created_at')
          .order('created_at', ascending: false),
    );
    return _hydrateOpenCommunity(postRows);
  }

  static Future<CampusPost?> findById(String postId) async {
    final open = await BackendMode.client
        .from('open_community_posts')
        .select('id,author_id,body,shared_plan_id,created_at')
        .eq('id', postId)
        .maybeSingle();
    if (open != null) {
      final posts = await _hydrateOpenCommunity([
        Map<String, dynamic>.from(open),
      ]);
      return posts.firstOrNull;
    }
    final campus = await BackendMode.client
        .from('campus_posts')
        .select('id,university_id,author_id,body,created_at')
        .eq('id', postId)
        .isFilter('deleted_at', null)
        .maybeSingle();
    if (campus == null) return null;
    final university = await BackendMode.client
        .from('universities')
        .select('external_key')
        .eq('id', campus['university_id'])
        .maybeSingle();
    final posts = await _hydrateCampus([
      Map<String, dynamic>.from(campus),
    ], BackendParsers.string(university?['external_key'], 'akdeniz'));
    return posts.firstOrNull;
  }

  static Future<CampusPost> createPost({
    required String universityId,
    required String body,
  }) async {
    final university = await BackendMode.client
        .from('universities')
        .select('id')
        .eq('external_key', universityId)
        .single();
    final inserted = await BackendMode.client
        .from('campus_posts')
        .insert({
          'university_id': university['id'],
          'author_id': BackendMode.currentUserId,
          'body': body.trim(),
        })
        .select('id,university_id,author_id,body,created_at')
        .single();
    final posts = await _hydrateCampus([
      Map<String, dynamic>.from(inserted),
    ], universityId);
    return posts.first;
  }

  static Future<CampusPost> createOpenCommunityPost({
    required String body,
    String? sharedPlanId,
  }) async {
    final inserted = await BackendMode.client
        .from('open_community_posts')
        .insert({
          'author_id': BackendMode.currentUserId,
          'body': body.trim(),
          'shared_plan_id': sharedPlanId,
        })
        .select('id,author_id,body,shared_plan_id,created_at')
        .single();
    final posts = await _hydrateOpenCommunity([
      Map<String, dynamic>.from(inserted),
    ]);
    return posts.first;
  }

  static Future<void> deletePostsForPlan(String planId) async {
    await BackendMode.client
        .from('open_community_posts')
        .delete()
        .eq('shared_plan_id', planId)
        .eq('author_id', BackendMode.currentUserId);
  }

  static Future<void> deletePost(String postId) async {
    final deletedOpen = await BackendMode.client
        .from('open_community_posts')
        .delete()
        .eq('id', postId)
        .eq('author_id', BackendMode.currentUserId)
        .select('id');
    if (BackendParsers.rows(deletedOpen).isNotEmpty) return;
    await BackendMode.client
        .from('campus_posts')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', postId)
        .eq('author_id', BackendMode.currentUserId);
  }

  static Future<CampusPost> toggleLike(String postId) async {
    final open = await BackendMode.client
        .from('open_community_posts')
        .select('id')
        .eq('id', postId)
        .maybeSingle();
    final table =
        open == null ? 'campus_post_likes' : 'open_community_post_likes';
    final existing = await BackendMode.client
        .from(table)
        .select('post_id')
        .eq('post_id', postId)
        .eq('user_id', BackendMode.currentUserId)
        .maybeSingle();
    if (existing == null) {
      await BackendMode.client.from(table).insert({
        'post_id': postId,
        'user_id': BackendMode.currentUserId,
      });
    } else {
      await BackendMode.client
          .from(table)
          .delete()
          .eq('post_id', postId)
          .eq('user_id', BackendMode.currentUserId);
    }
    return await findById(postId) ??
        (throw StateError('Gönderi yenilenemedi.'));
  }

  static Future<CampusPost> addComment({
    required String postId,
    required String body,
    String? parentCommentId,
  }) async {
    final open = await BackendMode.client
        .from('open_community_posts')
        .select('id')
        .eq('id', postId)
        .maybeSingle();
    final table =
        open == null ? 'campus_post_comments' : 'open_community_comments';
    await BackendMode.client.from(table).insert({
      'post_id': postId,
      'author_id': BackendMode.currentUserId,
      'body': body.trim(),
      'parent_comment_id': parentCommentId,
    });
    return await findById(postId) ?? (throw StateError('Yorum eklenemedi.'));
  }

  static Future<CampusPost> toggleCommentLike({
    required String postId,
    required String commentId,
  }) async {
    final open = await BackendMode.client
        .from('open_community_posts')
        .select('id')
        .eq('id', postId)
        .maybeSingle();
    final table =
        open == null ? 'campus_comment_likes' : 'open_community_comment_likes';
    final existing = await BackendMode.client
        .from(table)
        .select('comment_id')
        .eq('comment_id', commentId)
        .eq('user_id', BackendMode.currentUserId)
        .maybeSingle();
    if (existing == null) {
      await BackendMode.client.from(table).insert({
        'comment_id': commentId,
        'user_id': BackendMode.currentUserId,
      });
    } else {
      await BackendMode.client
          .from(table)
          .delete()
          .eq('comment_id', commentId)
          .eq('user_id', BackendMode.currentUserId);
    }
    return await findById(postId) ?? (throw StateError('Yorum yenilenemedi.'));
  }

  static Future<CampusPost> deleteComment({
    required String postId,
    required String commentId,
  }) async {
    final open = await BackendMode.client
        .from('open_community_posts')
        .select('id')
        .eq('id', postId)
        .maybeSingle();
    if (open == null) {
      await BackendMode.client
          .from('campus_post_comments')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', commentId)
          .eq('author_id', BackendMode.currentUserId);
    } else {
      await BackendMode.client
          .from('open_community_comments')
          .delete()
          .eq('id', commentId)
          .eq('author_id', BackendMode.currentUserId);
    }
    return await findById(postId) ?? (throw StateError('Yorum silinemedi.'));
  }

  static Future<List<CampusPost>> _loadCampusPosts(
    String universityId,
    String universityKey,
  ) async {
    final rows = BackendParsers.rows(
      await BackendMode.client
          .from('campus_posts')
          .select('id,university_id,author_id,body,created_at')
          .eq('university_id', universityId)
          .isFilter('deleted_at', null)
          .order('created_at', ascending: false),
    );
    return _hydrateCampus(rows, universityKey);
  }

  static Future<List<CampusPost>> _hydrateCampus(
    List<Map<String, dynamic>> posts,
    String universityKey,
  ) {
    return _hydrate(
      posts: posts,
      universityKey: universityKey,
      likeTable: 'campus_post_likes',
      commentTable: 'campus_post_comments',
      commentLikeTable: 'campus_comment_likes',
      commentsSupportSoftDelete: true,
    );
  }

  static Future<List<CampusPost>> _hydrateOpenCommunity(
    List<Map<String, dynamic>> posts,
  ) {
    return _hydrate(
      posts: posts,
      universityKey: openCommunityId,
      likeTable: 'open_community_post_likes',
      commentTable: 'open_community_comments',
      commentLikeTable: 'open_community_comment_likes',
      commentsSupportSoftDelete: false,
    );
  }

  static Future<List<CampusPost>> _hydrate({
    required List<Map<String, dynamic>> posts,
    required String universityKey,
    required String likeTable,
    required String commentTable,
    required String commentLikeTable,
    required bool commentsSupportSoftDelete,
  }) async {
    if (posts.isEmpty) return const [];
    final postIds = posts
        .map((row) => BackendParsers.string(row['id']))
        .toList(growable: false);
    final likes = BackendParsers.rows(
      await BackendMode.client
          .from(likeTable)
          .select('post_id,user_id')
          .inFilter('post_id', postIds),
    );
    final commentColumns = commentsSupportSoftDelete
        ? 'id,post_id,author_id,body,parent_comment_id,created_at,deleted_at'
        : 'id,post_id,author_id,body,parent_comment_id,created_at';
    final commentRows = BackendParsers.rows(
      await BackendMode.client
          .from(commentTable)
          .select(commentColumns)
          .inFilter('post_id', postIds)
          .order('created_at', ascending: true),
    );
    final comments = commentsSupportSoftDelete
        ? commentRows
            .where((row) => row['deleted_at'] == null)
            .toList(growable: false)
        : commentRows;
    final commentIds = comments
        .map((row) => BackendParsers.string(row['id']))
        .toList(growable: false);
    final commentLikes = commentIds.isEmpty
        ? const <Map<String, dynamic>>[]
        : BackendParsers.rows(
            await BackendMode.client
                .from(commentLikeTable)
                .select('comment_id,user_id')
                .inFilter('comment_id', commentIds),
          );
    final profileIds = <String>{};
    for (final post in posts) {
      profileIds.add(BackendParsers.string(post['author_id']));
    }
    for (final comment in comments) {
      profileIds.add(BackendParsers.string(comment['author_id']));
    }
    final names = await _profileNames(profileIds);
    final current = BackendMode.currentUserId;

    return posts.map((post) {
      final postId = BackendParsers.string(post['id']);
      final authorId = BackendParsers.string(post['author_id']);
      final postLikes = likes.where(
        (row) => BackendParsers.string(row['post_id']) == postId,
      );
      final postComments = comments
          .where((row) => BackendParsers.string(row['post_id']) == postId)
          .map((comment) {
        final commentId = BackendParsers.string(comment['id']);
        final author = BackendParsers.string(comment['author_id']);
        final matchingLikes = commentLikes.where(
          (like) => BackendParsers.string(like['comment_id']) == commentId,
        );
        return CampusComment(
          id: commentId,
          authorId: author == current ? 'current_user' : author,
          authorName:
              author == current ? 'Sen' : names[author] ?? 'ORTAM kullanıcısı',
          body: BackendParsers.string(comment['body']),
          createdAtEpoch: BackendParsers.epoch(comment['created_at']),
          parentCommentId: comment['parent_comment_id'] as String?,
          likeCount: matchingLikes.length,
          likedByMe: matchingLikes.any(
            (like) => BackendParsers.string(like['user_id']) == current,
          ),
        );
      }).toList(growable: false);
      return CampusPost(
        id: postId,
        universityId: universityKey,
        authorId: authorId == current ? 'current_user' : authorId,
        authorName: authorId == current
            ? 'Sen'
            : names[authorId] ?? 'ORTAM kullanıcısı',
        body: BackendParsers.string(post['body']),
        createdAtEpoch: BackendParsers.epoch(post['created_at']),
        likeCount: postLikes.length,
        likedByMe: postLikes.any(
          (like) => BackendParsers.string(like['user_id']) == current,
        ),
        comments: postComments,
        sharedPlanId: post['shared_plan_id'] as String?,
      );
    }).toList(growable: false);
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
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
