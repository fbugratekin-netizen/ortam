import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:ortam_app/features/profile/domain/profile_link.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract final class LocalProfileLinkStore {
  static const _storageKey = 'profile_links_v1';

  static Future<List<ProfileLink>> loadOwn() async {
    final cached = await _loadLocal();
    if (!await BackendMode.isLive()) {
      return cached;
    }

    try {
      final rows = await BackendMode.client
          .from('profile_links')
          .select('id,provider,url,position,is_visible,custom_label')
          .eq('user_id', BackendMode.currentUserId)
          .order('position');
      final links = rows
          .whereType<Map>()
          .map(
            (row) => ProfileLink(
              id: row['id'] as String? ?? '',
              provider: _providerFrom(row['provider'] as String?),
              url: row['url'] as String? ?? '',
              position: (row['position'] as num?)?.toInt() ?? 0,
              isVisible: row['is_visible'] as bool? ?? true,
              customLabel: row['custom_label'] as String?,
            ),
          )
          .where((item) => item.id.isNotEmpty && item.url.isNotEmpty)
          .toList(growable: false);
      await _saveLocal(links);
      return links;
    } catch (_) {
      return cached;
    }
  }

  static Future<List<ProfileLink>> loadPublic(String userId) async {
    if (userId.trim().isEmpty) {
      return const [];
    }
    if (!SupabaseBootstrap.isInitialized ||
        await LocalSessionStore.isDemoMode()) {
      return _demoLinks(userId);
    }

    try {
      final rows = await Supabase.instance.client
          .from('profile_links')
          .select('id,provider,url,position,is_visible,custom_label')
          .eq('user_id', userId)
          .eq('is_visible', true)
          .order('position');
      return rows
          .whereType<Map>()
          .map(
            (row) => ProfileLink(
              id: row['id'] as String? ?? '',
              provider: _providerFrom(row['provider'] as String?),
              url: row['url'] as String? ?? '',
              position: (row['position'] as num?)?.toInt() ?? 0,
              isVisible: true,
              customLabel: row['custom_label'] as String?,
            ),
          )
          .where((item) => item.id.isNotEmpty && item.url.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return _demoLinks(userId);
    }
  }

  static Future<void> saveOwn(List<ProfileLink> links) async {
    final normalized = _normalize(links);
    if (await BackendMode.isLive()) {
      await BackendMode.client.rpc(
        'replace_my_profile_links',
        params: {
          'payload': normalized
              .map(
                (item) => {
                  'id': item.id,
                  'provider': item.provider.name,
                  'url': item.url,
                  'position': item.position,
                  'is_visible': item.isVisible,
                  'custom_label': item.customLabel,
                },
              )
              .toList(growable: false),
        },
      );
    }
    await _saveLocal(normalized);
  }

  static Future<void> clear() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(_storageKey);
  }

  static List<ProfileLink> _normalize(List<ProfileLink> links) {
    final seenProviders = <ProfileLinkProvider>{};
    final result = <ProfileLink>[];
    for (final item in links) {
      final url = normalizeUrl(item.url, provider: item.provider);
      if (url == null || seenProviders.contains(item.provider)) {
        continue;
      }
      seenProviders.add(item.provider);
      result.add(
        item.copyWith(
          url: url,
          position: result.length,
        ),
      );
    }
    return result;
  }

  static String? normalizeUrl(
    String raw, {
    ProfileLinkProvider? provider,
  }) {
    final value = raw.trim();
    if (value.isEmpty || RegExp(r'\s').hasMatch(value)) {
      return null;
    }
    final withScheme =
        value.startsWith('http://') || value.startsWith('https://')
            ? value
            : 'https://$value';
    final uri = Uri.tryParse(withScheme);
    if (uri == null ||
        !uri.hasScheme ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.trim().isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    if (provider != null && !_hostMatchesProvider(uri.host, provider)) {
      return null;
    }
    final normalized = uri.toString();
    final fragmentIndex = normalized.indexOf('#');
    return fragmentIndex == -1
        ? normalized
        : normalized.substring(0, fragmentIndex);
  }

  static bool _hostMatchesProvider(
    String rawHost,
    ProfileLinkProvider provider,
  ) {
    if (provider == ProfileLinkProvider.website) {
      return true;
    }
    final host = rawHost.toLowerCase();
    bool matches(String expected) =>
        host == expected || host.endsWith('.$expected');
    return switch (provider) {
      ProfileLinkProvider.spotify => matches('open.spotify.com'),
      ProfileLinkProvider.letterboxd => matches('letterboxd.com'),
      ProfileLinkProvider.steam =>
        matches('steamcommunity.com') || matches('store.steampowered.com'),
      ProfileLinkProvider.instagram => matches('instagram.com'),
      ProfileLinkProvider.x => matches('x.com') || matches('twitter.com'),
      ProfileLinkProvider.website => true,
    };
  }

  static ProfileLinkProvider _providerFrom(String? raw) {
    return ProfileLinkProvider.values.firstWhere(
      (item) => item.name == raw,
      orElse: () => ProfileLinkProvider.website,
    );
  }

  static Future<List<ProfileLink>> _loadLocal() async {
    final storage = await SharedPreferences.getInstance();
    await storage.reload();
    final encoded = storage.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) {
      return const [];
    }
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) {
        return const [];
      }
      return decoded
          .whereType<Map>()
          .map((item) => ProfileLink.fromJson(Map<String, Object?>.from(item)))
          .where((item) => item.id.isNotEmpty && item.url.isNotEmpty)
          .toList(growable: false)
        ..sort((a, b) => a.position.compareTo(b.position));
    } on FormatException {
      return const [];
    }
  }

  static Future<void> _saveLocal(List<ProfileLink> links) async {
    final storage = await SharedPreferences.getInstance();
    final saved = await storage.setString(
      _storageKey,
      jsonEncode(links.map((item) => item.toJson()).toList(growable: false)),
    );
    if (!saved) {
      throw StateError('Profil kartları yerel depolamaya yazılamadı.');
    }
  }

  static List<ProfileLink> _demoLinks(String userId) {
    if (userId == 'current_user') {
      return const [];
    }
    return const [
      ProfileLink(
        id: 'demo_spotify',
        provider: ProfileLinkProvider.spotify,
        url: 'https://open.spotify.com/',
        position: 0,
      ),
      ProfileLink(
        id: 'demo_letterboxd',
        provider: ProfileLinkProvider.letterboxd,
        url: 'https://letterboxd.com/',
        position: 1,
      ),
    ];
  }
}
