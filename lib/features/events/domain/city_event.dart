import 'package:flutter/material.dart';

class CityEvent {
  const CityEvent({
    required this.id,
    required this.title,
    required this.venue,
    required this.district,
    required this.startsAtEpoch,
    required this.category,
    required this.description,
    required this.icon,
    required this.mapsQuery,
    this.isSponsored = false,
    this.sponsorName,
  });

  final String id;
  final String title;
  final String venue;
  final String district;
  final int startsAtEpoch;
  final String category;
  final String description;
  final IconData icon;
  final String mapsQuery;
  final bool isSponsored;
  final String? sponsorName;

  DateTime get startsAt => DateTime.fromMillisecondsSinceEpoch(startsAtEpoch);

  String get dateLabel {
    const weekdays = <int, String>{
      DateTime.monday: 'Pazartesi',
      DateTime.tuesday: 'Salı',
      DateTime.wednesday: 'Çarşamba',
      DateTime.thursday: 'Perşembe',
      DateTime.friday: 'Cuma',
      DateTime.saturday: 'Cumartesi',
      DateTime.sunday: 'Pazar',
    };
    final hour = startsAt.hour.toString().padLeft(2, '0');
    final minute = startsAt.minute.toString().padLeft(2, '0');
    return '${weekdays[startsAt.weekday]} $hour:$minute';
  }
}

abstract final class CityEventSeed {
  static List<CityEvent> get events {
    final now = DateTime.now();
    return <CityEvent>[
      CityEvent(
        id: 'konyaalti_sunset_music',
        title: 'Gün batımı müzik buluşması',
        venue: 'Beach Park',
        district: 'Konyaaltı',
        startsAtEpoch: _nextWeekday(
          now,
          DateTime.saturday,
          19,
          30,
        ).millisecondsSinceEpoch,
        category: 'Müzik',
        description:
            'Sahilde akustik müzik, kahve ve yeni insanlarla tanışma akşamı.',
        icon: Icons.music_note_rounded,
        mapsQuery: 'Beach Park Konyaaltı Antalya',
        isSponsored: true,
        sponsorName: 'Sahil Kahve',
      ),
      CityEvent(
        id: 'kaleici_art_walk',
        title: 'Kaleiçi sanat yürüyüşü',
        venue: 'Hadrian Kapısı',
        district: 'Kaleiçi',
        startsAtEpoch: _nextWeekday(
          now,
          DateTime.sunday,
          16,
          0,
        ).millisecondsSinceEpoch,
        category: 'Kültür',
        description:
            'Yerel galeriler, sokak sanatçıları ve fotoğraf duraklarıyla rehberli rota.',
        icon: Icons.palette_outlined,
        mapsQuery: 'Hadrian Kapısı Antalya',
      ),
      CityEvent(
        id: 'lara_board_games',
        title: 'Masa oyunları gecesi',
        venue: 'Lara Oyun Kafe',
        district: 'Lara',
        startsAtEpoch: _nextWeekday(
          now,
          DateTime.friday,
          20,
          0,
        ).millisecondsSinceEpoch,
        category: 'Oyun',
        description:
            'Yeni başlayanlara açık masa oyunları gecesi. Ekipler mekânda kurulacak.',
        icon: Icons.casino_outlined,
        mapsQuery: 'Lara Oyun Kafe Antalya',
        isSponsored: true,
        sponsorName: 'Lara Oyun Kafe',
      ),
    ];
  }

  static DateTime _nextWeekday(
    DateTime now,
    int weekday,
    int hour,
    int minute,
  ) {
    var daysAhead = (weekday - now.weekday) % 7;
    var candidate =
        DateTime(now.year, now.month, now.day + daysAhead, hour, minute);
    if (!candidate.isAfter(now)) {
      daysAhead += 7;
      candidate =
          DateTime(now.year, now.month, now.day + daysAhead, hour, minute);
    }
    return candidate;
  }
}
