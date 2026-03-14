import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/flux_background.dart';

class TermsOfServicePage extends StatelessWidget {
  const TermsOfServicePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FluxColors.background,
      body: FluxBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: FluxColors.surfaceElevated.withOpacity(0.5),
                  border: Border(
                    bottom: BorderSide(
                      color: Colors.white.withOpacity(0.1),
                      width: 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => Navigator.pop(context),
                      color: FluxColors.textPrimary,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Kullanım Koşulları',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: FluxColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSection(
                        'Son Güncelleme',
                        'Bu kullanım koşulları en son 17 Şubat 2026 tarihinde güncellenmiştir.',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '1. Hizmet Şartlarının Kabulü',
                        '''FLUX uygulamasını kullanarak, bu kullanım koşullarını kabul etmiş olursunuz. Eğer bu şartları kabul etmiyorsanız, lütfen uygulamayı kullanmayın.

Bu şartlar sizinle FLUX arasında yasal olarak bağlayıcı bir sözleşme niteliğindedir.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '2. Hesap Oluşturma ve Sorumluluklar',
                        '''Hesap oluştururken:

• En az 13 yaşında olmalısınız
• Doğru ve güncel bilgiler vermelisiniz
• Hesap bilgilerinizi gizli tutmalısınız
• Hesabınızda gerçekleşen tüm faaliyetlerden sorumlusunuz
• Bir kişi yalnızca bir hesap oluşturabilir

Sahte bilgi vermek veya başkasının kimliğine bürünmek yasaktır ve hesabınızın askıya alınmasına neden olabilir.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '3. İçerik Kuralları',
                        '''FLUX'te paylaştığınız içerikler şu kurallara uymalıdır:

✅ İzin Verilenler:
• Kendi yaratıcılığınızla oluşturduğunuz içerikler
• Paylaşma izniniz olan görseller ve metinler
• Saygılı ve yapıcı yorumlar

❌ Yasaklananlar:
• Nefret söylemi, ayrımcılık
• Şiddet, pornografi, çocuk istismarı
• Spam, dolandırıcılık, yanıltıcı bilgi
• Başkalarının telif haklarını ihlal eden içerik
• Kişisel bilgilerin izinsiz paylaşımı
• Terör propagandası
• Yasadışı faaliyetler''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '4. Topluluk Kuralları',
                        '''FLUX topluluğunda:

• Diğer kullanıcılara saygılı olun
• Yapıcı tartışmalara katılın
• Başkalarını taciz etmeyin veya zorbalık yapmayın
• Kişisel bilgilerinizi koruyun
• Ticari spam yapmayın
• Botlar veya otomatik sistemler kullanmayın

Bu kurallara uymayan kullanıcılar uyarılır, geçici olarak askıya alınır veya kalıcı olarak engellenebilir.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '5. İçerik Sahipliği ve Haklar',
                        '''Paylaştığınız İçerikler:
• Tüm hakları size aittir
• FLUX'e dünya çapında, telifsiz bir lisans veriyorsunuz
• Biz içeriğinizi silme, düzenleme hakkını saklı tutarız (kural ihlali durumunda)

FLUX İçerikleri:
• Uygulama tasarımı, logosu ve kodları FLUX'e aittir
• İzinsiz kopyalama yasaktır''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '6. Moderasyon ve İçerik Denetimi',
                        '''FLUX, platformu güvenli tutmak için:

• Bildirilen içerikleri inceler
• Kural ihlallerini tespit etmek için otomatik sistemler kullanır
• Gerektiğinde içerik kaldırır
• Kullanıcı hesaplarını askıya alabilir veya sonlandırabilir

Moderasyon kararlarına itiraz edebilirsiniz. Destek ekibimizle iletişime geçin.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '7. Yasaklı Davranışlar',
                        '''Aşağıdaki davranışlar kesinlikle yasaktır:

• Uygulamayı tersine mühendislik ile incelemek
• Güvenlik açıklarını istismar etmek
• Diğer kullanıcıların hesaplarına yetkisiz erişim
• Sunuculara aşırı yük bindirmek (DDoS)
• Sanal para veya ödeme sistemlerini manipüle etmek
• Sahte hesaplar oluşturmak

Bu tür davranışlar yasal takibat ile sonuçlanabilir.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '8. Ücretli Hizmetler ve İade Politikası',
                        '''FLUX'te premium özellikler veya sanal ürünler satın alabilirsiniz:

• Tüm ödemeler güvenli ödeme sağlayıcıları üzerinden yapılır
• Sanal ürünler iade edilemez (dijital mal niteliğinde)
• Abonelikler otomatik yenilenir, istediğiniz zaman iptal edebilirsiniz
• Fiyatlar önceden haber verilmeksizin değişebilir''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '9. Sorumluluk Sınırlamaları',
                        '''FLUX:

• "Olduğu gibi" sunulmaktadır
• Kesintisiz hizmet garantisi yoktur
• Kullanıcı içeriklerinden sorumlu değildir
• Üçüncü taraf sitelere verdiğiniz linklerden sorumlu değildir
• Veri kaybı veya güvenlik ihlallerinden maksimum ölçüde yasal sorumluluk alır

Uygulamayı kendi riskinizle kullanıyorsunuz.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '10. Hizmetin Sonlandırılması',
                        '''FLUX:

• Hizmeti istediği zaman değiştirebilir veya sonlandırabilir
• Kural ihlali yapan hesapları kapatabilir
• İlgili kullanıcıyı bilgilendirmeden hesap askıya alma hakkını saklı tutar

Siz de hesabınızı istediğiniz zaman silebilirsiniz. Ayarlar > Hesap > Hesabı Sil bölümünden.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '11. Uyuşmazlık Çözümü',
                        '''Herhangi bir anlaşmazlık durumunda:

• Öncelikle destek ekibimizle iletişime geçin
• Türkiye Cumhuriyeti yasaları geçerlidir
• İstanbul mahkemeleri yetkilidir''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '12. Değişiklikler',
                        '''Bu kullanım koşullarını zaman zaman güncelleyebiliriz. Önemli değişiklikler olduğunda sizi bilgilendireceğiz. 

Güncellemelerden sonra uygulamayı kullanmaya devam etmeniz, yeni şartları kabul ettiğiniz anlamına gelir.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '13. İletişim',
                        '''Kullanım koşulları hakkında sorularınız için:

• Email: support@fluxapp.com
• Uygulama içi destek
• Sosyal medya kanallarımız

Size en kısa sürede geri dönüş yapacağız.''',
                      ),
                      const SizedBox(height: 40),
                      Center(
                        child: Text(
                          '🌟 FLUX kullandığınız için teşekkürler! 🌟',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: FluxColors.chatAccent,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSection(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: FluxColors.chatAccent,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          content,
          style: TextStyle(
            fontSize: 15,
            color: FluxColors.textPrimary.withOpacity(0.9),
            height: 1.6,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }
}
