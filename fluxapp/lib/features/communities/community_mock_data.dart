Map<String, dynamic> _mockMessage({
  required String id,
  required String communityId,
  required String category,
  required String profileId,
  required String content,
  required DateTime createdAt,
  String? replyToMessageId,
  String? nickname,
  String? fullName,
  String? avatarUrl,
}) {
  return {
    'id': id,
    'community_id': communityId,
    'category': category,
    'profile_id': profileId,
    'content': content,
    'message_type': 'text',
    'created_at': createdAt.toIso8601String(),
    if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
    'profiles': {
      'nickname': nickname,
      'full_name': fullName,
      'avatar_url': avatarUrl,
    },
  };
}

List<Map<String, dynamic>> getGlobalMockups({
  required String communityId,
  required String brand,
  required String model,
  required String category,
  required String currentUserId,
}) {
  // Sabit tarih: 20 Mart 2026. Dinamik değil, tek seferlik geçmiş konuşmalar.
  final anchor = DateTime(2026, 3, 20, 21, 30, 0).toUtc();
  final list = <Map<String, dynamic>>[];

  if (category != 'genel') return [];

  const avatarCar1 =
      'https://images.unsplash.com/photo-1552519507-da3b142c6e3d?q=80&w=200';
  const avatarCar2 =
      'https://images.unsplash.com/photo-1494976388531-d1058494cdd8?q=80&w=200';
  const avatarPerson1 =
      'https://images.unsplash.com/photo-1527980965255-d3b416303d12?q=80&w=200';
  const avatarPerson2 =
      'https://images.unsplash.com/photo-1494790108377-be9c29b29330?q=80&w=200';
  const avatarPerson3 =
      'https://images.unsplash.com/photo-1599566150163-29194dcaad36?q=80&w=200';

  final brandLower = brand.toLowerCase();
  final modelTrim = model.trim();
  final modelLower = modelTrim.toLowerCase();
  final isGenelSohbet = modelTrim == 'Genel Sohbet';
  final isPopular = modelTrim == 'Popüler Tartışma';

  if (isGenelSohbet) {
    list.addAll([
      _mockMessage(
        id: 'mock-g1',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-g1',
        content:
            'Herkese selam, bugün şarj fiyatları yine güncellenmiş. Uzun yolda hangi uygulamayı takip ediyorsunuz?',
        createdAt: anchor.subtract(const Duration(days: 4, hours: 1)),
        nickname: 'rotaelektrik',
        avatarUrl: avatarCar1,
      ),
      _mockMessage(
        id: 'mock-g2',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-g2',
        content:
            'Ben PlugShare + markaların kendi uygulaması ile ilerliyorum, istasyon yorumları çok işe yarıyor.',
        createdAt: anchor.subtract(const Duration(days: 4, minutes: 32)),
        replyToMessageId: 'mock-g1',
        fullName: 'Deniz K.',
        avatarUrl: avatarPerson2,
      ),
      _mockMessage(
        id: 'mock-g3',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-g3',
        content:
            'Akşam saatlerinde DC yoğunluğu çok artıyor, mümkünse sabah erken saat daha rahat.',
        createdAt: anchor.subtract(const Duration(days: 3, hours: 3)),
        nickname: 'kilowatt',
        avatarUrl: avatarPerson1,
      ),
      _mockMessage(
        id: 'mock-g4',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-g4',
        content:
            'Katılıyorum, bir de batarya yüzde 10-60 arası çok daha hızlı doluyor, planı buna göre yapmak iyi oluyor.',
        createdAt: anchor.subtract(const Duration(days: 3, hours: 2, minutes: 35)),
        replyToMessageId: 'mock-g3',
        fullName: 'Merve A.',
      ),
      _mockMessage(
        id: 'mock-g5',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-g5',
        content:
            'Yeni gelenler için küçük not: evde AC şarjda gece tarifesi baya avantaj sağlıyor.',
        createdAt: anchor.subtract(const Duration(days: 2, hours: 5)),
        nickname: 'evsarji',
        avatarUrl: avatarCar2,
      ),
      _mockMessage(
        id: 'mock-g6',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-g6',
        content:
            'Bugün navigasyon rota planlamasında daha iyi iş çıkardı sanki, şarj duraklarını doğru seçti.',
        createdAt: anchor.subtract(const Duration(days: 1, hours: 6)),
        nickname: 'sakinpilot',
        avatarUrl: avatarPerson3,
      ),
      _mockMessage(
        id: 'mock-g7',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-g2',
        content: 'Aynen son güncellemeden sonra rota süresi de daha tutarlı.',
        createdAt: anchor.subtract(const Duration(days: 1, hours: 5, minutes: 28)),
        replyToMessageId: 'mock-g6',
        fullName: 'Deniz K.',
        avatarUrl: avatarPerson2,
      ),
    ]);
  } else if (isPopular) {
    list.addAll([
      _mockMessage(
        id: 'mock-p1',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-p1',
        content: '🔥 Günün konusu: Mart güncellemesiyle menzil tahmini sizde düzeldi mi?',
        createdAt: anchor.subtract(const Duration(days: 3, hours: 2)),
        nickname: 'trendtakip',
        avatarUrl: avatarCar2,
      ),
      _mockMessage(
        id: 'mock-p2',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-p2',
        content:
            'Benim araçta şehir içi tahminler daha gerçekçi oldu, uzun yolda hala biraz iyimser.',
        createdAt: anchor.subtract(const Duration(days: 3, hours: 1, minutes: 36)),
        replyToMessageId: 'mock-p1',
        fullName: 'Cem Y.',
        avatarUrl: avatarPerson1,
      ),
      _mockMessage(
        id: 'mock-p3',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-p3',
        content:
            'Bir diğer popüler başlık da lastik basıncı, düşük olunca tüketim bariz yükseliyor.',
        createdAt: anchor.subtract(const Duration(days: 2, hours: 7)),
        nickname: 'sifiremniyet',
        avatarUrl: avatarPerson3,
      ),
      _mockMessage(
        id: 'mock-p4',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-p4',
        content: 'Doğru, ben basıncı fabrika değerine çekince 1 kWh/100km iyileşti.',
        createdAt: anchor.subtract(const Duration(days: 2, hours: 6, minutes: 18)),
        replyToMessageId: 'mock-p3',
        fullName: 'Yasin T.',
      ),
      _mockMessage(
        id: 'mock-p5',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-p5',
        content:
            'Bu hafta en çok konuşulan 3 konu: menzil, şarj fiyatı, otonom sürüşte şerit takibi.',
        createdAt: anchor.subtract(const Duration(days: 1, hours: 10)),
        nickname: 'otodergi',
        avatarUrl: avatarCar1,
      ),
      _mockMessage(
        id: 'mock-p6',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-p2',
        content: 'Şerit takibi yağmurda biraz kararsız, kuru asfaltta gayet iyi.',
        createdAt: anchor.subtract(const Duration(days: 1, hours: 8, minutes: 20)),
        replyToMessageId: 'mock-p5',
        fullName: 'Cem Y.',
        avatarUrl: avatarPerson1,
      ),
    ]);
  } else if (brandLower.contains('togg')) {
    final toggTopic = modelLower.contains('t10f')
        ? 'T10F fastback bagaj hacmi ve tüketim'
        : 'T10X kış menzili ve Trugo deneyimi';

    list.addAll([
      _mockMessage(
        id: 'mock-t1',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-1',
        content:
            '$modelTrim kullanıcıları burada mı? Bugünün konusu: $toggTopic. Deneyim paylaşalım.',
        createdAt: anchor.subtract(const Duration(days: 5, hours: 2)),
        nickname: 'yerlioto',
        avatarUrl: avatarCar1,
      ),
      _mockMessage(
        id: 'mock-t2',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-2',
        content:
            'Benim $modelTrim şehir içi tüketimim bu hafta 18-19 kWh bandında, hava serinken normal gibi.',
        createdAt: anchor.subtract(const Duration(days: 5, hours: 1, minutes: 30)),
        replyToMessageId: 'mock-t1',
        fullName: 'Ali Yılmaz',
        avatarUrl: avatarPerson1,
      ),
      _mockMessage(
        id: 'mock-t3',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-3',
        content:
            'Trugo istasyonlarında bu model ile şarj eğrisi ilk 15 dakikada çok iyi geliyor.',
        createdAt: anchor.subtract(const Duration(days: 3, hours: 6)),
        nickname: 'mustafaK',
      ),
      _mockMessage(
        id: 'mock-t4',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-4',
        content:
            '$modelTrim için son yazılımda klima optimizasyonu hissedilir olmuş, menzile katkısı var.',
        createdAt: anchor.subtract(const Duration(days: 2, hours: 12)),
        nickname: 'ElektrikliAdam',
        avatarUrl: avatarCar2,
      ),
      _mockMessage(
        id: 'mock-t5',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-5',
        content:
            'Aynı fikirdeyim, özellikle trafikte beklerken tüketim daha stabil kaldı.',
        createdAt: anchor.subtract(const Duration(days: 2, hours: 11, minutes: 18)),
        replyToMessageId: 'mock-t4',
        fullName: 'Büşra Y.',
        avatarUrl: avatarPerson2,
      ),
      _mockMessage(
        id: 'mock-t6',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-6',
        content:
            '20 Mart itibarıyla ben $modelTrim ile 12 bin km gördüm, genel memnuniyet yüksek 👍',
        createdAt: anchor.subtract(const Duration(hours: 7)),
        nickname: 'gezgin_togg',
        avatarUrl: avatarPerson3,
      ),
    ]);
  } else if (brandLower.contains('tesla')) {
    final teslaTopic = modelLower.contains('model y')
        ? 'Model Y süspansiyon ve tüketim'
        : modelLower.contains('model 3')
            ? 'Model 3 Highland yol sesi'
            : '$modelTrim günlük kullanım';

    list.addAll([
      _mockMessage(
        id: 'mock-ts1',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-11',
        content: '$modelTrim sahipleri, bu haftaki başlık: $teslaTopic',
        createdAt: anchor.subtract(const Duration(days: 4, hours: 4)),
        nickname: 'BataryaKafası',
        avatarUrl: avatarPerson3,
      ),
      _mockMessage(
        id: 'mock-ts2',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-12',
        content:
            'Benim $modelTrim uzun yolda 120 sabitte gayet iyi, rüzgar olunca bariz etkileniyor.',
        createdAt: anchor.subtract(const Duration(days: 4, hours: 3, minutes: 20)),
        replyToMessageId: 'mock-ts1',
        nickname: 'teslaPilot',
        avatarUrl: avatarCar2,
      ),
      _mockMessage(
        id: 'mock-ts3',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-13',
        content:
            'Bu modelde yazılım güncellemeleri çok şey değiştiriyor, son iki sürümde otopilot daha akıcı.',
        createdAt: anchor.subtract(const Duration(days: 2, hours: 8)),
        fullName: 'Ahmet Duran',
      ),
      _mockMessage(
        id: 'mock-ts4',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-14',
        content:
            '$modelTrim için lastik sesi konusu bende 19 jantta arttı, 18 jant daha konforlu gibi.',
        createdAt: anchor.subtract(const Duration(days: 1, hours: 16)),
        nickname: 'tesla_tr',
        avatarUrl: avatarCar1,
      ),
      _mockMessage(
        id: 'mock-ts5',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-15',
        content: 'Katılıyorum, ben de 18 janta geçince menzil ve konfor birlikte toparladı.',
        createdAt: anchor.subtract(const Duration(days: 1, hours: 15, minutes: 10)),
        replyToMessageId: 'mock-ts4',
        fullName: 'Selin K.',
        avatarUrl: avatarPerson2,
      ),
      _mockMessage(
        id: 'mock-ts6',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-16',
        content: '20 Mart itibarıyla $modelTrim ile 9 bin km: genel notum 8.5/10.',
        createdAt: anchor.subtract(const Duration(hours: 6)),
        nickname: 'aydinlik',
        avatarUrl: avatarPerson1,
      ),
    ]);
  } else {
    // Tüm diğer markalar/modeller için de mutlaka sabit konuşma üret.
    final genericTopic = '$brand $modelTrim kullanıcı deneyimi';
    list.addAll([
      _mockMessage(
        id: 'mock-o1',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-21',
        content: '$genericTopic başlığında: en çok memnun olduğunuz özellik ne oldu?',
        createdAt: anchor.subtract(const Duration(days: 5, hours: 1)),
        nickname: 'yeni_ev',
      ),
      _mockMessage(
        id: 'mock-o2',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-22',
        content:
            'Benim için en iyi taraf sessizlik ve günlük kullanım maliyeti. $modelTrim şehir içi çok keyifli.',
        createdAt: anchor.subtract(const Duration(days: 5, minutes: 36)),
        replyToMessageId: 'mock-o1',
        fullName: 'Kemal B.',
        avatarUrl: avatarPerson1,
      ),
      _mockMessage(
        id: 'mock-o3',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-23',
        content:
            '$modelTrim için bakım periyotlarını yetkili servis tarafında netleştiren oldu mu?',
        createdAt: anchor.subtract(const Duration(days: 3, hours: 11)),
        nickname: 'elektromobil',
        avatarUrl: avatarCar1,
      ),
      _mockMessage(
        id: 'mock-o4',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-24',
        content:
            'Evet, ben geçen hafta sordum. Yazılım ve genel kontrol birlikte ilerliyor, ekstra sürpriz çıkmadı.',
        createdAt: anchor.subtract(const Duration(days: 3, hours: 10, minutes: 20)),
        replyToMessageId: 'mock-o3',
        nickname: 'EvSevdalisi',
      ),
      _mockMessage(
        id: 'mock-o5',
        communityId: communityId,
        category: category,
        profileId: 'mock-user-25',
        content:
            '20 Mart notu: $brand $modelTrim için toplulukta paylaşılan tüketim değerleri genel olarak iyi görünüyor.',
        createdAt: anchor.subtract(const Duration(hours: 9)),
        fullName: 'Bahar Akın',
        avatarUrl: avatarPerson2,
      ),
    ]);
  }

  // ListView reverse olduğu için mockları ters döndür.
  return list.reversed.toList();
}
