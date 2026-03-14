import 'package:flutter/services.dart';

/// Premium haptic feedback servisi - iOS ve Android için optimize edilmiş titreşim efektleri.
/// 
/// iOS: HapticFeedback ile zengin impact çeşitleri (light, medium, heavy, selection)
/// Android: Vibration API ile basit ama etkili titreşim
/// 
/// Kullanım:
/// ```dart
/// await HapticService.instance.mediumImpact(); // Beğeni, mesaj gönder vb.
/// await HapticService.instance.success();      // İşlem başarılı
/// ```
class HapticService {
  HapticService._();
  static final HapticService instance = HapticService._();

  /// Hafif dokunma hissi - küçük butonlar, toggle'lar, bookmark
  /// iOS: UIImpactFeedbackGenerator - light
  /// Android: Kısa vibrasyon (20ms)
  Future<void> lightImpact() async {
    try {
      await HapticFeedback.lightImpact();
    } catch (_) {
      // Hata olursa sessizce devam et
    }
  }

  /// Orta şiddetli dokunma - beğeni, yorum gönder, mesaj gönder
  /// iOS: UIImpactFeedbackGenerator - medium
  /// Android: Orta vibrasyon (30ms)
  Future<void> mediumImpact() async {
    try {
      await HapticFeedback.mediumImpact();
    } catch (_) {
      // Hata olursa sessizce devam et
    }
  }

  /// Ağır dokunma - post oluştur, kullanıcı engelle, önemli aksiyonlar
  /// iOS: UIImpactFeedbackGenerator - heavy
  /// Android: Güçlü vibrasyon (40ms)
  Future<void> heavyImpact() async {
    try {
      await HapticFeedback.heavyImpact();
    } catch (_) {
      // Hata olursa sessizce devam et
    }
  }

  /// Seçim tıklaması - liste öğeleri, tab değişimi, dropdown seçimi
  /// iOS: UISelectionFeedbackGenerator
  /// Android: Hafif vibrasyon (15ms)
  Future<void> selectionClick() async {
    try {
      await HapticFeedback.selectionClick();
    } catch (_) {
      // Hata olursa sessizce devam et
    }
  }

  /// Başarılı işlem bildirimi - post paylaşıldı, profil güncellendi, vb.
  /// iOS: UINotificationFeedbackGenerator - success
  /// Android: İki kısa vibrasyon (pattern)
  Future<void> success() async {
    try {
      // Flutter'ın built-in notification feedback'i yok, heavy impact kullanıyoruz
      await HapticFeedback.heavyImpact();
      // Premium his için çift tap simülasyonu
      await Future.delayed(const Duration(milliseconds: 80));
      await HapticFeedback.lightImpact();
    } catch (_) {
      // Hata olursa sessizce devam et
    }
  }

  /// Uyarı bildirimi - dikkat gerektirir (silme onayı, çıkış)
  /// iOS: UINotificationFeedbackGenerator - warning
  /// Android: Orta-uzun vibrasyon
  Future<void> warning() async {
    try {
      await HapticFeedback.mediumImpact();
      await Future.delayed(const Duration(milliseconds: 120));
      await HapticFeedback.mediumImpact();
    } catch (_) {
      // Hata olursa sessizce devam et
    }
  }

  /// Hata bildirimi - işlem başarısız, validasyon hatası
  /// iOS: UINotificationFeedbackGenerator - error
  /// Android: Üç kısa vibrasyon (pattern)
  Future<void> error() async {
    try {
      await HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 60));
      await HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 60));
      await HapticFeedback.heavyImpact();
    } catch (_) {
      // Hata olursa sessizce devam et
    }
  }

  /// Combo: Ses efekti ile senkronize haptic (örn: beğeni butonunda hem ses hem haptic)
  /// [soundCallback] ses çalma fonksiyonu, [hapticType] haptic tipi
  Future<void> withSound(
    Future<void> Function() soundCallback, {
    HapticType hapticType = HapticType.medium,
  }) async {
    // Haptic ve ses paralel çalsın (daha senkronize his)
    await Future.wait([
      soundCallback(),
      _executeHaptic(hapticType),
    ]);
  }

  Future<void> _executeHaptic(HapticType type) async {
    switch (type) {
      case HapticType.light:
        await lightImpact();
        break;
      case HapticType.medium:
        await mediumImpact();
        break;
      case HapticType.heavy:
        await heavyImpact();
        break;
      case HapticType.selection:
        await selectionClick();
        break;
      case HapticType.success:
        await success();
        break;
      case HapticType.warning:
        await warning();
        break;
      case HapticType.error:
        await error();
        break;
    }
  }
}

/// Haptic feedback tipleri
enum HapticType {
  light,
  medium,
  heavy,
  selection,
  success,
  warning,
  error,
}
