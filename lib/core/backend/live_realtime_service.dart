import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/friends/data/local_friend_store.dart';
import 'package:ortam_app/features/invitations/data/local_duo_invite_store.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/notifications/data/local_notification_store.dart';
import 'package:ortam_app/features/university/data/local_campus_feed_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LiveRealtimeService {
  static final List<RealtimeChannel> _channels = [];
  static bool _started = false;

  static Future<void> initialize() async {
    if (_started || !await BackendMode.isLive()) return;
    _started = true;
    _watch(
      name: 'ortam-social-friends',
      tables: const ['friend_requests', 'friendships', 'friend_invites'],
      onChange: LocalFriendStore.notifyExternalChange,
    );
    _watch(
      name: 'ortam-social-duo',
      tables: const ['duo_invites', 'duo_lobbies', 'duo_lobby_members'],
      onChange: LocalDuoInviteStore.notifyExternalChange,
    );
    _watch(
      name: 'ortam-social-chat',
      tables: const [
        'conversations',
        'conversation_members',
        'messages',
        'message_receipts',
        'message_user_hides',
      ],
      onChange: LocalChatStore.notifyExternalChange,
    );
    _watch(
      name: 'ortam-social-plans',
      tables: const [
        'plans',
        'plan_members',
        'plan_join_requests',
        'plan_member_bans',
      ],
      onChange: LocalPlanStore.notifyExternalChange,
    );
    _watch(
      name: 'ortam-social-feed',
      tables: const [
        'campus_posts',
        'campus_post_likes',
        'campus_post_comments',
        'campus_comment_likes',
        'open_community_posts',
        'open_community_post_likes',
        'open_community_comments',
        'open_community_comment_likes',
      ],
      onChange: LocalCampusFeedStore.notifyExternalChange,
    );
    _watch(
      name: 'ortam-social-notifications',
      tables: const ['notifications'],
      onChange: LocalNotificationStore.notifyExternalChange,
    );
  }

  static void _watch({
    required String name,
    required List<String> tables,
    required void Function() onChange,
  }) {
    var channel = BackendMode.client.channel(name);
    for (final table in tables) {
      channel = channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => onChange(),
      );
    }
    _channels.add(channel.subscribe());
  }

  static Future<void> dispose() async {
    for (final channel in _channels) {
      await BackendMode.client.removeChannel(channel);
    }
    _channels.clear();
    _started = false;
  }
}
