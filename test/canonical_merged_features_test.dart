import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/discovery/application/single_flow_controller.dart';
import 'package:ortam_app/features/discovery/domain/single_flow_state.dart';
import 'package:ortam_app/features/profile/data/local_profile_link_store.dart';
import 'package:ortam_app/features/profile/domain/profile_link.dart';
import 'package:ortam_app/features/taste/data/local_taste_profile_store.dart';
import 'package:ortam_app/features/taste/domain/taste_matching_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('profile cards normalize and validate provider links', () {
    expect(
      LocalProfileLinkStore.normalizeUrl(
        'open.spotify.com/user/demo',
        provider: ProfileLinkProvider.spotify,
      ),
      'https://open.spotify.com/user/demo',
    );
    expect(
      LocalProfileLinkStore.normalizeUrl(
        'example.com/fake-spotify',
        provider: ProfileLinkProvider.spotify,
      ),
      isNull,
    );
    expect(LocalProfileLinkStore.normalizeUrl('not a url'), isNull);

    const link = ProfileLink(
      id: 'spotify-card',
      provider: ProfileLinkProvider.spotify,
      url: 'https://open.spotify.com/user/demo',
      position: 0,
    );
    final restored = ProfileLink.fromJson(link.toJson());
    expect(restored.provider, ProfileLinkProvider.spotify);
    expect(restored.isVisible, isTrue);
  });

  test('manual taste items are normalized for deterministic matching', () {
    final artist = LocalTasteProfileStore.createItem('  Arctic   Monkeys ', 0);
    expect(artist, isNotNull);
    expect(artist!.id, 'arctic monkeys');
    expect(artist.label, 'Arctic Monkeys');
    expect(artist.weight, 100);
  });

  test('taste matching cannot be enabled without a source', () {
    final settings = TasteMatchingSettings.defaults.copyWith(
      enabled: true,
      spotifyEnabled: false,
      moviesEnabled: false,
      gamesEnabled: false,
    );
    expect(settings.hasAnySource, isFalse);
    expect(settings.minimumScore, 60);
  });

  testWidgets('single match requires both approvals before room opens',
      (tester) async {
    final controller = SingleFlowController();
    controller.startSearch();
    expect(controller.state.stage, SingleStage.searching);

    await tester.pump(const Duration(seconds: 3));
    expect(controller.state.stage, SingleStage.candidate);

    controller.approveCandidate();
    expect(controller.state.stage, SingleStage.approval);
    expect(controller.state.currentUserApproved, isTrue);
    expect(controller.state.peerApproved, isFalse);

    controller.openApprovedRoom();
    expect(controller.state.stage, SingleStage.approval);

    await tester.pump(const Duration(seconds: 3));
    expect(controller.state.peerApproved, isTrue);
    expect(controller.state.stage, SingleStage.approval);

    controller.openApprovedRoom();
    expect(controller.state.stage, SingleStage.room);
    controller.dispose();
  });

  test('canonical migration enforces queue and mutual approval', () {
    final migration = File(
      'supabase/migrations/0011_profile_links_taste_match_approval_calls.sql',
    ).readAsStringSync();

    expect(migration, contains('single_search_queue'));
    expect(migration, contains('start_single_search'));
    expect(migration, contains('approve_single_match'));
    expect(migration, contains('mutual_approval_required'));
    expect(
      migration,
      contains('revoke execute on function public.ensure_single_conversation'),
    );
    expect(migration, contains('taste_similarity'));
    expect(migration, contains('call_provider_assignments'));
    expect(migration, contains('replace_my_profile_links'));
    expect(migration, contains('replace_user_taste_items'));
  });

  test('chat, calls and incoming gate preserve product contracts', () {
    final chat = File(
      'lib/features/chat/presentation/chat_room_screen.dart',
    ).readAsStringSync();
    final gateway = File(
      'supabase/functions/call-gateway/index.ts',
    ).readAsStringSync();
    final router = File('lib/core/router/app_router.dart').readAsStringSync();
    final app = File('lib/app/ortam_app.dart').readAsStringSync();

    expect(chat, contains("child: Text('Kendimden sil')"));
    expect(chat, contains("child: Text('Herkesten sil')"));
    expect(chat, contains('Genel sohbet kuralları'));
    expect(chat, contains("tooltip: 'Sesli arama'"));
    expect(chat, contains("tooltip: 'Görüntülü arama'"));
    expect(
        gateway, contains('Provider identity is intentionally not returned'));
    expect(app, contains('IncomingCallGate'));
    expect(router, contains('appRootNavigatorKey'));
    expect(router, isNot(contains('builder: (context, state, child)')));
    expect(router, contains('incomingCallId'));
  });
}
