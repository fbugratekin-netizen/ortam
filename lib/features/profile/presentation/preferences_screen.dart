import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/info_banner.dart';
import 'package:ortam_app/core/widgets/ortam_choice_chip.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:ortam_app/features/neighborhood/data/neighborhood_catalog_store.dart';
import 'package:ortam_app/features/profile/data/local_discovery_preferences_store.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/profile/domain/discovery_preferences.dart';
import 'package:ortam_app/features/profile/domain/user_profile_data.dart';

class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({super.key});

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  static const _availableInterests = [
    'Kahve',
    'Müzik',
    'Seyahat',
    'Spor',
    'Yürüyüş',
    'Sinema',
    'Kitap',
    'Oyun',
    'Teknoloji',
    'Yemek',
    'Fotoğraf',
    'Dans',
  ];

  RangeValues _ages = const RangeValues(18, 27);
  double _distance = 8;
  bool _verifiedOnly = true;
  String _purpose = 'Yeni arkadaş';
  String _neighborhoodId = 'konyaalti';
  String _gender = 'unspecified';
  final Set<String> _preferredGenders = {};
  final Set<String> _interests = {};
  UserProfileData _profile = UserProfileData.defaults;
  List<NeighborhoodInfo> _neighborhoods = const [];
  bool _isLoading = true;
  bool _isSaving = false;
  bool _savedSuccessfully = false;

  @override
  void initState() {
    super.initState();
    _loadSavedPreferences();
  }

  Future<void> _loadSavedPreferences() async {
    try {
      final results = await Future.wait<Object>([
        LocalDiscoveryPreferencesStore.load(),
        LocalProfileStore.load(),
        NeighborhoodCatalogStore.load(),
      ]);
      final saved = results[0] as DiscoveryPreferences;
      final profile = results[1] as UserProfileData;
      final neighborhoods = results[2] as List<NeighborhoodInfo>;
      if (!mounted) return;
      setState(() {
        _ages = RangeValues(
          saved.minimumAge.toDouble(),
          saved.maximumAge.toDouble(),
        );
        _distance = saved.maximumDistanceKm.toDouble();
        _verifiedOnly = saved.verifiedOnly;
        _purpose = saved.purpose;
        _neighborhoodId = saved.neighborhoodId;
        _gender = saved.gender;
        _preferredGenders
          ..clear()
          ..addAll(saved.preferredGenders);
        _profile = profile;
        _neighborhoods = neighborhoods;
        if (neighborhoods.isNotEmpty &&
            !neighborhoods.any((item) => item.id == _neighborhoodId)) {
          _neighborhoodId = neighborhoods.first.id;
        }
        _interests
          ..clear()
          ..addAll(profile.interests);
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showMessage('Tercihler yüklenemedi. Varsayılan değerler gösteriliyor.');
    }
  }

  void _markDirty(VoidCallback change) {
    setState(() {
      change();
      _savedSuccessfully = false;
    });
  }

  Future<void> _savePreferences() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    final preferences = DiscoveryPreferences(
      purpose: _purpose,
      minimumAge: _ages.start.round(),
      maximumAge: _ages.end.round(),
      maximumDistanceKm: _distance.round(),
      verifiedOnly: _verifiedOnly,
      neighborhoodId: _neighborhoodId,
      gender: _gender,
      preferredGenders: _preferredGenders,
    );
    final profile = _profile.copyWith(
      interests: _interests.toList(growable: false),
    );

    try {
      await LocalDiscoveryPreferencesStore.save(preferences);
      await LocalProfileStore.save(profile);
      final readBackPreferences = await LocalDiscoveryPreferencesStore.load();
      final readBackProfile = await LocalProfileStore.load();
      if (!mounted) return;
      setState(() {
        _ages = RangeValues(
          readBackPreferences.minimumAge.toDouble(),
          readBackPreferences.maximumAge.toDouble(),
        );
        _distance = readBackPreferences.maximumDistanceKm.toDouble();
        _verifiedOnly = readBackPreferences.verifiedOnly;
        _purpose = readBackPreferences.purpose;
        _neighborhoodId = readBackPreferences.neighborhoodId;
        _gender = readBackPreferences.gender;
        _preferredGenders
          ..clear()
          ..addAll(readBackPreferences.preferredGenders);
        _profile = readBackProfile;
        _interests
          ..clear()
          ..addAll(readBackProfile.interests);
        _isSaving = false;
        _savedSuccessfully = true;
      });
      _showMessage('Tanışma tercihleri ve hobilerin kaydedildi.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage('Tercihler kaydedilemedi. Tekrar dene.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Tanışma tercihleri'),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
                children: [
                  const InfoBanner(
                    message:
                        'Buradaki semt, yaş, mesafe, amaç ve hobiler Tekli, Duo ve Uni akışlarında ortak kullanılır.',
                    color: OrtamColors.duo,
                  ),
                  const SizedBox(height: 22),
                  const _SectionTitle('Amaç'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final value in const [
                        'Yeni arkadaş',
                        'Şimdi sohbet',
                        'Kahve',
                        'Bu akşam çık',
                        'Sosyalleş',
                      ])
                        OrtamChoiceChip(
                          label: value,
                          selected: _purpose == value,
                          onSelected: _isSaving
                              ? null
                              : (_) => _markDirty(() => _purpose = value),
                          accentColor: OrtamColors.duo,
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle('Ben ve görmek istediğim kişiler'),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _gender,
                    decoration: const InputDecoration(labelText: 'Cinsiyetim'),
                    items: const [
                      DropdownMenuItem(
                          value: 'unspecified',
                          child: Text('Belirtmek istemiyorum')),
                      DropdownMenuItem(value: 'woman', child: Text('Kadın')),
                      DropdownMenuItem(value: 'man', child: Text('Erkek')),
                      DropdownMenuItem(
                          value: 'non_binary', child: Text('Non-binary')),
                    ],
                    onChanged: _isSaving
                        ? null
                        : (value) {
                            if (value != null) {
                              _markDirty(() => _gender = value);
                            }
                          },
                  ),
                  const SizedBox(height: 12),
                  const Text('Eşleşmede göster',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final entry in const {
                        'woman': 'Kadınlar',
                        'man': 'Erkekler',
                        'non_binary': 'Non-binary'
                      }.entries)
                        OrtamChoiceChip(
                          label: entry.value,
                          selected: _preferredGenders.contains(entry.key),
                          onSelected: _isSaving
                              ? null
                              : (selected) => _markDirty(() {
                                    if (selected) {
                                      _preferredGenders.add(entry.key);
                                    } else {
                                      _preferredGenders.remove(entry.key);
                                    }
                                  }),
                          accentColor: OrtamColors.uni,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                      _preferredGenders.isEmpty
                          ? 'Seçim yoksa herkes gösterilir.'
                          : 'Yalnız seçtiğin gruplar karşılıklı tercihler sağlandığında gösterilir.',
                      style: const TextStyle(
                          color: OrtamColors.textSecondary, fontSize: 12)),
                  const SizedBox(height: 24),
                  const _SectionTitle('Tercih edilen semt'),
                  const SizedBox(height: 10),
                  if (_neighborhoods.isEmpty)
                    const InfoBanner(
                      message:
                          'Aktif semt bulunamadı. Semt kataloğu güncellendiğinde buradan seçebilirsin.',
                      color: OrtamColors.neighborhood,
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue: _neighborhoodId,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                      items: [
                        for (final neighborhood in _neighborhoods)
                          DropdownMenuItem(
                            value: neighborhood.id,
                            child: Text(neighborhood.name),
                          ),
                      ],
                      onChanged: _isSaving
                          ? null
                          : (value) {
                              if (value == null) return;
                              _markDirty(() => _neighborhoodId = value);
                            },
                    ),
                  const SizedBox(height: 24),
                  Text(
                    'Yaş aralığı: ${_ages.start.round()}–${_ages.end.round()}',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  RangeSlider(
                    values: _ages,
                    min: 18,
                    max: 65,
                    divisions: 47,
                    labels: RangeLabels(
                      _ages.start.round().toString(),
                      _ages.end.round().toString(),
                    ),
                    activeColor: OrtamColors.duo,
                    onChanged: _isSaving
                        ? null
                        : (value) => _markDirty(() => _ages = value),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Maksimum mesafe: ${_distance.round()} km',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  Slider(
                    value: _distance,
                    min: 1,
                    max: 50,
                    divisions: 49,
                    label: '${_distance.round()} km',
                    activeColor: OrtamColors.duo,
                    onChanged: _isSaving
                        ? null
                        : (value) => _markDirty(() => _distance = value),
                  ),
                  const SizedBox(height: 14),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _verifiedOnly,
                    onChanged: _isSaving
                        ? null
                        : (value) => _markDirty(() => _verifiedOnly = value),
                    title: const Text('Yalnızca doğrulanmış profiller'),
                    subtitle: const Text(
                      'Kimlik veya üniversite doğrulaması olan profiller',
                    ),
                  ),
                  const SizedBox(height: 22),
                  const _SectionTitle('Hobiler ve ilgi alanları'),
                  const SizedBox(height: 6),
                  const Text(
                    'Profilinde görünecek ve eşleşme kalitesinde kullanılacak alanları seç.',
                    style: TextStyle(
                      color: OrtamColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final interest in _availableInterests)
                        OrtamChoiceChip(
                          label: interest,
                          selected: _interests.contains(interest),
                          onSelected: _isSaving
                              ? null
                              : (selected) {
                                  _markDirty(() {
                                    if (selected) {
                                      _interests.add(interest);
                                    } else {
                                      _interests.remove(interest);
                                    }
                                  });
                                },
                          accentColor: OrtamColors.brand,
                        ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  FilledButton.icon(
                    onPressed: _isSaving ? null : _savePreferences,
                    icon: _isSaving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _savedSuccessfully
                                ? Icons.check_circle_rounded
                                : Icons.save_outlined,
                          ),
                    label: Text(
                      _isSaving
                          ? 'Kaydediliyor...'
                          : _savedSuccessfully
                              ? 'Kaydedildi'
                              : 'Tercihleri kaydet',
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
    );
  }
}
