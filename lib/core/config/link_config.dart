import 'package:flutter/foundation.dart';
import 'package:ortam_app/core/config/app_environment.dart';

abstract final class LinkConfig {
  static String get publicBaseUrl {
    final configured = AppEnvironment.publicWebBaseUrl.trim();
    if (configured.isNotEmpty) return configured.replaceAll(RegExp(r'/+$'), '');
    if (kIsWeb && Uri.base.hasAuthority) {
      return '${Uri.base.scheme}://${Uri.base.authority}';
    }
    return 'https://ortam-app.web.app';
  }

  static String friendInvite(String token) =>
      '$publicBaseUrl/friend-invite/${Uri.encodeComponent(token)}';

  static String duoInvite(String token) =>
      '$publicBaseUrl/join/duo/${Uri.encodeComponent(token)}';
}
