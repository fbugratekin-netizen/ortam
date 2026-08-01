import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/profile/data/local_profile_link_store.dart';
import 'package:ortam_app/features/profile/domain/profile_link.dart';
import 'package:uuid/uuid.dart';

class ProfileLinksEditor extends StatefulWidget {
  const ProfileLinksEditor({
    required this.enabled,
    super.key,
  });

  final bool enabled;

  @override
  State<ProfileLinksEditor> createState() => ProfileLinksEditorState();
}

class ProfileLinksEditorState extends State<ProfileLinksEditor> {
  final _uuid = const Uuid();
  List<ProfileLink> _links = const [];
  bool _isLoading = true;
  bool _isSaving = false;

  Future<void> _load() async {
    final links = await LocalProfileLinkStore.loadOwn();
    if (!mounted) return;
    setState(() {
      _links = links.where((link) => _isSocial(link.provider)).toList();
      _isLoading = false;
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await LocalProfileLinkStore.saveOwn(_links);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _addLink() async {
    if (!widget.enabled || _isSaving) return;
    final existing = _links.map((item) => item.provider).toSet();
    final available = ProfileLinkProvider.values
        .where(_isSocial)
        .where((provider) => !existing.contains(provider))
        .toList(growable: false);
    if (available.isEmpty) {
      _message('Eklenebilecek tüm kartları zaten kullandın.');
      return;
    }

    ProfileLinkProvider selected = available.first;
    final controller = TextEditingController();
    final result = await showDialog<ProfileLink>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Profil kartı ekle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<ProfileLinkProvider>(
                initialValue: selected,
                decoration: const InputDecoration(labelText: 'Platform'),
                items: [
                  for (final provider in available)
                    DropdownMenuItem(
                      value: provider,
                      child: Text(provider.label),
                    ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setDialogState(() => selected = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Profil bağlantısı',
                  hintText: selected.hostHint,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Kart profilinde herkese görünür ve dokununca bu bağlantıyı açar. Eşleşme verisi için ayrıca izinli senkronizasyon gerekir.',
                style: TextStyle(
                  color: OrtamColors.textSecondary,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () {
                final url = LocalProfileLinkStore.normalizeUrl(
                  controller.text,
                  provider: selected,
                );
                if (url == null) {
                  _message('Geçerli bir bağlantı yazmalısın.');
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  ProfileLink(
                    id: _uuid.v4(),
                    provider: selected,
                    url: url,
                    position: _links.length,
                  ),
                );
              },
              child: const Text('Ekle'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;
    setState(() => _links = [..._links, result]);
  }

  void _toggle(ProfileLink link, bool value) {
    setState(() {
      _links = [
        for (final item in _links)
          if (item.id == link.id) item.copyWith(isVisible: value) else item,
      ];
    });
  }

  void _remove(ProfileLink link) {
    setState(() {
      _links = _links
          .where((item) => item.id != link.id)
          .toList(growable: false)
          .asMap()
          .entries
          .map((entry) => entry.value.copyWith(position: entry.key))
          .toList(growable: false);
    });
  }

  void _reorder(int oldIndex, int newIndex) {
    final updated = [..._links];
    final item = updated.removeAt(oldIndex);
    updated.insert(newIndex, item);
    setState(() {
      _links = updated
          .asMap()
          .entries
          .map((entry) => entry.value.copyWith(position: entry.key))
          .toList(growable: false);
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
        border: Border.all(color: OrtamColors.brand.withValues(alpha: 0.34)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Diğer profil bağlantıları',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Instagram, X ve kişisel web siten',
                      style: TextStyle(
                        color: OrtamColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: widget.enabled ? _addLink : null,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Kart ekle'),
              ),
            ],
          ),
          if (_links.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'Henüz başka profil bağlantısı eklemedin.',
                style: TextStyle(
                  color: OrtamColors.textSecondary,
                  height: 1.4,
                ),
              ),
            )
          else ...[
            const SizedBox(height: 8),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _links.length,
              onReorderItem: _reorder,
              itemBuilder: (context, index) {
                final link = _links[index];
                return Container(
                  key: ValueKey(link.id),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: OrtamColors.surfaceRaised,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: OrtamColors.border),
                  ),
                  child: ListTile(
                    dense: true,
                    leading:
                        Icon(_iconFor(link.provider), color: OrtamColors.brand),
                    title: Text(
                      link.label,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      Uri.tryParse(link.url)?.host ?? link.url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                          value: link.isVisible,
                          onChanged: widget.enabled
                              ? (value) => _toggle(link, value)
                              : null,
                        ),
                        IconButton(
                          tooltip: 'Kartı kaldır',
                          onPressed:
                              widget.enabled ? () => _remove(link) : null,
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                        ReorderableDragStartListener(
                          index: index,
                          enabled: widget.enabled,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_handle_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 4),
          const Text(
            'Bu bağlantılar ücretsizdir ve zevk eşleşmesinde kullanılmaz.',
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

IconData _iconFor(ProfileLinkProvider provider) {
  return switch (provider) {
    ProfileLinkProvider.spotify => Icons.graphic_eq_rounded,
    ProfileLinkProvider.letterboxd => Icons.movie_filter_rounded,
    ProfileLinkProvider.steam => Icons.sports_esports_rounded,
    ProfileLinkProvider.instagram => Icons.camera_alt_outlined,
    ProfileLinkProvider.x => Icons.alternate_email_rounded,
    ProfileLinkProvider.website => Icons.language_rounded,
  };
}

bool _isSocial(ProfileLinkProvider provider) => switch (provider) {
      ProfileLinkProvider.instagram ||
      ProfileLinkProvider.x ||
      ProfileLinkProvider.website =>
        true,
      _ => false,
    };
