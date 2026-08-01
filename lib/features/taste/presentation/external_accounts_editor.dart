import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/taste/data/external_account_store.dart';
import 'package:ortam_app/features/taste/domain/external_account.dart';
import 'package:ortam_app/features/taste/domain/taste_profile_data.dart';
import 'package:ortam_app/features/taste/presentation/taste_profile_editor.dart';
import 'package:ortam_app/features/taste/presentation/movie_taste_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class ExternalAccountsEditor extends StatefulWidget {
  const ExternalAccountsEditor({required this.enabled, super.key});

  final bool enabled;

  @override
  State<ExternalAccountsEditor> createState() => ExternalAccountsEditorState();
}

class ExternalAccountsEditorState extends State<ExternalAccountsEditor> {
  final _tasteKey = GlobalKey<TasteProfileEditorState>();
  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSubscription;
  List<ExternalAccount> _accounts = const [];
  bool _loading = true;
  bool _busy = false;
  bool _showFallback = false;
  String? _pendingState;
  ExternalAccountProvider? _pendingProvider;

  Future<void> save() async {
    if (_showFallback) await _tasteKey.currentState?.save();
  }

  @override
  void initState() {
    super.initState();
    _load();
    _listenForCallback();
  }

  Future<void> _listenForCallback() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      _pendingState = preferences.getString('external_oauth_pending_state');
      final providerName =
          preferences.getString('external_oauth_pending_provider');
      _pendingProvider = ExternalAccountProvider.values
          .where((value) => value.name == providerName)
          .firstOrNull;
      _linkSubscription = _appLinks.uriLinkStream.listen(_handleCallback);
      final initial = await _appLinks.getInitialLink();
      if (initial != null) await _handleCallback(initial);
    } catch (_) {
      // Deep links are unavailable on unsupported test/desktop hosts. Account
      // linking remains disabled by the live-backend guard on those hosts.
    }
  }

  Future<void> _handleCallback(Uri uri) async {
    if (uri.scheme != 'ortam' || uri.host != 'oauth' || _busy) return;
    final provider = _pendingProvider;
    final expectedState = _pendingState;
    final state = uri.queryParameters['state'] ?? '';
    if (provider == null || expectedState == null || state != expectedState) {
      _message('Hesap bağlantısı doğrulanamadı. İşlemi yeniden başlat.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ExternalAccountStore.completeAuthorization(
        provider: provider,
        state: state,
        proof: Map<String, String>.from(uri.queryParameters),
      );
      await ExternalAccountStore.refresh(provider);
      _pendingProvider = null;
      _pendingState = null;
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove('external_oauth_pending_state');
      await preferences.remove('external_oauth_pending_provider');
      await _load(showLoader: false);
      _message('${_label(provider)} hesabı bağlandı.');
    } catch (error) {
      _message('Hesap bağlanamadı: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load({bool showLoader = true}) async {
    if (showLoader && mounted) setState(() => _loading = true);
    try {
      final accounts = await ExternalAccountStore.loadOwn();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Bağlantılar yüklenemedi: $error');
    }
  }

  Future<void> _connect(ExternalAccountProvider provider) async {
    if (_busy || !widget.enabled) return;
    if (provider == ExternalAccountProvider.letterboxd) {
      await _connectLetterboxd();
      return;
    }
    setState(() => _busy = true);
    try {
      final request = await ExternalAccountStore.startAuthorization(
        provider: provider,
        redirectUri: Uri.parse('ortam://oauth/${provider.name}'),
      );
      _pendingProvider = provider;
      _pendingState = request.state;
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
          'external_oauth_pending_state', request.state);
      await preferences.setString(
        'external_oauth_pending_provider',
        provider.name,
      );
      final opened = await launchUrl(
        request.authorizationUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('Yetkilendirme sayfası açılamadı.');
    } catch (error) {
      _message('Bağlantı başlatılamadı: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connectLetterboxd() async {
    final controller = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Letterboxd profil bağlantısı'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: 'letterboxd.com/kullanici',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Doğrula'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (url == null || url.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      await ExternalAccountStore.connectLetterboxd(url);
      await _load(showLoader: false);
      _message('Letterboxd profili doğrulandı.');
    } catch (error) {
      _message('Profil doğrulanamadı: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh(ExternalAccount account) async {
    setState(() => _busy = true);
    try {
      if (account.provider != ExternalAccountProvider.letterboxd) {
        await ExternalAccountStore.refresh(account.provider);
      } else if (account.profileUrl != null) {
        await ExternalAccountStore.connectLetterboxd(account.profileUrl!);
      }
      await _load(showLoader: false);
      _message('Veriler yenilendi.');
    } catch (error) {
      _message('Yenileme başarısız: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect(ExternalAccount account) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${_label(account.provider)} bağlantısını kaldır?'),
        content: const Text(
          'Senkronize edilen veriler ve bu servise ait eşleşme kaynağı kaldırılır.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Bağlantıyı kaldır'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ExternalAccountStore.disconnect(account.provider);
      await _load(showLoader: false);
    } catch (error) {
      _message('Bağlantı kaldırılamadı: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _update(
    ExternalAccount account, {
    bool? visible,
    bool? matching,
    int? position,
  }) async {
    await ExternalAccountStore.updatePreferences(
      provider: account.provider,
      profileVisible: visible ?? account.profileVisible,
      matchingEnabled: matching ?? account.matchingEnabled,
      position: position ?? account.position,
    );
    await _load(showLoader: false);
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (_busy) return;
    final updated = [..._accounts];
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);
    setState(() => _accounts = updated);
    try {
      for (var index = 0; index < updated.length; index++) {
        await _update(updated[index], position: index);
      }
    } catch (error) {
      await _load(showLoader: false);
      _message('Sıralama kaydedilemedi: $error');
    }
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Bağlantılarım ve zevk servisleri',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 5),
        const Text(
          'Profilde gösterdiğin bağlantı ile eşleşmede kullandığın veri birbirinden bağımsızdır.',
          style: TextStyle(color: OrtamColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 14),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else ...[
          for (final provider in ExternalAccountProvider.values)
            if (!_accounts.any((item) => item.provider == provider)) ...[
              _DisconnectedServiceCard(
                provider: provider,
                enabled: widget.enabled && !_busy,
                onConnect: () => _connect(provider),
                onEditMovies: () => MovieTastePicker.show(context),
              ),
              const SizedBox(height: 10),
            ],
          if (_accounts.isNotEmpty)
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _accounts.length,
              onReorderItem: _reorder,
              itemBuilder: (context, index) {
                final account = _accounts[index];
                return Padding(
                  key: ValueKey(account.id),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ConnectedServiceCard(
                    account: account,
                    index: index,
                    enabled: widget.enabled && !_busy,
                    onVisible: (value) => _update(account, visible: value),
                    onMatching: (value) => _update(account, matching: value),
                    onRefresh: () => _refresh(account),
                    onDisconnect: () => _disconnect(account),
                    onEditMovies: () => MovieTastePicker.show(context),
                  ),
                );
              },
            ),
          const SizedBox(height: 4),
          _ProfilePreview(
            accounts: _accounts
                .where((account) => account.profileVisible)
                .toList(growable: false),
          ),
        ],
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () => setState(() => _showFallback = !_showFallback),
          icon: Icon(
            _showFallback ? Icons.expand_less : Icons.tune_rounded,
          ),
          label: const Text('Yedek manuel zevk seçimi'),
        ),
        if (_showFallback) ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Yalnızca servis bağlanamıyorsa, Steam profili gizliyse veya film verisini tamamlamak için kullan.',
              style: TextStyle(color: OrtamColors.textSecondary, fontSize: 11),
            ),
          ),
          TasteProfileEditor(
            key: _tasteKey,
            enabled: widget.enabled,
            sources: const [TasteProfileSource.music, TasteProfileSource.games],
          ),
        ],
      ],
    );
  }
}

class _ProfilePreview extends StatelessWidget {
  const _ProfilePreview({required this.accounts});
  final List<ExternalAccount> accounts;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OrtamColors.surfaceRaised.withValues(alpha: .72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OrtamColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.visibility_outlined, size: 17),
              SizedBox(width: 7),
              Text(
                'Profil ön izlemesi',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (accounts.isEmpty)
            const Text(
              'Profilinde gösterilecek bağlı servis yok.',
              style: TextStyle(color: OrtamColors.textSecondary, fontSize: 11),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final account in accounts)
                  Chip(
                    avatar: Icon(
                      _icon(account.provider),
                      size: 16,
                      color: _color(account.provider),
                    ),
                    label: Text(
                      account.username == null
                          ? _label(account.provider)
                          : '${_label(account.provider)} • @${account.username}',
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DisconnectedServiceCard extends StatelessWidget {
  const _DisconnectedServiceCard({
    required this.provider,
    required this.enabled,
    required this.onConnect,
    required this.onEditMovies,
  });

  final ExternalAccountProvider provider;
  final bool enabled;
  final VoidCallback onConnect;
  final VoidCallback onEditMovies;

  @override
  Widget build(BuildContext context) {
    return _ServiceSurface(
      provider: provider,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ServiceHeader(provider: provider),
          const SizedBox(height: 7),
          Text(
            _description(provider),
            style: const TextStyle(color: OrtamColors.textSecondary),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: enabled ? onConnect : null,
            icon: const Icon(Icons.link_rounded),
            label: Text(_connectLabel(provider)),
          ),
          if (provider == ExternalAccountProvider.letterboxd) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: enabled ? onEditMovies : null,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Film zevklerimi düzenle'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ConnectedServiceCard extends StatelessWidget {
  const _ConnectedServiceCard({
    required this.account,
    required this.index,
    required this.enabled,
    required this.onVisible,
    required this.onMatching,
    required this.onRefresh,
    required this.onDisconnect,
    required this.onEditMovies,
  });

  final ExternalAccount account;
  final int index;
  final bool enabled;
  final ValueChanged<bool> onVisible;
  final ValueChanged<bool> onMatching;
  final VoidCallback onRefresh;
  final VoidCallback onDisconnect;
  final VoidCallback onEditMovies;

  @override
  Widget build(BuildContext context) {
    return _ServiceSurface(
      provider: account.provider,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _ServiceHeader(provider: account.provider)),
              PopupMenuButton<String>(
                enabled: enabled,
                onSelected: (value) {
                  if (value == 'visible') onVisible(!account.profileVisible);
                  if (value == 'matching') onMatching(!account.matchingEnabled);
                  if (value == 'remove') onDisconnect();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'visible',
                    child: Text(
                      account.profileVisible
                          ? 'Profilden gizle'
                          : 'Profilde göster',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'matching',
                    child: Text(
                      account.matchingEnabled
                          ? 'Eşleşmede kullanma'
                          : 'Eşleşmede kullan',
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Bağlantıyı kaldır'),
                  ),
                ],
              ),
              ReorderableDragStartListener(
                index: index,
                enabled: enabled,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.drag_indicator_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.username == null
                          ? _statusLabel(account.status)
                          : '@${account.username} hesabı bağlı',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      account.lastSyncedAt == null
                          ? _statusLabel(account.status)
                          : 'Son güncelleme: ${_relative(account.lastSyncedAt!)}',
                      style: const TextStyle(
                        color: OrtamColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              _StatusDot(status: account.status),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: account.profileVisible,
            onChanged: enabled ? onVisible : null,
            title: const Text('Profili göster'),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: account.matchingEnabled,
            onChanged: enabled ? onMatching : null,
            title: const Text('Eşleşmede kullan'),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: enabled ? onRefresh : null,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Şimdi yenile'),
            ),
          ),
          if (account.provider == ExternalAccountProvider.letterboxd)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: enabled ? onEditMovies : null,
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Film zevklerimi düzenle'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ServiceSurface extends StatelessWidget {
  const _ServiceSurface({required this.provider, required this.child});
  final ExternalAccountProvider provider;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: OrtamColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _color(provider).withValues(alpha: .45)),
          boxShadow: [
            BoxShadow(
              color: _color(provider).withValues(alpha: .08),
              blurRadius: 24,
            ),
          ],
        ),
        child: child,
      );
}

class _ServiceHeader extends StatelessWidget {
  const _ServiceHeader({required this.provider});
  final ExternalAccountProvider provider;
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _color(provider).withValues(alpha: .16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_icon(provider), color: _color(provider)),
          ),
          const SizedBox(width: 10),
          Text(
            _label(provider),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
        ],
      );
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status});
  final ExternalAccountStatus status;
  @override
  Widget build(BuildContext context) {
    final good = status == ExternalAccountStatus.connected;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: (good ? OrtamColors.brand : OrtamColors.warning)
            .withValues(alpha: .14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          color: good ? OrtamColors.brand : OrtamColors.warning,
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

String _label(ExternalAccountProvider value) => switch (value) {
      ExternalAccountProvider.spotify => 'Spotify',
      ExternalAccountProvider.letterboxd => 'Letterboxd',
      ExternalAccountProvider.steam => 'Steam',
    };
String _description(ExternalAccountProvider value) => switch (value) {
      ExternalAccountProvider.spotify => 'Müzik zevkini otomatik senkronize et',
      ExternalAccountProvider.letterboxd =>
        'Profil bağlantını ekle ve favori filmlerini seç',
      ExternalAccountProvider.steam =>
        'Oyunlarını ve oynama sürelerini eşleşmede kullan',
    };
String _connectLabel(ExternalAccountProvider value) => switch (value) {
      ExternalAccountProvider.spotify => 'Spotify’ı bağla',
      ExternalAccountProvider.letterboxd => 'Profil bağlantısı ekle',
      ExternalAccountProvider.steam => 'Steam’i bağla',
    };
IconData _icon(ExternalAccountProvider value) => switch (value) {
      ExternalAccountProvider.spotify => Icons.graphic_eq_rounded,
      ExternalAccountProvider.letterboxd => Icons.movie_filter_rounded,
      ExternalAccountProvider.steam => Icons.sports_esports_rounded,
    };
Color _color(ExternalAccountProvider value) => switch (value) {
      ExternalAccountProvider.spotify => const Color(0xFF1ED760),
      ExternalAccountProvider.letterboxd => const Color(0xFFFF8000),
      ExternalAccountProvider.steam => const Color(0xFF66C0F4),
    };
String _statusLabel(ExternalAccountStatus value) => switch (value) {
      ExternalAccountStatus.connected => 'Bağlandı',
      ExternalAccountStatus.syncing => 'Senkronize ediliyor',
      ExternalAccountStatus.syncPending => 'Senkronizasyon bekliyor',
      ExternalAccountStatus.privateProfile => 'Gizli profil',
      ExternalAccountStatus.expired => 'Bağlantı süresi doldu',
      ExternalAccountStatus.error => 'Bağlantı hatası',
      ExternalAccountStatus.disconnected => 'Bağlı değil',
    };
String _relative(DateTime value) {
  final difference = DateTime.now().difference(value.toLocal());
  if (difference.inMinutes < 2) return 'Şimdi';
  if (difference.inHours < 1) return '${difference.inMinutes} dk önce';
  if (difference.inDays < 1) return 'Bugün';
  return '${difference.inDays} gün önce';
}
