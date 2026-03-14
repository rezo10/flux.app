import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/flux_background.dart';

class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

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
                        'Gizlilik Politikası',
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
                        'Bu gizlilik politikası en son 17 Şubat 2026 tarihinde güncellenmiştir.',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '1. Topladığımız Bilgiler',
                        '''FLUX olarak, size daha iyi hizmet verebilmek için aşağıdaki bilgileri topluyoruz:

• Hesap Bilgileri: Email adresi, kullanıcı adı, profil fotoğrafı
• İçerik: Paylaştığınız gönderiler, yorumlar, mesajlar
• Kullanım Verileri: Uygulamayı nasıl kullandığınıza dair veriler
• Cihaz Bilgileri: Cihaz türü, işletim sistemi versiyonu
• Konum: Sadece izin verirseniz (opsiyonel)''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '2. Bilgileri Nasıl Kullanıyoruz',
                        '''Topladığımız bilgileri şu amaçlarla kullanıyoruz:

• Hesabınızı yönetmek ve kimlik doğrulaması yapmak
• Size kişiselleştirilmiş içerik sunmak
• Diğer kullanıcılarla iletişim kurmanızı sağlamak
• Uygulamayı geliştirmek ve hataları düzeltmek
• Güvenlik ve dolandırıcılık önleme
• Yasal yükümlülükleri yerine getirmek''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '3. Bilgi Paylaşımı',
                        '''Bilgilerinizi üçüncü taraflarla şu durumlarda paylaşabiliriz:

• Supabase/Firebase: Veritabanı ve kimlik doğrulama hizmetleri için
• Yasal Zorunluluk: Kanunlar gerektirdiğinde
• İzninizle: Açıkça onay verdiğinizde

Bilgilerinizi asla satmıyoruz veya reklam amaçlı kullanmıyoruz.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '4. Veri Güvenliği',
                        '''Verilerinizin güvenliği bizim için önceliklidir:

• Tüm veriler şifrelenmiş bağlantılar üzerinden iletilir (HTTPS/TLS)
• Veritabanı güvenlik duvarları ile korunur
• Düzenli güvenlik güncellemeleri yapılır
• Sadece yetkili personel verilere erişebilir''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '5. Haklarınız',
                        '''Verileriniz üzerinde tam kontrole sahipsiniz:

• Erişim Hakkı: Hangi verilerimizin olduğunu öğrenebilirsiniz
• Düzeltme Hakkı: Yanlış bilgileri düzeltebilirsiniz
• Silme Hakkı: Hesabınızı ve tüm verilerinizi silebilirsiniz
• Taşınabilirlik Hakkı: Verilerinizi dışa aktarabilirsiniz
• İtiraz Hakkı: Veri işlemeye itiraz edebilirsiniz''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '6. Çerezler ve Takip Teknolojileri',
                        '''Uygulama deneyiminizi geliştirmek için şunları kullanıyoruz:

• Oturum çerezleri: Giriş durumunuzu hatırlamak için
• Analitik: Uygulama kullanımını anlamak için
• Tercihler: Ayarlarınızı kaydetmek için

Bu teknolojileri istediğiniz zaman devre dışı bırakabilirsiniz.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '7. Çocukların Gizliliği',
                        '''FLUX, 13 yaşın altındaki çocuklara yönelik değildir. 13 yaşından küçük bir kullanıcıdan bilerek veri toplamıyoruz. Böyle bir durumun farkına varırsak, ilgili verileri derhal sileriz.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '8. Değişiklikler',
                        '''Bu gizlilik politikasını zaman zaman güncelleyebiliriz. Önemli değişiklikler olduğunda sizi bilgilendireceğiz. Güncellemeleri düzenli olarak kontrol etmenizi öneririz.''',
                      ),
                      const SizedBox(height: 24),
                      _buildSection(
                        '9. İletişim',
                        '''Gizlilik politikamız hakkında sorularınız varsa bizimle iletişime geçebilirsiniz:

• Email: privacy@fluxapp.com
• Uygulama içi destek sistemi

Talebinize 48 saat içinde yanıt vermeye çalışacağız.''',
                      ),
                      const SizedBox(height: 40),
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
