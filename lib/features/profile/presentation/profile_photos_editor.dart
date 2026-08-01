import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/profile/data/profile_photo_store.dart';
import 'package:ortam_app/features/profile/domain/profile_photo.dart';
import 'package:ortam_app/features/profile/presentation/profile_avatar.dart';

class ProfilePhotosEditor extends StatefulWidget {
  const ProfilePhotosEditor({this.enabled = true, super.key});

  final bool enabled;

  @override
  State<ProfilePhotosEditor> createState() => _ProfilePhotosEditorState();
}

class _ProfilePhotosEditorState extends State<ProfilePhotosEditor> {
  List<ProfilePhoto> _photos = const [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final photos = await ProfilePhotoStore.load();
      if (mounted) {
        setState(() {
          _photos = photos;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        _message('Fotoğraflar yüklenemedi.');
      }
    }
  }

  Future<void> _add() async {
    if (_busy || !widget.enabled) return;
    setState(() => _busy = true);
    try {
      final photos = await ProfilePhotoStore.pickAndUpload(context);
      if (mounted) setState(() => _photos = photos);
    } catch (error) {
      if (mounted) _message(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(ProfilePhoto photo) async {
    if (_busy || !widget.enabled) return;
    setState(() => _busy = true);
    try {
      await ProfilePhotoStore.remove(photo);
      await _load();
    } catch (_) {
      if (mounted) _message('Fotoğraf silinemedi. Tekrar dene.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (_busy || !widget.enabled) return;
    final previous = [..._photos];
    final next = [..._photos];
    next.insert(newIndex, next.removeAt(oldIndex));
    setState(() {
      _photos = next;
      _busy = true;
    });
    try {
      await ProfilePhotoStore.reorder(next);
    } catch (_) {
      if (mounted) {
        setState(() => _photos = previous);
        _message('Fotoğraf sırası kaydedilemedi.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OrtamColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrtamColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(
                child: Text('Profil fotoğrafları',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
            Text('${_photos.length}/6',
                style: const TextStyle(color: OrtamColors.textSecondary)),
          ]),
          const SizedBox(height: 5),
          const Text(
              'Sürükleyerek sırala. Yeni fotoğraflar güvenlik incelemesinden sonra profilde görünür.',
              style: TextStyle(color: OrtamColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 14),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_photos.isEmpty)
            const Text('Henüz ek fotoğraf yok.',
                style: TextStyle(color: OrtamColors.textSecondary))
          else
            SizedBox(
              height: 132,
              child: ReorderableListView.builder(
                scrollDirection: Axis.horizontal,
                buildDefaultDragHandles: false,
                itemCount: _photos.length,
                onReorderItem: _reorder,
                itemBuilder: (context, index) {
                  final photo = _photos[index];
                  return Padding(
                    key: ValueKey(photo.id),
                    padding: const EdgeInsets.only(right: 10),
                    child: SizedBox(
                      width: 98,
                      child: Column(children: [
                        Stack(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child:
                                ProfileAvatar(avatarUrl: photo.url, size: 92),
                          ),
                          Positioned(
                              right: 2,
                              top: 2,
                              child: IconButton.filled(
                                visualDensity: VisualDensity.compact,
                                iconSize: 15,
                                onPressed: _busy ? null : () => _remove(photo),
                                icon: const Icon(Icons.close_rounded),
                              )),
                          Positioned(
                              left: 2,
                              bottom: 2,
                              child: ReorderableDragStartListener(
                                index: index,
                                child: const DecoratedBox(
                                  decoration: BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle),
                                  child: Padding(
                                      padding: EdgeInsets.all(6),
                                      child: Icon(Icons.drag_indicator_rounded,
                                          size: 16)),
                                ),
                              )),
                        ]),
                        const SizedBox(height: 4),
                        Text(_status(photo),
                            maxLines: 1,
                            style: TextStyle(
                                fontSize: 10, color: _statusColor(photo))),
                      ]),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed:
                _busy || !widget.enabled || _photos.length >= 6 ? null : _add,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('Fotoğraf ekle'),
          ),
        ],
      ),
    );
  }

  String _status(ProfilePhoto photo) => switch (photo.moderation) {
        ProfilePhotoModeration.approved => 'Onaylandı',
        ProfilePhotoModeration.rejected => 'Reddedildi',
        ProfilePhotoModeration.pending => 'İnceleniyor',
      };
  Color _statusColor(ProfilePhoto photo) => switch (photo.moderation) {
        ProfilePhotoModeration.approved => OrtamColors.success,
        ProfilePhotoModeration.rejected => OrtamColors.danger,
        ProfilePhotoModeration.pending => OrtamColors.warning,
      };
}
