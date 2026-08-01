import 'package:flutter/material.dart';
import 'package:ortam_app/features/auth/domain/legal_config.dart';

class LegalDocumentScreen extends StatelessWidget {
  const LegalDocumentScreen({required this.type, super.key});
  final String type;

  @override
  Widget build(BuildContext context) {
    final terms = type == 'terms';
    return Scaffold(
      appBar: AppBar(
        title: Text(terms ? 'Kullanım Koşulları' : 'Gizlilik ve KVKK'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            terms ? 'ORTAM Kullanım Koşulları' : 'ORTAM Gizlilik ve KVKK Metni',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            'Sürüm: ${terms ? LegalConfig.currentTermsVersion : LegalConfig.currentPrivacyVersion}',
          ),
          const SizedBox(height: 20),
          Text(
            terms
                ? 'ORTAM yalnızca 18 yaş ve üzeri kullanıcılar içindir. Kullanıcı; gerçek hesap bilgisi vermeyi, diğer kullanıcıların güvenliğine ve mahremiyetine saygı göstermeyi, taciz, spam, dolandırıcılık ve yasa dışı içerik paylaşmamayı kabul eder. İhlaller içerik kaldırma, geçici askı veya hesap kapatma ile sonuçlanabilir. Ücretli özelliklerin dönemi ve fiyatı satın alma öncesinde mağaza tarafından gösterilir.'
                : 'ORTAM; hesap, profil, güvenlik, isteğe bağlı konum, eşleşme, mesaj ve kullanıcının açıkça bağladığı Spotify, Steam, Letterboxd/TMDB verilerini ilgili özelliği sunmak için işler. Profil görünürlüğü ile eşleşmede kullanım ayrı tercihlerdir. Kullanıcı veriye erişme, düzeltme, dışa aktarma ve silme talebinde bulunabilir. Gizli servis anahtarları istemcide tutulmaz; ödeme ve dış servis doğrulamaları güvenli sunucu işlevlerinde yapılır.',
            style: const TextStyle(height: 1.6),
          ),
        ],
      ),
    );
  }
}
