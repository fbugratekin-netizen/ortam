import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/profile/domain/profile_photo.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

abstract final class ProfilePhotoStore {
  static const _demoKey = 'profile_photos_v1';
  static final _picker = ImagePicker();
  static const _uuid = Uuid();

  static Future<List<ProfilePhoto>> load() async {
    if (await BackendMode.isLive()) {
      final rows = BackendParsers.rows(await BackendMode.client
          .from('profile_photos')
          .select(
              'id,storage_path,display_order,moderation_status,rejection_reason')
          .eq('user_id', BackendMode.currentUserId)
          .order('display_order'));
      return rows.map((row) {
        final path = BackendParsers.string(row['storage_path']);
        return ProfilePhoto(
          id: BackendParsers.string(row['id']),
          storagePath: path,
          url: BackendMode.client.storage.from('avatars').getPublicUrl(path),
          displayOrder: BackendParsers.integer(row['display_order']),
          moderation:
              _moderation(BackendParsers.string(row['moderation_status'])),
          rejectionReason:
              BackendParsers.string(row['rejection_reason']).isEmpty
                  ? null
                  : BackendParsers.string(row['rejection_reason']),
        );
      }).toList(growable: false);
    }
    final storage = await SharedPreferences.getInstance();
    final encoded = storage.getString(_demoKey);
    if (encoded == null) return const [];
    final decoded = jsonDecode(encoded);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map>()
        .map((row) => ProfilePhoto.fromJson(Map<String, Object?>.from(row)))
        .toList(growable: false);
  }

  static Future<List<ProfilePhoto>> pickAndUpload(BuildContext context) async {
    final current = await load();
    final remaining = 6 - current.length;
    if (remaining <= 0) {
      throw StateError('En fazla 6 profil fotoğrafı ekleyebilirsin.');
    }
    final selected =
        await _picker.pickMultiImage(imageQuality: 84, maxWidth: 1600);
    if (selected.isEmpty) return current;
    if (selected.length > remaining) {
      throw StateError('En fazla $remaining fotoğraf daha ekleyebilirsin.');
    }
    final next = [...current];
    for (final file in selected) {
      if (!context.mounted) return current;
      final cropped = await ImageCropper().cropImage(
        sourcePath: file.path,
        aspectRatio: const CropAspectRatio(ratioX: 4, ratioY: 5),
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 86,
        maxWidth: 1600,
        maxHeight: 2000,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Fotoğrafı kırp',
            toolbarColor: const Color(0xFF101018),
            toolbarWidgetColor: Colors.white,
            lockAspectRatio: true,
          ),
          IOSUiSettings(title: 'Fotoğrafı kırp', aspectRatioLockEnabled: true),
          WebUiSettings(context: context, presentStyle: WebPresentStyle.dialog),
        ],
      );
      if (cropped == null) continue;
      final bytes = await cropped.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        throw StateError('Her fotoğraf okunabilir ve en fazla 5 MB olmalı.');
      }
      const extension = 'jpg';
      final id = _uuid.v4();
      if (await BackendMode.isLive()) {
        final path = '${BackendMode.currentUserId}/photos/$id.$extension';
        await BackendMode.client.storage.from('avatars').uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: _contentType(extension)),
            );
        try {
          await BackendMode.client.from('profile_photos').insert({
            'id': id,
            'user_id': BackendMode.currentUserId,
            'storage_path': path,
            'display_order': next.length,
            'moderation_status': 'pending',
          });
        } catch (_) {
          await BackendMode.client.storage.from('avatars').remove([path]);
          rethrow;
        }
        next.add(ProfilePhoto(
          id: id,
          storagePath: path,
          url: BackendMode.client.storage.from('avatars').getPublicUrl(path),
          displayOrder: next.length,
          moderation: ProfilePhotoModeration.pending,
        ));
      } else {
        next.add(ProfilePhoto(
          id: id,
          storagePath: '',
          url: 'data:${_contentType(extension)};base64,${base64Encode(bytes)}',
          displayOrder: next.length,
          moderation: ProfilePhotoModeration.approved,
        ));
      }
    }
    if (!await BackendMode.isLive()) await _saveDemo(next);
    return next;
  }

  static Future<void> reorder(List<ProfilePhoto> photos) async {
    if (photos.length > 6) throw StateError('Geçersiz fotoğraf sırası.');
    if (await BackendMode.isLive()) {
      await BackendMode.client.rpc('reorder_my_profile_photos', params: {
        'target_photo_ids': photos.map((photo) => photo.id).toList(),
      });
    } else {
      await _saveDemo(photos);
    }
  }

  static Future<void> remove(ProfilePhoto photo) async {
    if (await BackendMode.isLive()) {
      await BackendMode.client.storage
          .from('avatars')
          .remove([photo.storagePath]);
      await BackendMode.client
          .from('profile_photos')
          .delete()
          .eq('id', photo.id)
          .eq('user_id', BackendMode.currentUserId);
      final remaining = await load();
      await reorder(remaining);
    } else {
      final remaining = [...await load()]
        ..removeWhere((item) => item.id == photo.id);
      await _saveDemo(remaining);
    }
  }

  static Future<void> _saveDemo(List<ProfilePhoto> photos) async {
    final normalized = [
      for (var index = 0; index < photos.length; index++)
        {...photos[index].toJson(), 'displayOrder': index},
    ];
    final storage = await SharedPreferences.getInstance();
    if (!await storage.setString(_demoKey, jsonEncode(normalized))) {
      throw StateError('Fotoğraf sırası kaydedilemedi.');
    }
  }

  static ProfilePhotoModeration _moderation(String value) => switch (value) {
        'approved' => ProfilePhotoModeration.approved,
        'rejected' => ProfilePhotoModeration.rejected,
        _ => ProfilePhotoModeration.pending,
      };
  static String _contentType(String extension) => switch (extension) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
}
