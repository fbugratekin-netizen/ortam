import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/taste/data/local_taste_profile_store.dart';
import 'package:ortam_app/features/taste/domain/taste_profile_data.dart';

class TasteProfileEditor extends StatefulWidget {
  const TasteProfileEditor({
    required this.enabled,
    this.sources = TasteProfileSource.values,
    super.key,
  });

  final bool enabled;
  final List<TasteProfileSource> sources;

  @override
  State<TasteProfileEditor> createState() => TasteProfileEditorState();
}

class TasteProfileEditorState extends State<TasteProfileEditor> {
  TasteProfileData _data = const TasteProfileData();
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await LocalTasteProfileStore.load();
    if (!mounted) return;
    setState(() {
      _data = data;
      _isLoading = false;
    });
  }

  Future<void> save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await LocalTasteProfileStore.save(_data);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _add(TasteProfileSource source) async {
    if (!widget.enabled || _isSaving) return;
    final current = _data.itemsFor(source);
    if (current.length >= 20) {
      _message('${source.label} için en fazla 20 seçim ekleyebilirsin.');
      return;
    }
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${source.label} zevki ekle'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          maxLength: 80,
          decoration: InputDecoration(hintText: source.addHint),
          onSubmitted: (text) => Navigator.pop(dialogContext, text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    final item = LocalTasteProfileStore.createItem(value, current.length);
    if (item == null) {
      _message('2–80 karakter arasında geçerli bir ad yaz.');
      return;
    }
    if (current.any((existing) => existing.id == item.id)) {
      _message('Bu seçim zaten ekli.');
      return;
    }
    setState(() => _data = _data.replace(source, [...current, item]));
  }

  void _remove(TasteProfileSource source, TasteProfileItem item) {
    setState(() {
      _data = _data.replace(
        source,
        _data
            .itemsFor(source)
            .where((existing) => existing.id != item.id)
            .toList(growable: false),
      );
    });
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OrtamColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrtamColors.warning.withValues(alpha: 0.34)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Zevk profilin',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          const Text(
            'Herkes ücretsiz doldurabilir. Yalnız Plus kullanıcıları ortak zevkleri eşleşme filtresi olarak kullanır.',
            style: TextStyle(
              color: OrtamColors.textSecondary,
              fontSize: 11,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          for (final source in widget.sources) ...[
            _TasteSourceEditor(
              source: source,
              items: _data.itemsFor(source),
              enabled: widget.enabled && !_isSaving,
              onAdd: () => _add(source),
              onRemove: (item) => _remove(source, item),
            ),
            if (source != widget.sources.last) const SizedBox(height: 12),
          ],
          const SizedBox(height: 10),
          const Text(
            'Manuel seçimler standart kimliklere dönüştürülür. Spotify/Letterboxd/Steam izinli senkronizasyonları bağlandığında aynı motor gerçek platform kimliklerini kullanır.',
            style: TextStyle(
              color: OrtamColors.textMuted,
              fontSize: 10,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _TasteSourceEditor extends StatelessWidget {
  const _TasteSourceEditor({
    required this.source,
    required this.items,
    required this.enabled,
    required this.onAdd,
    required this.onRemove,
  });

  final TasteProfileSource source;
  final List<TasteProfileItem> items;
  final bool enabled;
  final VoidCallback onAdd;
  final ValueChanged<TasteProfileItem> onRemove;

  @override
  Widget build(BuildContext context) {
    final icon = switch (source) {
      TasteProfileSource.music => Icons.graphic_eq_rounded,
      TasteProfileSource.movies => Icons.movie_filter_rounded,
      TasteProfileSource.games => Icons.sports_esports_rounded,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: OrtamColors.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${source.label} (${items.length})',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            TextButton.icon(
              onPressed: enabled ? onAdd : null,
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Ekle'),
            ),
          ],
        ),
        if (items.isEmpty)
          const Text(
            'Henüz seçim yok.',
            style: TextStyle(color: OrtamColors.textMuted, fontSize: 11),
          )
        else
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final item in items)
                InputChip(
                  label: Text(item.label),
                  onDeleted: enabled ? () => onRemove(item) : null,
                ),
            ],
          ),
      ],
    );
  }
}
