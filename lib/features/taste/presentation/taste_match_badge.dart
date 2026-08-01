import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/plus/data/local_plus_store.dart';
import 'package:ortam_app/features/plus/domain/plus_entitlement.dart';
import 'package:ortam_app/features/taste/data/local_taste_matching_store.dart';
import 'package:ortam_app/features/taste/domain/taste_matching_settings.dart';

class TasteMatchBadge extends StatefulWidget {
  const TasteMatchBadge({super.key});

  @override
  State<TasteMatchBadge> createState() => _TasteMatchBadgeState();
}

class _TasteMatchBadgeState extends State<TasteMatchBadge> {
  PlusEntitlement _entitlement = PlusEntitlement.inactive;
  TasteMatchingSettings _settings = TasteMatchingSettings.defaults;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entitlement = await LocalPlusStore.load();
    final settings = await LocalTasteMatchingStore.load();
    if (!mounted) return;
    setState(() {
      _entitlement = entitlement;
      _settings = settings;
      _isLoading = false;
    });
  }

  Future<void> _open() async {
    if (_isLoading) return;
    if (!_entitlement.isActive) {
      await _showLockedInfo();
      return;
    }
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
              Row(
                children: [
                  Icon(
                    _settings.enabled
                        ? Icons.check_circle_rounded
                        : Icons.pause_circle_rounded,
                    color: _settings.enabled
                        ? OrtamColors.brand
                        : OrtamColors.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _settings.enabled
                          ? 'Benzer zevklere göre eşleşme açık'
                          : 'Benzer zevklere göre eşleşme kapalı',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _sourceText(),
                style: const TextStyle(
                  color: OrtamColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Minimum ortak zevk: %${_settings.minimumScore}',
                style: const TextStyle(
                  color: OrtamColors.warning,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  context.push(AppRoutes.plus).then((_) => _load());
                },
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Özellik ayarlarını aç'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _sourceText() {
    final sources = <String>[];
    if (_settings.spotifyEnabled) sources.add('müzik');
    if (_settings.moviesEnabled) sources.add('film');
    if (_settings.gamesEnabled) sources.add('oyun');
    if (sources.isEmpty) return 'Henüz kaynak seçilmedi.';
    return '${sources.join(', ')} ortaklıkları uygun adayların sırasını etkiler.';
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
                size: 40,
              ),
              const SizedBox(height: 12),
              const Text(
                'Benzer zevklere göre eşleş',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const Text(
                'Profil kartları herkese ücretsizdir. ORTAM Plus, ortak müzik, film ve oyun verilerini temel filtrelerden geçen kişiler arasında eşleşme sıralamasında kullanır.',
                style: TextStyle(
                  color: OrtamColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  context.push(AppRoutes.plus).then((_) => _load());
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
    if (_isLoading) return const SizedBox(width: 24, height: 24);
    final isPlus = _entitlement.isActive;
    final isEnabled = isPlus && _settings.enabled;
    return Semantics(
      button: true,
      label: isPlus
          ? 'Benzer zevklere göre eşleşme ${isEnabled ? 'açık' : 'kapalı'}'
          : 'Benzer zevklere göre eşleşme Plus özelliği',
      child: Material(
        color: isEnabled
            ? OrtamColors.brand.withValues(alpha: 0.12)
            : OrtamColors.warning.withValues(alpha: 0.10),
        shape: StadiumBorder(
          side: BorderSide(
            color: isEnabled
                ? OrtamColors.brand.withValues(alpha: 0.55)
                : OrtamColors.warning.withValues(alpha: 0.45),
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: _open,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isEnabled
                      ? Icons.auto_awesome_rounded
                      : isPlus
                          ? Icons.auto_awesome_outlined
                          : Icons.lock_rounded,
                  size: 14,
                  color: isEnabled ? OrtamColors.brand : OrtamColors.warning,
                ),
                const SizedBox(width: 5),
                Text(
                  isEnabled
                      ? 'Zevk eşleşmesi açık'
                      : isPlus
                          ? 'Zevk eşleşmesi kapalı'
                          : 'Zevk eşleşmesi • PLUS',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: isEnabled ? OrtamColors.brand : OrtamColors.warning,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
