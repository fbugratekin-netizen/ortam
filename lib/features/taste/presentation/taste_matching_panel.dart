import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/plus/domain/plus_entitlement.dart';
import 'package:ortam_app/features/taste/data/local_taste_matching_store.dart';
import 'package:ortam_app/features/taste/domain/taste_matching_settings.dart';

class TasteMatchingPanel extends StatefulWidget {
  const TasteMatchingPanel({
    required this.entitlement,
    required this.onRequestPlus,
    super.key,
  });

  final PlusEntitlement entitlement;
  final VoidCallback onRequestPlus;

  @override
  State<TasteMatchingPanel> createState() => _TasteMatchingPanelState();
}

class _TasteMatchingPanelState extends State<TasteMatchingPanel> {
  TasteMatchingSettings _settings = TasteMatchingSettings.defaults;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await LocalTasteMatchingStore.load();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _isLoading = false;
    });
  }

  Future<void> _save(TasteMatchingSettings value) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await LocalTasteMatchingStore.save(value);
      if (!mounted) return;
      setState(() => _settings = value);
    } on StateError catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _showLockedInfo() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: OrtamColors.surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                color: OrtamColors.warning,
                size: 42,
              ),
              const SizedBox(height: 12),
              const Text(
                'Benzer zevklere göre eşleş',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const Text(
                'Spotify, film ve oyun ortaklıklarını kullanarak temel yaş, mesafe, semt ve güvenlik filtrelerinden geçen benzer zevkli kişileri eşleşme sırasında öne çıkarır.',
                style: TextStyle(
                  color: OrtamColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Profil kartlarını eklemek ve başkalarının kartlarını açmak ücretsizdir. Plus yalnızca ortak zevk verisini eşleşme sıralamasında kullanır.',
                style: TextStyle(
                  color: OrtamColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  widget.onRequestPlus();
                },
                icon: const Icon(Icons.workspace_premium_rounded),
                label: const Text('ORTAM Plus al'),
                style: FilledButton.styleFrom(
                  backgroundColor: OrtamColors.warning,
                  foregroundColor: Colors.black,
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPlus = widget.entitlement.isActive;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            OrtamColors.warning.withValues(alpha: 0.13),
            OrtamColors.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: OrtamColors.warning.withValues(alpha: 0.38),
        ),
      ),
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: OrtamColors.warning.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: OrtamColors.warning,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Benzer Zevklere Göre Eşleşme',
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Ortak müzik, film ve oyun zevkleri olan kişileri uygun adaylar arasında öne çıkarır.',
                            style: TextStyle(
                              color: OrtamColors.textSecondary,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isPlus)
                      Switch(
                        value: _settings.enabled,
                        onChanged: _isSaving
                            ? null
                            : (value) => _save(
                                  _settings.copyWith(enabled: value),
                                ),
                      )
                    else
                      const Chip(
                        avatar: Icon(Icons.lock_rounded, size: 15),
                        label: Text('PLUS'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (!isPlus)
                  OutlinedButton.icon(
                    onPressed: _showLockedInfo,
                    icon: const Icon(Icons.info_outline_rounded),
                    label: const Text('Nasıl çalıştığını gör'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                    ),
                  )
                else ...[
                  _SourceSwitch(
                    icon: Icons.graphic_eq_rounded,
                    label: 'Spotify / müzik',
                    value: _settings.spotifyEnabled,
                    enabled: !_isSaving,
                    onChanged: (value) => _save(
                      _settings.copyWith(spotifyEnabled: value),
                    ),
                  ),
                  _SourceSwitch(
                    icon: Icons.movie_filter_rounded,
                    label: 'Filmler',
                    value: _settings.moviesEnabled,
                    enabled: !_isSaving,
                    onChanged: (value) => _save(
                      _settings.copyWith(moviesEnabled: value),
                    ),
                  ),
                  _SourceSwitch(
                    icon: Icons.sports_esports_rounded,
                    label: 'Oyunlar',
                    value: _settings.gamesEnabled,
                    enabled: !_isSaving,
                    onChanged: (value) => _save(
                      _settings.copyWith(gamesEnabled: value),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Minimum ortak zevk',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        '%${_settings.minimumScore}',
                        style: const TextStyle(
                          color: OrtamColors.warning,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: _settings.minimumScore.toDouble(),
                    min: 40,
                    max: 90,
                    divisions: 10,
                    label: '%${_settings.minimumScore}',
                    onChanged: _isSaving
                        ? null
                        : (value) => setState(
                              () => _settings = _settings.copyWith(
                                minimumScore: value.round(),
                              ),
                            ),
                    onChangeEnd: _isSaving
                        ? null
                        : (value) => _save(
                              _settings.copyWith(
                                minimumScore: value.round(),
                              ),
                            ),
                  ),
                  const Text(
                    'Kart bağlantısı tek başına eşleşme verisi değildir. Gerçek skor yalnız kullanıcının izin verdiği senkronizasyon, içe aktarma veya ORTAM içindeki seçimlerden hesaplanır.',
                    style: TextStyle(
                      color: OrtamColors.textMuted,
                      fontSize: 10,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _SourceSwitch extends StatelessWidget {
  const _SourceSwitch({
    required this.icon,
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      secondary: Icon(icon, color: OrtamColors.warning),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      value: value,
      onChanged: enabled ? onChanged : null,
    );
  }
}
