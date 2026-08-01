import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/profile/data/support_ticket_store.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _controller = TextEditingController();
  List<SupportTicket> _tickets = const [];
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final tickets = await SupportTicketStore.load();
      if (mounted) {
        setState(() {
          _tickets = tickets;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _submit() async {
    if (_sending) return;
    final body = _controller.text.trim();
    if (body.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen en az 10 karakter yaz.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      final ticket = await SupportTicketStore.create(body);
      _controller.clear();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Talebin alındı: #${_shortId(ticket.id)}')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Destek talebi gönderilemedi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _shortId(String id) {
    final end = id.length < 8 ? id.length : 8;
    return id.substring(0, end).toUpperCase();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text('Yardım ve destek')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
          children: [
            const Text('Sık sorulanlar',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            const ExpansionTile(
                title: Text('Tekli deneme odası nasıl çalışır?'),
                children: [
                  Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                          'İlk eşleşme 10 dakika sürer. İki kişi de devam ederse sohbet kalıcı olur.'))
                ]),
            const ExpansionTile(title: Text('Konumum görünür mü?'), children: [
              Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                      'Hayır. Yalnızca yaklaşık mesafe ve seçtiğin semt gösterilir.'))
            ]),
            const ExpansionTile(
                title: Text('Birini nasıl bildiririm?'),
                children: [
                  Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                          'Sohbet veya profil menüsündeki Bildir seçeneğini kullanabilirsin.'))
                ]),
            const SizedBox(height: 22),
            const Text('Destek talebi',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            TextField(
              controller: _controller,
              maxLines: 5,
              maxLength: 500,
              decoration: const InputDecoration(
                  hintText: 'Sorunu veya önerini yaz...',
                  alignLabelWithHint: true),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _sending ? null : _submit,
              icon: const Icon(Icons.send_rounded),
              label: const Text('Talebi gönder'),
              style: FilledButton.styleFrom(
                  backgroundColor: OrtamColors.brand,
                  foregroundColor: Colors.black),
            ),
            const SizedBox(height: 24),
            const Text('Taleplerim',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_tickets.isEmpty)
              const Text('Henüz destek talebin yok.',
                  style: TextStyle(color: OrtamColors.textSecondary))
            else
              for (final ticket in _tickets)
                Card(
                  child: ListTile(
                    leading: Icon(
                      ticket.status == 'closed'
                          ? Icons.check_circle_outline
                          : Icons.support_agent_rounded,
                      color: ticket.status == 'closed'
                          ? OrtamColors.success
                          : OrtamColors.brand,
                    ),
                    title: Text(ticket.subject,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle:
                        Text('#${_shortId(ticket.id)} • ${ticket.status}'),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
