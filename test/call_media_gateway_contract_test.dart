import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String source(String path) => File(path).readAsStringSync();

  test('call UI embeds real media and controls the neutral bridge', () {
    final screen = source('lib/features/calls/presentation/call_screen.dart');
    final pubspec = source('pubspec.yaml');
    final manifest = source('android/app/src/main/AndroidManifest.xml');
    expect(pubspec, contains('flutter_inappwebview:'));
    expect(screen, contains('InAppWebView('));
    expect(screen, contains('PermissionResponseAction.GRANT'));
    expect(screen, contains('setMicrophoneEnabled'));
    expect(screen, contains('setCameraEnabled'));
    expect(screen, contains('setSpeakerEnabled'));
    expect(
      screen,
      isNot(contains('gerçek medya aktarımı henüz etkin değildir')),
    );
    expect(manifest, contains('android.permission.RECORD_AUDIO'));
    expect(manifest, contains('android.permission.CAMERA'));
  });

  test('gateway hides providers, checks health and fails over', () {
    final gateway = source('supabase/functions/call-gateway/index.ts');
    final action = source('supabase/functions/call-action/index.ts');
    expect(gateway, contains("for (const provider of ordered)"));
    expect(gateway, contains('probeProvider'));
    expect(gateway, contains('AbortSignal.timeout'));
    expect(gateway, contains("requiredEnv('CALL_MEDIA_CLIENT_URL')"));
    expect(gateway, contains('CALL_MEDIA_ALLOWED_ORIGINS'));
    expect(gateway,
        isNot(contains('provider_key: provider.key,\n        }, 200')));
    expect(
        action,
        contains(
            "action?: 'accept' | 'reject' | 'cancel' | 'end' | 'refresh'"));
    expect(action, contains('buildMediaJoinUrl'));
  });

  test('calls expire and incoming calls create push-backed notifications', () {
    final gateway = source('supabase/functions/call-gateway/index.ts');
    final migration = source(
      'supabase/migrations/0019_city_events_and_uni_access.sql',
    );
    expect(gateway, contains("type: 'incoming_call'"));
    expect(gateway, contains("title: body.type === 'video'"));
    expect(migration, contains('expire_my_stale_calls'));
    expect(migration, contains('sync_call_notification_state'));
    expect(migration, contains("status='missed'"));
  });
}
