import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Merkezi ses servisi - Android'de ses efektlerinin düzgün çalışması için
/// AudioContext ve ReleaseMode ayarları gerekir.
class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();

  /// Android'de ses çalma sorunlarını önlemek için AudioContext ayarlanır.
  /// gainTransientMayDuck: Diğer sesler çalarken kısa süreli efekt sesleri duyulur.
  static Future<void> _ensureAudioContext(AudioPlayer player) async {
    if (kIsWeb) return;
    await player.setAudioContext(
      AudioContext(
        android: AudioContextAndroid(
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.assistanceSonification,
          stayAwake: false,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient,
          options: const {AVAudioSessionOptions.mixWithOthers},
        ),
      ),
    );
  }

  /// Asset ses dosyasını oynatır.
  /// [assetPath] örn: 'sounds/postsuccess.mp3' (assets/ prefix eklenmez)
  Future<void> playAsset(String assetPath, {double volume = 0.3}) async {
    if (assetPath.isEmpty) return;
    try {
      if (kDebugMode) {
        debugPrint('🔊 Ses çalmaya çalışılıyor: $assetPath');
      }
      final player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.release);
      await _ensureAudioContext(player);
      await player.setVolume(volume);
      await player.play(AssetSource(assetPath));
      if (kDebugMode) {
        debugPrint('✅ Ses başarıyla çalındı: $assetPath');
      }
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Ses çalma hatası: $e');
        debugPrint('Stack trace: $stackTrace');
      }
      // Production'da sessizce yut; ses çalmazsa uygulama bozulmasın.
    }
  }

  /// Post paylaşma başarı sesi
  Future<void> playPostSuccess() => playAsset('sounds/postsuccess.mp3');

  /// Beğeni sesi
  Future<void> playLikeSound() => playAsset('sounds/fluxlikesound.mp3');

  /// Mesaj bildirimi sesi
  Future<void> playMessageSound() => playAsset('sounds/fluxmessagesound.mp3');
}
