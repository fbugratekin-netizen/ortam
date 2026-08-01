import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/storage/local_session_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileAvatarResult {
  const ProfileAvatarResult({required this.avatarUrl});

  final String avatarUrl;
}

abstract final class ProfileAvatarService {
  static final ImagePicker _picker = ImagePicker();

  static Future<ProfileAvatarResult?> pickAndSave() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 82,
    );
    if (file == null) return null;

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw StateError('Seçilen fotoğraf okunamadı.');
    }
    if (bytes.length > 5 * 1024 * 1024) {
      throw StateError('Profil fotoğrafı en fazla 5 MB olabilir.');
    }

    if (!await LocalSessionStore.isDemoMode() &&
        SupabaseBootstrap.isInitialized) {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        throw StateError('Fotoğraf yüklemek için oturum gerekli.');
      }

      final extension = _extension(file.name);
      final path = '${user.id}/avatar.$extension';
      await client.storage.from('avatars').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              upsert: true,
              contentType: _contentType(extension),
            ),
          );
      final publicUrl = client.storage.from('avatars').getPublicUrl(path);
      final versionedUrl =
          '$publicUrl?v=${DateTime.now().millisecondsSinceEpoch}';
      await client.from('profiles').upsert({
        'id': user.id,
        'avatar_path': path,
        'avatar_url': versionedUrl,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      return ProfileAvatarResult(avatarUrl: versionedUrl);
    }

    final extension = _extension(file.name);
    final dataUri =
        'data:${_contentType(extension)};base64,${base64Encode(bytes)}';
    return ProfileAvatarResult(avatarUrl: dataUri);
  }

  static String _extension(String name) {
    final dot = name.lastIndexOf('.');
    final extension = dot >= 0 ? name.substring(dot + 1).toLowerCase() : 'jpg';
    return switch (extension) {
      'png' => 'png',
      'webp' => 'webp',
      _ => 'jpg',
    };
  }

  static String _contentType(String extension) => switch (extension) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
}
