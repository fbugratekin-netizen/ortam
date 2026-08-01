import 'package:ortam_app/features/profile/domain/public_profile.dart';

abstract final class PublicProfileSeed {
  static const profiles = <PublicProfile>[
    PublicProfile(
      id: 'lara',
      displayName: 'Lara',
      age: 23,
      university: 'Akdeniz Üniversitesi',
      district: 'Konyaaltı',
      bio: 'Kahve, sahil yürüyüşleri ve yeni mekânlar keşfetmeyi seviyorum.',
      interests: ['Kahve', 'Sahil', 'Müzik', 'Yürüyüş'],
      isUniversityVerified: true,
    ),
    PublicProfile(
      id: 'mert',
      displayName: 'Mert',
      age: 25,
      university: 'Antalya Bilim Üniversitesi',
      district: 'Lara',
      bio: 'Koşu, fotoğraf ve hafta sonu planları.',
      interests: ['Koşu', 'Fotoğraf', 'Kahve', 'Seyahat'],
      isUniversityVerified: true,
    ),
    PublicProfile(
      id: 'ela',
      displayName: 'Ela',
      age: 22,
      university: 'Akdeniz Üniversitesi',
      district: 'Kepez',
      bio: 'Kitap, konser ve sakin kahve sohbetleri.',
      interests: ['Kitap', 'Konser', 'Kahve', 'Sinema'],
      isUniversityVerified: true,
    ),
    PublicProfile(
      id: 'can',
      displayName: 'Can',
      age: 24,
      university: 'Akdeniz Üniversitesi',
      district: 'Muratpaşa',
      bio: 'Basketbol, teknoloji ve yeni insanlarla tanışmak.',
      interests: ['Basketbol', 'Teknoloji', 'Oyun', 'Müzik'],
      isUniversityVerified: true,
    ),
    PublicProfile(
      id: 'deniz',
      displayName: 'Deniz',
      age: 21,
      university: 'Akdeniz Üniversitesi',
      district: 'Konyaaltı',
      bio: 'Kampüste kahve ve çalışma grupları arıyorum.',
      interests: ['Kahve', 'Ders', 'Müzik', 'Yürüyüş'],
      isUniversityVerified: true,
    ),
    PublicProfile(
      id: 'ece',
      displayName: 'Ece',
      age: 23,
      university: 'Antalya Bilim Üniversitesi',
      district: 'Kaleiçi',
      bio: 'Dans, etkinlik ve şehir keşfi.',
      interests: ['Dans', 'Etkinlik', 'Seyahat', 'Fotoğraf'],
      isUniversityVerified: true,
    ),
    PublicProfile(
      id: 'bora',
      displayName: 'Bora',
      age: 25,
      university: 'Akdeniz Üniversitesi',
      district: 'Konyaaltı',
      bio: 'Spor, sahil ve arkadaşlarla plan yapmak.',
      interests: ['Spor', 'Sahil', 'Kahve', 'Oyun'],
      isUniversityVerified: true,
    ),
  ];

  static PublicProfile byIdOrName(String id, {String? fallbackName}) {
    final normalizedId = id.trim().toLowerCase();
    final normalizedName = fallbackName?.trim().toLowerCase();
    for (final profile in profiles) {
      if (profile.id == normalizedId ||
          profile.displayName.toLowerCase() == normalizedId ||
          (normalizedName != null &&
              profile.displayName.toLowerCase() == normalizedName)) {
        return profile;
      }
    }

    final displayName = (fallbackName?.trim().isNotEmpty ?? false)
        ? fallbackName!.trim()
        : _displayNameFromId(id);
    return PublicProfile(
      id: normalizedId.isEmpty ? 'unknown_user' : normalizedId,
      displayName: displayName,
      age: 22,
      university: 'ORTAM kullanıcısı',
      district: 'Antalya',
      bio: 'Bu kullanıcı henüz profil açıklaması eklememiş.',
      interests: const ['Kahve', 'Müzik', 'Sosyalleşme'],
      isVerified: false,
    );
  }

  static String idForName(String name) {
    final normalized = name.trim().toLowerCase();
    for (final profile in profiles) {
      if (profile.displayName.toLowerCase() == normalized) return profile.id;
    }
    return normalized
        .replaceAll('ı', 'i')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ş', 's')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  static String _displayNameFromId(String id) {
    final cleaned = id.replaceAll('_', ' ').trim();
    if (cleaned.isEmpty) return 'Kullanıcı';
    return cleaned
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }
}
