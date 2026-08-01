import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/events/data/local_city_event_store.dart';
import 'package:ortam_app/features/events/data/live_city_event_store.dart';
import 'package:ortam_app/features/events/domain/city_event.dart';
import 'package:ortam_app/features/notifications/data/local_notification_store.dart';
import 'package:url_launcher/url_launcher.dart';

class CityEventsScreen extends StatefulWidget {
  const CityEventsScreen({super.key});

  @override
  State<CityEventsScreen> createState() => _CityEventsScreenState();
}

class _CityEventsScreenState extends State<CityEventsScreen> {
  Set<String> _savedEventIds = <String>{};
  List<CityEvent> _events = const [];
  bool _isLoading = true;
  String? _error;
  StreamSubscription<void>? _savedSubscription;

  @override
  void initState() {
    super.initState();
    _loadSavedEvents();
    unawaited(_watchLiveSaves());
  }

  Future<void> _watchLiveSaves() async {
    if (!await BackendMode.isLive()) return;
    _savedSubscription = LiveCityEventStore.watchSaved().listen((_) {
      unawaited(_reloadSavedIds());
    });
  }

  Future<void> _reloadSavedIds() async {
    final ids = await LocalCityEventStore.loadSavedEventIds();
    if (mounted) setState(() => _savedEventIds = ids);
  }

  Future<void> _loadSavedEvents() async {
    try {
      final results = await Future.wait<Object>([
        LocalCityEventStore.loadEvents(),
        LocalCityEventStore.loadSavedEventIds(),
      ]);
      if (!mounted) return;
      setState(() {
        _events = results[0] as List<CityEvent>;
        _savedEventIds = results[1] as Set<String>;
        _isLoading = false;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Etkinlikler yüklenemedi.';
        });
      }
    }
  }

  @override
  void dispose() {
    _savedSubscription?.cancel();
    super.dispose();
  }

  Future<void> _toggleSaved(CityEvent event) async {
    final isSaved = await LocalCityEventStore.toggleSaved(event.id);
    if (isSaved) {
      await LocalNotificationStore.upsertEventReminder(
        eventId: event.id,
        title: event.title,
        body: '${event.dateLabel} • ${event.venue}, ${event.district}',
        startsAtEpoch: event.startsAtEpoch,
      );
    } else {
      await LocalNotificationStore.removeEventReminder(event.id);
    }
    if (!mounted) return;
    setState(() {
      if (isSaved) {
        _savedEventIds.add(event.id);
      } else {
        _savedEventIds.remove(event.id);
      }
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            isSaved
                ? 'Etkinlik kaydedildi ve bildirimlere sabitlendi.'
                : 'Etkinlik kayıtlardan ve bildirimlerden kaldırıldı.',
          ),
        ),
      );
  }

  Future<void> _openMaps(CityEvent event) async {
    final uri = Uri.https(
      'www.google.com',
      '/maps/search/',
      <String, String>{
        'api': '1',
        'query': event.mapsQuery,
      },
    );
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.platformDefault);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Konum Google Maps’te açılamadı.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konum Google Maps’te açılamadı.')),
      );
    }
  }

  Future<void> _openEvent(BuildContext context, CityEvent event) async {
    var isSaved = _savedEventIds.contains(event.id);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: OrtamColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor:
                          OrtamColors.neighborhood.withValues(alpha: 0.15),
                      child: Icon(
                        event.icon,
                        color: OrtamColors.neighborhood,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.title,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            '${event.dateLabel} • ${event.district}',
                            style: const TextStyle(
                              color: OrtamColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(event.description, style: const TextStyle(height: 1.5)),
                const SizedBox(height: 16),
                Material(
                  color: OrtamColors.surfaceRaised,
                  borderRadius: BorderRadius.circular(18),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    onTap: () => _openMaps(event),
                    leading: const Icon(
                      Icons.location_on_outlined,
                      color: OrtamColors.neighborhood,
                    ),
                    title: Text(event.venue),
                    subtitle: Text('${event.district} • Google Maps’te aç'),
                    trailing: const Icon(Icons.open_in_new_rounded),
                  ),
                ),
                if (event.isSponsored) ...[
                  const SizedBox(height: 10),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.campaign_outlined,
                      color: OrtamColors.warning,
                    ),
                    title: Text(event.sponsorName ?? 'Sponsor işletme'),
                    subtitle: const Text(
                      'Sponsorlu etkinlik • İşletme teklifi',
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () async {
                    await _toggleSaved(event);
                    if (!sheetContext.mounted) return;
                    setSheetState(() => isSaved = !isSaved);
                  },
                  icon: Icon(
                    isSaved
                        ? Icons.bookmark_remove_rounded
                        : Icons.bookmark_add_outlined,
                  ),
                  label: Text(
                    isSaved ? 'Kayıtlardan kaldır' : 'Etkinliği kaydet',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: OrtamColors.neighborhood,
                    foregroundColor: Colors.black,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Şehrindeki etkinlikler'),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!,
                        style: const TextStyle(color: OrtamColors.danger)),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                        onPressed: _loadSavedEvents,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Tekrar dene')),
                  ]))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color:
                              OrtamColors.neighborhood.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: OrtamColors.neighborhood
                                .withValues(alpha: 0.45),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.local_activity_outlined,
                              color: OrtamColors.neighborhood,
                              size: 34,
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Antalya’daki etkinlikleri, mekân buluşmalarını ve sponsorlu işletme tekliflerini keşfet.',
                                style: TextStyle(
                                  color: OrtamColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (_events.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 42),
                          child: Center(
                              child: Text('Yaklaşan etkinlik bulunamadı.',
                                  style: TextStyle(
                                      color: OrtamColors.textSecondary))),
                        ),
                      for (final event in _events) ...[
                        _EventCard(
                          event: event,
                          isSaved: _savedEventIds.contains(event.id),
                          onTap: () => _openEvent(context, event),
                          onSave: () => _toggleSaved(event),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.isSaved,
    required this.onTap,
    required this.onSave,
  });

  final CityEvent event;
  final bool isSaved;
  final VoidCallback onTap;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: event.isSponsored
              ? OrtamColors.warning.withValues(alpha: 0.55)
              : OrtamColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: OrtamColors.neighborhood.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  event.icon,
                  color: OrtamColors.neighborhood,
                  size: 28,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            event.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (event.isSponsored)
                          const Chip(
                            label: Text('Sponsorlu'),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${event.dateLabel} • ${event.venue}',
                      style: const TextStyle(
                        color: OrtamColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      event.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: OrtamColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: isSaved ? 'Kayıtlardan kaldır' : 'Etkinliği kaydet',
                onPressed: onSave,
                icon: Icon(
                  isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: isSaved
                      ? OrtamColors.neighborhood
                      : OrtamColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
