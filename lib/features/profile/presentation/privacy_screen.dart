import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/info_banner.dart';
import 'package:ortam_app/features/profile/data/local_privacy_settings_store.dart';
import 'package:ortam_app/features/profile/data/profile_location_service.dart';
import 'package:ortam_app/features/profile/domain/privacy_settings.dart';

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  PrivacySettings _settings = PrivacySettings.defaults;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final saved = await LocalPrivacySettingsStore.load();
      if (!mounted) return;
      setState(() {
        _settings = saved;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _message('Gizlilik ayarları yüklenemedi.');
    }
  }

  Future<void> _update(PrivacySettings next) async {
    if (_isSaving) return;
    final previous = _settings;
    setState(() {
      _settings = next;
      _isSaving = true;
    });

    try {
      await LocalPrivacySettingsStore.save(next);
      final readBack = await LocalPrivacySettingsStore.load();
      if (!mounted) return;
      setState(() {
        _settings = readBack;
        _isSaving = false;
      });
      _message('Gizlilik ayarı kaydedildi.');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _settings = previous;
        _isSaving = false;
      });
      _message('Ayar kaydedilemedi. Tekrar dene.');
    }
  }

  Future<void> _setLocationEnabled(bool enabled) async {
    if (_isSaving) return;
    final previous = _settings;
    final next = _settings.copyWith(locationEnabled: enabled);
    setState(() {
      _settings = next;
      _isSaving = true;
    });
    try {
      await LocalPrivacySettingsStore.save(next);
      if (enabled) {
        await ProfileLocationService.enableAndSync();
      } else {
        await ProfileLocationService.disableAndClear();
      }
      final verified = await LocalPrivacySettingsStore.load();
      if (mounted) {
        setState(() {
          _settings = verified;
          _isSaving = false;
        });
        _message(
            enabled ? 'Yakındaki eşleşmeler açıldı.' : 'Konum verin silindi.');
      }
    } catch (_) {
      try {
        await LocalPrivacySettingsStore.save(previous);
      } catch (_) {}
      if (mounted) {
        setState(() {
          _settings = previous;
          _isSaving = false;
        });
        _message('Konum ayarı uygulanamadı. İzinleri kontrol et.');
      }
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Gizlilik ayarları'),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                children: [
                  InfoBanner(
                    message: _settings.anonymousMode
                        ? 'Anonim mod açık. Diğer kullanıcılar adın yerine “Anonim” etiketini görür.'
                        : 'Profil görünürlüğünü ve çevrimiçi bilgilerini buradan yönetebilirsin.',
                    color: OrtamColors.uni,
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _settings.anonymousMode,
                    onChanged: _isSaving
                        ? null
                        : (value) => _update(
                              _settings.copyWith(
                                anonymousMode: value,
                                showDistance:
                                    value ? false : _settings.showDistance,
                                showOnline:
                                    value ? false : _settings.showOnline,
                              ),
                            ),
                    secondary: const Icon(Icons.visibility_off_outlined),
                    title: const Text('Anonim kal'),
                    subtitle: const Text(
                      'Adın ve profil kimliğin eşleşme öncesinde gizlenir. Mesafe ve çevrimiçi durumu kapanır.',
                    ),
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _settings.locationEnabled,
                    onChanged: _isSaving ? null : _setLocationEnabled,
                    secondary: const Icon(Icons.near_me_outlined),
                    title: const Text('Yakındaki eşleşmeleri kullan'),
                    subtitle: const Text(
                      'Konumun güvenli aralık hesabında kullanılır; kesin koordinatın başka kullanıcılara gösterilmez.',
                    ),
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _settings.allowDiscovery,
                    onChanged: _isSaving
                        ? null
                        : (value) => _update(
                              _settings.copyWith(allowDiscovery: value),
                            ),
                    title: const Text('Keşfette görün'),
                    subtitle: const Text(
                        'Tekli ve Duo eşleşmelerinde profilin gösterilsin.'),
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _settings.showDistance,
                    onChanged: _isSaving || _settings.anonymousMode
                        ? null
                        : (value) => _update(
                              _settings.copyWith(showDistance: value),
                            ),
                    title: const Text('Yaklaşık mesafeyi göster'),
                    subtitle:
                        const Text('Kesin konum hiçbir zaman gösterilmez.'),
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _settings.showOnline,
                    onChanged: _isSaving || _settings.anonymousMode
                        ? null
                        : (value) => _update(
                              _settings.copyWith(showOnline: value),
                            ),
                    title: const Text('Çevrimiçi durumunu göster'),
                  ),
                  if (_isSaving) ...[
                    const SizedBox(height: 18),
                    const Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text('Kaydediliyor...'),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
