import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// FLUX — "Silent Luxury" / Telegram-style dark mode
/// Soft NAVY-dark background, white/grey text, mavi/teal aksanlar.
class FluxColors {
  /// Ana zemin: hafif lacivert ton, logonun siyah/mavi tabanına yakın.
  static const Color background = Color(0xFF0F141C);
  /// Kart zemini: background’dan bir ton açık.
  static const Color surface = Color(0xFF181F2A);
  /// Yükseltilmiş kartlar: bir ton daha açık / parlak.
  static const Color surfaceElevated = Color(0xFF202838);

  /// Ana aksan: logo'nun royal-blue tonu — badge, gönder butonu, aktif öğeler.
  static const Color neonGreen = Color(0xFF4A90E2); // royal blue (eski neon yeşil)
  /// İkincil aksan: buz-mavi / periwinkle — glow, bloom efektleri.
  static const Color neonCyan = Color(0xFF89B4F7);  // ice blue (eski neon cyan)
  static const Color amberDark = Color(0xFFE6A800);

  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Color(0xFFB3B3B3);
  static const Color error = Color(0xFFFF4444);

  /// Chat: my messages (right) — arka plan tonuna yakın şeffaf gri
  static const Color chatMyBubble = Color(0x99282828);
  /// Gönder yuvarlağı / aktif öğe - derin lacivert-mavi (logo bg ile uyumlu)
  static const Color chatMyBubbleBright = Color(0xFF1E3356);
  /// Chat: others' messages (left) — arka plan (1A1A1A) halinden katan şeffaf gri
  static const Color chatOtherBubble = Color(0x991E1E1E);
  /// Sohbet ekranı arka planı — biraz açık (ana arka plandan)
  static const Color chatBackground = Color(0xFF141A24);
  /// Chat aksan: tab / gönder butonu — login'deki royal blue ile aynı
  static const Color chatAccent = Color(0xFF4A90E2);

  /// Ana aksiyon butonları (Paylaş vb.) — royal blue ailesinin parlak tonu
  static const Color primaryAction = Color(0xFF5BA3F5);

  /// 6 renk: koyu arayüzle uyumlu premium "jewel" paleti.
  /// Kullanıcı adlarında canlı ama göz yormayan bir ayrışma verir.
  static const List<Color> accentPalette = [
    Color(0xFF4FC3B5), // yumuşak teal
    Color(0xFF6FA8FF), // premium mavi
    Color(0xFFC58BFF), // soft mor
    Color(0xFFFF9F7A), // sıcak mercan
    Color(0xFFE8C36A), // muted altın
    Color(0xFF7FD1A8), // sage/yeşil
  ];

  /// Kayıt sırasına göre atanmış indeks (0-5). Arka arkaya 6 üye farklı renk alır.
  static Color accentColorFromIndex(int index) {
    final i = index % accentPalette.length;
    return accentPalette[i >= 0 ? i : 0];
  }

  /// Eski üyeler / profil yoksa: user_id hash ile sabit renk.
  static Color accentForUserId(String userId) {
    if (userId.isEmpty) return chatAccent;
    int hash = 0;
    for (int i = 0; i < userId.length; i++) {
      hash = (hash * 31 + userId.codeUnitAt(i)) & 0x7FFFFFFF;
    }
    return accentPalette[hash % accentPalette.length];
  }

  /// Veritabanındaki sahte/varsayılan isimleri (kullanici_7c071 gibi) göstermeyelim.
  /// Böyle isimler için null döner; çağıran "Kullanıcı" veya "Anonim" kullanır.
  static String? sanitizeDisplayName(String? name) {
    if (name == null || name.trim().isEmpty) return null;
    final trimmed = name.trim();
    if (RegExp(r'^kullanici_[a-z0-9]+$', caseSensitive: false).hasMatch(trimmed)) return null;
    return trimmed;
  }

  /// Akış ve sohbet listesinde aynı mantık: önce sanitize edilmiş nickname/username/full_name,
  /// yoksa ham değer, son çare "Kullanıcı". Böylece akışta ne görünüyorsa sohbet listesinde de o görünür.
  static String displayNameFromProfile(Map<String, dynamic>? profile) {
    if (profile == null) return 'Kullanıcı';
    final nickname = (profile['nickname'] as String?)?.trim();
    final username = (profile['username'] as String?)?.trim();
    final fullName = (profile['full_name'] as String?)?.trim();
    return sanitizeDisplayName(nickname) ??
        sanitizeDisplayName(username) ??
        sanitizeDisplayName(fullName) ??
        (nickname != null && nickname.isNotEmpty ? nickname : (username != null && username.isNotEmpty ? username : (fullName != null && fullName.isNotEmpty ? fullName : 'Kullanıcı')));
  }

  /// Fallback: isim ile renk (userId yoksa). accentPalette ile aynı.
  static Color accentForUsername(String name) {
    if (name.isEmpty) return chatAccent;
    int hash = 0;
    for (int i = 0; i < name.length; i++) {
      hash = (hash * 31 + name.codeUnitAt(i)) & 0x7FFFFFFF;
    }
    return accentPalette[hash % accentPalette.length];
  }

  /// Profilde accent_color_index varsa onu kullan (kayıt sırasına göre); yoksa userId hash.
  static Color accentForProfileOrUserId(Map<String, dynamic>? profile, String? userId) {
    if (profile != null) {
      final idx = profile['accent_color_index'];
      if (idx != null) {
        final i = idx is int ? idx : (idx is num ? idx.toInt() : null);
        if (i != null) return accentColorFromIndex(i);
      }
    }
    return accentForUserId(userId ?? '');
  }
}

ThemeData buildFluxTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: FluxColors.background,
    primaryColor: FluxColors.neonGreen, // royal blue
    platform: defaultTargetPlatform,
    fontFamily: GoogleFonts.inter().fontFamily,
    textTheme: const TextTheme(
      bodyMedium: TextStyle(fontWeight: FontWeight.w400, fontSize: 14),
      bodySmall:  TextStyle(fontWeight: FontWeight.w400, fontSize: 12),
      titleMedium: TextStyle(fontWeight: FontWeight.w600),
    ),

    colorScheme: const ColorScheme.dark(
      primary: FluxColors.neonGreen,   // royal blue
      secondary: FluxColors.surfaceElevated,
      surface: FluxColors.surface,
      background: FluxColors.background,
      error: FluxColors.error,
    ),

    appBarTheme: AppBarTheme(
      backgroundColor: FluxColors.background,
      elevation: 0,
      centerTitle: true,
      iconTheme: IconThemeData(color: FluxColors.textPrimary),
      titleTextStyle: TextStyle(
        fontFamily: GoogleFonts.inter().fontFamily,
        color: FluxColors.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    ),

    cardTheme: CardThemeData(
      color: FluxColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: FluxColors.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: FluxColors.surfaceElevated),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: FluxColors.textSecondary, width: 1),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: const Color(0xFF4A90E2),
      selectionColor: const Color(0xFF4A90E2).withOpacity(0.25),
      selectionHandleColor: const Color(0xFF4A90E2),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1A2230),
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(
          color: Color(0x334A90E2), // royal blue border
          width: 1,
        ),
      ),
      contentTextStyle: TextStyle(
        fontFamily: GoogleFonts.inter().fontFamily,
        color: FluxColors.textPrimary,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.3,
      ),
      actionTextColor: FluxColors.primaryAction,
      disabledActionTextColor: FluxColors.textSecondary,
      showCloseIcon: false,
    ),
  );
}

/// Frosted-glass pill geri butonu — tüm AppBar'larda tutarlı görünüm için.
/// [isClose] true olunca ok yerine X ikonu gösterir.
class FluxPillBackButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool isClose;

  const FluxPillBackButton({
    super.key,
    this.onPressed,
    this.isClose = false,
  });

  @override
  Widget build(BuildContext context) {
    final onTap = onPressed ?? () => Navigator.of(context).pop();
    return Padding(
      padding: const EdgeInsets.only(left: 12, top: 8, bottom: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              height: 36,
              width: 36,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: Colors.white.withOpacity(0.28),
                  width: 1.4,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                isClose ? Icons.close_rounded : Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: Colors.white.withOpacity(0.96),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showFluxSnackBar(
  BuildContext context,
  SnackBar snackBar,
) {
  final messenger = ScaffoldMessenger.of(context);
  // Avoid stacked/queued snackbars feeling too long.
  messenger.hideCurrentSnackBar();
  return messenger.showSnackBar(
    snackBar,
    snackBarAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 220),
      reverseDuration: Duration(milliseconds: 2500),
    ),
  );
}
