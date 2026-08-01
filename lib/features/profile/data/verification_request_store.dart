import 'package:image_picker/image_picker.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/features/profile/domain/verification_request.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

abstract final class VerificationRequestStore {
  static final _picker = ImagePicker();
  static const _uuid = Uuid();

  static Future<List<VerificationRequestRecord>> load() async {
    if (!await BackendMode.isLive()) return const [];
    final rows = BackendParsers.rows(await BackendMode.client
        .from('verification_requests')
        .select('id,request_type,status,reviewer_notes,created_at')
        .eq('user_id', BackendMode.currentUserId)
        .order('created_at', ascending: false));
    return rows
        .map((row) => VerificationRequestRecord(
              id: BackendParsers.string(row['id']),
              type: VerificationType.values.firstWhere(
                (value) => value.name == row['request_type'],
                orElse: () => VerificationType.selfie,
              ),
              status: VerificationRequestStatus.values.firstWhere(
                (value) => value.name == row['status'],
                orElse: () => VerificationRequestStatus.pending,
              ),
              createdAt:
                  BackendParsers.dateTime(row['created_at']) ?? DateTime.now(),
              reviewerNotes:
                  BackendParsers.string(row['reviewer_notes']).isEmpty
                      ? null
                      : BackendParsers.string(row['reviewer_notes']),
            ))
        .toList(growable: false);
  }

  static Future<void> create(VerificationType type) async {
    if (!await BackendMode.isLive()) {
      throw StateError('Doğrulama yalnız canlı hesapta kullanılabilir.');
    }
    final source = type == VerificationType.selfie
        ? ImageSource.camera
        : ImageSource.gallery;
    final file = await _picker.pickImage(
        source: source, imageQuality: 88, maxWidth: 2000);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
      throw StateError('Belge okunabilir ve en fazla 10 MB olmalı.');
    }
    final requestId = _uuid.v4();
    final extension = _extension(file.name);
    final path =
        '${BackendMode.currentUserId}/$requestId/${type.name}.$extension';
    await BackendMode.client.storage.from('verification-media').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: _contentType(extension)),
        );
    try {
      await BackendMode.client.from('verification_requests').insert({
        'id': requestId,
        'user_id': BackendMode.currentUserId,
        'request_type': type.name,
        'storage_paths': [path],
        'status': 'pending',
      });
    } catch (_) {
      await BackendMode.client.storage
          .from('verification-media')
          .remove([path]);
      rethrow;
    }
  }

  static Future<void> cancel(String requestId) async {
    if (!await BackendMode.isLive()) return;
    await BackendMode.client.rpc('cancel_my_verification_request', params: {
      'target_request_id': requestId,
    });
  }

  static String _extension(String name) =>
      switch (name.split('.').last.toLowerCase()) {
        'png' => 'png',
        'webp' => 'webp',
        _ => 'jpg',
      };
  static String _contentType(String extension) => switch (extension) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
}
