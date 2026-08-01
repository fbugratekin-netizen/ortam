import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.avatarUrl,
    this.size = 96,
    this.borderColor = OrtamColors.textPrimary,
  });

  final String avatarUrl;
  final double size;
  final Color borderColor;

  Uint8List? _decodeDataUri() {
    if (!avatarUrl.startsWith('data:image/')) return null;
    final comma = avatarUrl.indexOf(',');
    if (comma < 0 || comma == avatarUrl.length - 1) return null;
    try {
      return base64Decode(avatarUrl.substring(comma + 1));
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _decodeDataUri();
    final hasRemoteImage =
        avatarUrl.startsWith('http://') || avatarUrl.startsWith('https://');

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: OrtamColors.surfaceRaised,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: bytes != null
          ? Image.memory(bytes, fit: BoxFit.cover)
          : hasRemoteImage
              ? Image.network(
                  avatarUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _fallback(),
                )
              : _fallback(),
    );
  }

  Widget _fallback() => const Icon(
        Icons.person_rounded,
        color: OrtamColors.textSecondary,
        size: 48,
      );
}
