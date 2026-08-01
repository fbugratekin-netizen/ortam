import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<Map<String, dynamic>> _reports = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      List<Map<String, dynamic>> reports;
      if (await BackendMode.isLive()) {
        reports = BackendParsers.rows(await BackendMode.client
            .from('reports')
            .select(
                'id,target_type,reason,details,status,created_at,resolved_at')
            .eq('reporter_id', BackendMode.currentUserId)
            .order('created_at', ascending: false));
      } else {
        final storage = await SharedPreferences.getInstance();
        final encoded = storage.getString('demo_profile_reports_v1');
        reports = encoded == null
            ? []
            : (jsonDecode(encoded) as List)
                .whereType<Map>()
                .map((row) => Map<String, dynamic>.from(row))
                .toList();
      }
      if (mounted) {
        setState(() {
          _reports = reports;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: const Text('Şikâyetlerim')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _reports.isEmpty
                ? const Center(
                    child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Henüz gönderilmiş bir bildirimin yok.',
                            textAlign: TextAlign.center,
                            style:
                                TextStyle(color: OrtamColors.textSecondary))))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                    itemCount: _reports.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final report = _reports[index];
                      final status =
                          BackendParsers.string(report['status'], 'open');
                      final created =
                          BackendParsers.dateTime(report['created_at']);
                      final details = BackendParsers.string(report['details']);
                      return Card(
                          child: ListTile(
                        leading: Icon(_icon(status), color: _color(status)),
                        title: Text(
                            BackendParsers.string(
                                report['reason'], 'Güvenlik bildirimi'),
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(
                            '${_label(status)}${created == null ? '' : ' • ${DateFormat('dd.MM.yyyy HH:mm', 'tr').format(created.toLocal())}'}${details.isEmpty ? '' : '\n$details'}'),
                      ));
                    },
                  ),
      );
}

String _label(String status) => switch (status) {
      'reviewing' => 'İnceleniyor',
      'resolved' => 'Sonuçlandı',
      'rejected' => 'Kapatıldı',
      _ => 'Alındı'
    };
IconData _icon(String status) => switch (status) {
      'resolved' => Icons.check_circle_outline,
      'rejected' => Icons.cancel_outlined,
      _ => Icons.shield_outlined
    };
Color _color(String status) => switch (status) {
      'resolved' => OrtamColors.success,
      'rejected' => OrtamColors.textSecondary,
      _ => OrtamColors.warning
    };
