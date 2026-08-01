import 'dart:convert';

import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/backend/backend_parsers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.subject,
    required this.body,
    required this.status,
    required this.createdAt,
  });
  final String id;
  final String subject;
  final String body;
  final String status;
  final DateTime createdAt;
}

abstract final class SupportTicketStore {
  static const _demoKey = 'demo_support_tickets_v1';
  static const _uuid = Uuid();

  static Future<List<SupportTicket>> load() async {
    if (await BackendMode.isLive()) {
      final rows = BackendParsers.rows(
        await BackendMode.client
            .from('support_tickets')
            .select('id,subject,body,status,created_at')
            .eq('user_id', BackendMode.currentUserId)
            .order('created_at', ascending: false),
      );
      return rows.map(_fromRow).toList(growable: false);
    }
    final storage = await SharedPreferences.getInstance();
    final encoded = storage.getString(_demoKey);
    if (encoded == null) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((row) => _fromRow(Map<String, dynamic>.from(row)))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Future<SupportTicket> create(String body) async {
    final normalized = body.trim();
    if (normalized.length < 10 || normalized.length > 2000) {
      throw ArgumentError('Destek talebi 10-2000 karakter olmalı.');
    }
    final subject = normalized.split(RegExp(r'\s+')).take(8).join(' ');
    if (await BackendMode.isLive()) {
      final row = await BackendMode.client
          .from('support_tickets')
          .insert({
            'user_id': BackendMode.currentUserId,
            'category': 'general',
            'subject': subject,
            'body': normalized,
          })
          .select('id,subject,body,status,created_at')
          .single();
      return _fromRow(Map<String, dynamic>.from(row));
    }
    final ticket = SupportTicket(
      id: _uuid.v4(),
      subject: subject,
      body: normalized,
      status: 'open',
      createdAt: DateTime.now(),
    );
    final storage = await SharedPreferences.getInstance();
    final current = await load();
    final payload = [ticket, ...current]
        .map((item) => {
              'id': item.id,
              'subject': item.subject,
              'body': item.body,
              'status': item.status,
              'created_at': item.createdAt.toIso8601String(),
            })
        .toList(growable: false);
    if (!await storage.setString(_demoKey, jsonEncode(payload))) {
      throw StateError('Destek talebi kaydedilemedi.');
    }
    return ticket;
  }

  static SupportTicket _fromRow(Map<String, dynamic> row) => SupportTicket(
        id: BackendParsers.string(row['id']),
        subject: BackendParsers.string(row['subject'], 'Destek talebi'),
        body: BackendParsers.string(row['body']),
        status: BackendParsers.string(row['status'], 'open'),
        createdAt: BackendParsers.dateTime(row['created_at']) ?? DateTime.now(),
      );
}
