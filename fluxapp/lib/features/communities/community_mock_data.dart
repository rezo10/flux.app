
List<Map<String, dynamic>> getGlobalMockups({
  required String communityId,
  required String brand,
  required String category,
  required String currentUserId,
}) {
  // Fixed point in time (March 14, 2026, 12:00 UTC) to prevent dynamic shifting.
  // From this point on, real user messages will naturally be more recent.
  final now = DateTime(2026, 3, 14, 12, 0, 0).toUtc();
  final list = <Map<String, dynamic>>[];

  // Yalnızca "genel" kategoriye mockup koyalım, diğer kategoriler temiz kalsın.
  if (category != 'genel') return [];

  final brandLower = brand.toLowerCase();

  // Avatar URL Havuzu
  const avatarCar1 = 'https://images.unsplash.com/photo-1552519507-da3b142c6e3d?q=80&w=200';
  const avatarCar2 = 'https://images.unsplash.com/photo-1494976388531-d1058494cdd8?q=80&w=200';
  const avatarPerson1 = 'https://images.unsplash.com/photo-1527980965255-d3b416303d12?q=80&w=200';
  const avatarPerson2 = 'https://images.unsplash.com/photo-1494790108377-be9c29b29330?q=80&w=200';
  const avatarPerson3 = 'https://images.unsplash.com/photo-1599566150163-29194dcaad36?q=80&w=200';

  if (brandLower.contains('togg')) {
    list.addAll([
      {
        'id': 'mock-t1',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-1',
        'content': 'Herkese merhaba, T10X aracımı teslim aldım. Trugo kartını nereden temin edebilirim, uygulamadan mı yollanıyor?',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(days: 1, hours: 2)).toIso8601String(),
        'profiles': {
          'nickname': 'yerlioto',
          'full_name': null,
          'avatar_url': avatarCar1,
        }
      },
      {
        'id': 'mock-t2',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-2',
        'content': 'hayırlı olsun hocam, trumore uygulamasından sipariş ediyorsunuz ptt kargo ile 1 haftada geliyor.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(days: 1, hours: 1, minutes: 40)).toIso8601String(),
        'reply_to_message_id': 'mock-t1',
        'profiles': {
          'nickname': null,
          'full_name': 'Ali yılmaz',
          'avatar_url': avatarPerson1,
        }
      },
      {
        'id': 'mock-t3',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-3',
        'content': 'Teşekkürler bilgi için 😊',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(days: 1, hours: 1, minutes: 10)).toIso8601String(),
        'profiles': {
          'nickname': 'mustafaK',
          'full_name': null,
          'avatar_url': null,
        }
      },
      {
        'id': 'mock-t4',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-4',
        'content': 'arkadaşlar v1.4 yazılım güncellemesi bayilerde atılmaya başlanmış. yüz tanıma falan gelmiş diyorlar deneyen oldu mu?',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 15)).toIso8601String(),
        'profiles': {
          'nickname': 'ElektrikliAdam',
          'full_name': null,
          'avatar_url': avatarCar2,
        }
      },
      {
        'id': 'mock-t5',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-5',
        'content': 'Ben geçen hafta Zeytinburnu servisinde attırdım, evet yüz tanıma çok iyi çalışıyor profile otomatik geçiyor.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 14)).toIso8601String(),
        'reply_to_message_id': 'mock-t4',
        'profiles': {
          'nickname': null,
          'full_name': 'Büşra Y.',
          'avatar_url': avatarPerson2,
        }
      },
      {
        'id': 'mock-t6',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-6',
        'content': 'Kış aylarında uzun menzilli versiyon ile reel kullanımda kaç km görüyorsunuz? Havalar soğudu menzil epey düştü sanki bende.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 8)).toIso8601String(),
        'profiles': {
          'nickname': 'gezgin_t10x',
          'full_name': null,
          'avatar_url': null,
        }
      },
      {
        'id': 'mock-t7',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-7',
        'content': 'Kış lastikleri + klima açık olunca menzilin %20 düşmesi tüm elektrikli araçlarda standart. Togg\'a özel bir durum değil.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 7)).toIso8601String(),
        'profiles': {
          'nickname': null,
          'full_name': 'Mert can',
          'avatar_url': avatarPerson3,
        }
      },
      {
        'id': 'mock-t8',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-6',
        'content': 'anladım hocam ilk tecrübem olunca biraz tedirgin olmuştum.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 6, minutes: 45)).toIso8601String(),
        'reply_to_message_id': 'mock-t7',
        'profiles': {
          'nickname': 'gezgin_t10x',
          'full_name': null,
          'avatar_url': null,
        }
      },
      {
        'id': 'mock-t9',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-8',
        'content': 'Cam tavanına perde taktıran oldu mu? Yazın sıcak oluyor deniyor kaplatma dışı çözüm var mıdır.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 2)).toIso8601String(),
        'profiles': {
          'nickname': 'cenk_togg',
          'full_name': null,
          'avatar_url': avatarCar1,
        }
      },
      {
        'id': 'mock-t10',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-1',
        'content': 'gecen ay yetkili serviste orjinal perde taktırdım ben. baya estetik duruyor tavanın içinde kayboluyor önerebilirim hocam.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(minutes: 30)).toIso8601String(),
        'reply_to_message_id': 'mock-t9',
        'profiles': {
          'nickname': 'yerlioto',
          'full_name': null,
          'avatar_url': avatarCar1,
        }
      }
    ]);
  } else if (brandLower.contains('tesla')) {
    list.addAll([
      {
        'id': 'mock-ts1',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-11',
        'content': 'Arkadaşlar merhaba, hava -5 derecelere düştü. Kış lastikleriyle Model Y Long Range kullananların menzilleri ne alemde?',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(days: 2)).toIso8601String(),
        'profiles': {
          'nickname': 'BataryaKafası',
          'full_name': null,
          'avatar_url': avatarPerson3,
        }
      },
      {
        'id': 'mock-ts2',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-12',
        'content': 'kışın ısı pompası harikalar yaratıyor ama yine de 380km falan anca çıkıyor tam şarjla.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(days: 1, hours: 23)).toIso8601String(),
        'reply_to_message_id': 'mock-ts1',
        'profiles': {
          'nickname': 'teslaPilot',
          'full_name': null,
          'avatar_url': avatarCar2,
        }
      },
      {
        'id': 'mock-ts3',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-13',
        'content': 'Ben Performance kullanıyorum, 20 jantla 340 lara kadar inebiliyor. o lastikler menzili çok törpülüyor.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(days: 1, hours: 10)).toIso8601String(),
        'profiles': {
          'nickname': null,
          'full_name': 'Ahmet duran',
          'avatar_url': null,
        }
      },
      {
        'id': 'mock-ts4',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-14',
        'content': 'Arkadaşlar araç içindeyken premium connectivity paketi 1 ay sonra bitiyor diyor. tr de aktif edilecek mi kredi kartı ile?',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 20)).toIso8601String(),
        'profiles': {
          'nickname': 'tesla_tr',
          'full_name': null,
          'avatar_url': avatarCar1,
        }
      },
      {
        'id': 'mock-ts5',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-15',
        'content': 'henüz aktif değil ne yazık ki, herkes telefonun kişisel erişim noktasından wifi ile bağlanarak çözüyor. araca binerken otomatik bağlanıyor valla.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 19, minutes: 30)).toIso8601String(),
        'reply_to_message_id': 'mock-ts4',
        'profiles': {
          'nickname': null,
          'full_name': 'selin_',
          'avatar_url': avatarPerson2,
        }
      },
      {
        'id': 'mock-ts6',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-16',
        'content': 'Selamlar! Sentry mode (Nöbetçi Modu) sürekli açık kalıyorsa geceden sabaha %3-4 zaten gidiyor şarj. o da büyük etken bilginiz olsun.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 9)).toIso8601String(),
        'profiles': {
          'nickname': 'aydinlik',
          'full_name': null,
          'avatar_url': avatarPerson1,
        }
      },
      {
        'id': 'mock-ts7',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-11',
        'content': 'evin otoparkında kapatsam mı gece?',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 8)).toIso8601String(),
        'reply_to_message_id': 'mock-ts6',
        'profiles': {
          'nickname': 'BataryaKafası',
          'full_name': null,
          'avatar_url': avatarPerson3,
        }
      },
      {
        'id': 'mock-ts8',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-16',
        'content': 'güvenlik sıkıntısı yoksa kesin kapat, ben işleme menüsünden EV hariç heryerde aç seçeneğini tikledim otomatik evde kapanıyor',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 7)).toIso8601String(),
        'reply_to_message_id': 'mock-ts7',
        'profiles': {
          'nickname': 'aydinlik',
          'full_name': null,
          'avatar_url': avatarPerson1,
        }
      },
      {
        'id': 'mock-ts9',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-17',
        'content': 'Vision park asistanı hala bazen çok absürt engeller görüyor sizde de durum böyle mi güncelleme bekliyoruz',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 3)).toIso8601String(),
        'profiles': {
          'nickname': null,
          'full_name': 'Kaan T.',
          'avatar_url': null,
        }
      },
      {
        'id': 'mock-ts10',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-12',
        'content': 'High Fidelity Park Assist süper aslında ama dar sokaklarda kamyon çıkarıyor bazen ekrana 😂 alışıyorsun yavaş yavaş',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(minutes: 45)).toIso8601String(),
        'reply_to_message_id': 'mock-ts9',
        'profiles': {
          'nickname': 'teslaPilot',
          'full_name': null,
          'avatar_url': avatarCar2,
        }
      }
    ]);
  } else {
    // Diğer Markalar: BMW, Mercedes, Porsche vs (3-5 Mesaj)
    list.addAll([
      {
        'id': 'mock-o1',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-21',
        'content': 'Herkese selam, yeni aracım için kasko araştırıyorum da çok uçuk rakamlar veriyorlar bataryadan dolayı. Siz hangi firmadan yaptırdınız?',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(days: 3)).toIso8601String(),
        'profiles': {
          'nickname': 'yeni_ev',
          'full_name': null,
          'avatar_url': null,
        }
      },
      {
        'id': 'mock-o2',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-22',
        'content': 'Dostum elektrikli araç kasko poliçelerinde IMM limitine ve yetkili servis onarım şartına çok dikkat et. X sigortaya yaptırdım ben nispeten uygundu.',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(days: 2)).toIso8601String(),
        'reply_to_message_id': 'mock-o1',
        'profiles': {
          'nickname': null,
          'full_name': 'Kemal B.',
          'avatar_url': avatarPerson1,
        }
      },
      {
        'id': 'mock-o3',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-23',
        'content': 'Şarj istasyon ağlarında hangisini tavsiye edersiniz? ZES mi Eşarj mı?',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 12)).toIso8601String(),
        'profiles': {
          'nickname': 'elektromobil',
          'full_name': null,
          'avatar_url': avatarCar1,
        }
      },
      {
        'id': 'mock-o4',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-24',
        'content': 'güzergaha göre değişir ama ikisinin de uygulamasını indirip üye olmak şart. yolda kalmayalım :D',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 10)).toIso8601String(),
        'reply_to_message_id': 'mock-o3',
        'profiles': {
          'nickname': 'EvSevdalisi',
          'full_name': null,
          'avatar_url': null,
        }
      },
      {
        'id': 'mock-o5',
        'community_id': communityId,
        'category': category,
        'profile_id': 'mock-user-25',
        'content': 'Bazen DC şarja taktığımda batarya çok sıcak / soğuksa ilk 10 dk yavaş şarj aralığında takılıyor. Bunu yaşayan var mı başka?',
        'message_type': 'text',
        'created_at': now.subtract(const Duration(hours: 1)).toIso8601String(),
        'profiles': {
          'nickname': null,
          'full_name': 'Bahar akın',
          'avatar_url': avatarPerson2,
        }
      }
    ]);
  }

  // Reverse list because ListView.builder is reversed
  return list.reversed.toList();
}
