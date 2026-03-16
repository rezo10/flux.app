import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../supabase_client.dart';
import '../../services/notification_service.dart';
import '../../theme.dart';
import '../../widgets/flux_logo.dart';
import '../../widgets/spinning_flux_logo.dart';
import '../home/main_scaffold.dart';
import 'privacy_policy_page.dart';
import 'register_screen.dart';
import 'terms_of_service_page.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _hasAgreed = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text.trim();

      final signInResp = await supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      if (signInResp.session == null) {
        throw const AuthException('Giriş başarısız.');
      }
      if (mounted) {
        // Bildirim token'ını kullanıcı ile eşleştir
        await NotificationService.instance.updateToken();
        
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const MainScaffold()),
        );
      }
    } on AuthException catch (e) {
      final msg = e.message ?? '';
      String localized;
      if (msg.toLowerCase().contains('email') &&
          msg.toLowerCase().contains('confirm')) {
        localized =
            'E-posta adresin henüz doğrulanmamış. Lütfen gelen kutunu ve özellikle SPAM (Gereksiz) klasörünü kontrol edip bağlantıya tıkla.';
      } else if (msg.toLowerCase().contains('invalid login credentials')) {
        localized = 'E-posta veya şifre hatalı.';
      } else {
        localized = msg;
      }
      setState(() => _error = localized);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _sendPasswordReset() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() {
        _error = 'Şifre sıfırlamak için önce e-posta adresini gir.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Native: fluxapp://reset-password → uygulamayı açar, ResetPasswordScreen gösterilir.
      // Web: mevcut origin kullanılır.
      final redirectTo = kIsWeb
          ? Uri.base.origin
          : 'fluxapp://reset-password';
      await supabase.auth.resetPasswordForEmail(
        email,
        redirectTo: redirectTo,
      );

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: FluxColors.surfaceElevated,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.mark_email_unread_rounded, color: FluxColors.chatAccent),
              SizedBox(width: 12),
              Expanded(child: Text('E-posta Gönderildi', style: TextStyle(color: FluxColors.textPrimary, fontSize: 18))),
            ],
          ),
          content: RichText(
            text: const TextSpan(
              style: TextStyle(color: FluxColors.textSecondary, height: 1.5, fontSize: 14),
              children: [
                TextSpan(text: 'Şifre sıfırlama bağlantısı e-posta adresine gönderildi.\n\n'),
                TextSpan(
                  text: 'ÖNEMLİ: ',
                  style: TextStyle(color: Colors.amber, fontWeight: FontWeight.w500),
                ),
                TextSpan(
                  text: 'Sistemimiz yeni olduğu için doğrulama e-postaları bazen ',
                ),
                TextSpan(
                  text: 'GEREKSİZ (SPAM)',
                  style: TextStyle(color: Colors.amber, fontWeight: FontWeight.w500),
                ),
                TextSpan(
                  text: ' klasörüne düşebiliyor. Lütfen o klasörü de mutlaka kontrol et.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Tamam, anladım', style: TextStyle(color: FluxColors.chatAccent, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showTermsOfService() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const TermsOfServicePage(),
      ),
    );
  }

  void _showPrivacyPolicy() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const PrivacyPolicyPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: FluxColors.background,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          color: FluxColors.background,
          image: DecorationImage(
            image: AssetImage('assets/images/lacivert_arkaplan.jpeg'),
            fit: BoxFit.cover,
            opacity: 0.18,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => FocusScope.of(context).unfocus(),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const _FluxLogoHeader(),
                                const SizedBox(height: 24),
                                Text(
                                  'Keşfet. Oku. Paylaş.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: const Color(0xFFE8F0FF), // Beyaza çalan çok açık buz mavisi (aydınlık katar)
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.4,
                                    fontSize: 16,
                                    shadows: [
                                      const Shadow(
                                        color: Color(0xFF224A90), // Logonun renginden arkaya tatlı bir parlama
                                        blurRadius: 10,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 32),
                                Container(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    20,
                                    20,
                                    18,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.42),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.08),
                                      width: 1.1,
                                    ),
                                  ),
                                  child: Form(
                                    key: _formKey,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        TextFormField(
                                          controller: _emailController,
                                          cursorColor: Colors.white.withOpacity(0.9),
                                          style: const TextStyle(
                                            color: FluxColors.textPrimary,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          textInputAction:
                                              TextInputAction.next,
                                          decoration: InputDecoration(
                                            labelText: 'E-posta',
                                            labelStyle: TextStyle(
                                              color: FluxColors.textSecondary.withOpacity(0.95),
                                              fontWeight: FontWeight.w500,
                                            ),
                                            focusedBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(12),
                                              borderSide: BorderSide(
                                                color: Colors.white.withOpacity(0.9),
                                                width: 1.2,
                                              ),
                                            ),
                                            enabledBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(12),
                                              borderSide: BorderSide(
                                                color: FluxColors.surfaceElevated.withOpacity(0.8),
                                              ),
                                            ),
                                          ),
                                          validator: (value) {
                                            final trimmed =
                                                value?.trim() ?? '';
                                            if (trimmed.isEmpty) {
                                              return 'Lütfen geçerli bir e-posta adresi girin.';
                                            }
                                            final emailRegex = RegExp(
                                              r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                            );
                                            if (!emailRegex
                                                .hasMatch(trimmed)) {
                                              return 'Lütfen geçerli bir e-posta adresi girin.';
                                            }
                                            return null;
                                          },
                                        ),
                                        const SizedBox(height: 16),
                                        TextFormField(
                                          controller: _passwordController,
                                          cursorColor: Colors.white.withOpacity(0.9),
                                          style: const TextStyle(
                                            color: FluxColors.textPrimary,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          obscureText: _obscurePassword,
                                          textInputAction:
                                              TextInputAction.done,
                                          decoration: InputDecoration(
                                            labelText: 'Şifre',
                                            labelStyle: TextStyle(
                                              color: FluxColors.textSecondary.withOpacity(0.95),
                                              fontWeight: FontWeight.w500,
                                            ),
                                            focusedBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(12),
                                              borderSide: BorderSide(
                                                color: Colors.white.withOpacity(0.9),
                                                width: 1.2,
                                              ),
                                            ),
                                            enabledBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(12),
                                              borderSide: BorderSide(
                                                color: FluxColors.surfaceElevated.withOpacity(0.8),
                                              ),
                                            ),
                                            suffixIcon: IconButton(
                                              icon: Icon(
                                                _obscurePassword
                                                    ? Icons.visibility_off
                                                    : Icons.visibility,
                                                size: 20,
                                                color: FluxColors.textSecondary,
                                              ),
                                              onPressed: () {
                                                setState(() {
                                                  _obscurePassword =
                                                      !_obscurePassword;
                                                });
                                              },
                                            ),
                                          ),
                                          validator: (value) {
                                            if (value == null ||
                                                value.isEmpty) {
                                              return 'Şifre gerekli';
                                            }
                                            if (value.length < 6) {
                                              return 'En az 6 karakter';
                                            }
                                            return null;
                                          },
                                        ),
                                        const SizedBox(height: 8),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton(
                                            onPressed: _isLoading
                                                ? null
                                                : _sendPasswordReset,
                                            style: TextButton.styleFrom(
                                              padding: EdgeInsets.zero,
                                              minimumSize: const Size(0, 0),
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            child: Text(
                                              'Şifremi Unuttum',
                                              style: const TextStyle(
                                                color: Color(0xFF224A90),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                decoration:
                                                    TextDecoration.underline,
                                                decorationColor:
                                                    Color(0xFF224A90),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Checkbox(
                                              value: _hasAgreed,
                                              activeColor:
                                                  FluxColors.chatAccent,
                                              onChanged: (value) {
                                                setState(
                                                  () => _hasAgreed =
                                                      value ?? false,
                                                );
                                              },
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: _AgreementText(
                                                onTapTerms:
                                                    _showTermsOfService,
                                                onTapPrivacy:
                                                    _showPrivacyPolicy,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 16),
                                        if (_error != null)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 12.0,
                                            ),
                                            child: Text(
                                              _error!,
                                              style: const TextStyle(
                                                color: Colors.redAccent,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        SizedBox(
                                          width: double.infinity,
                                          child: FilledButton(
                                            onPressed: _isLoading ||
                                                    !_hasAgreed
                                                ? null
                                                : _signIn,
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  FluxColors.chatAccent,
                                              foregroundColor: Colors.white,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 16,
                                              ),
                                              shape:
                                                  RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                              ),
                                            ),
                                            child: _isLoading
                                                ? const SizedBox(
                                                    width: 24,
                                                    height: 24,
                                                    child: SpinningFluxLogo(size: 24),
                                                  )
                                                : const Text(
                                                    'Giriş yap',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      letterSpacing: 0.8,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        FractionallySizedBox(
                                          widthFactor: 0.82,
                                          child: OutlinedButton(
                                            onPressed: _isLoading
                                                ? null
                                                : () {
                                                    Navigator.of(context)
                                                        .push(
                                                      MaterialPageRoute(
                                                        builder: (_) =>
                                                            const RegisterScreen(),
                                                      ),
                                                    );
                                                  },
                                            style: OutlinedButton.styleFrom(
                                              side: const BorderSide(
                                                color: Color(0xFF224A90),
                                                width: 1.2,
                                              ),
                                              foregroundColor: const Color(0xFF224A90),
                                              padding: const EdgeInsets
                                                  .symmetric(
                                                vertical: 14,
                                              ),
                                              shape:
                                                  RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                              ),
                                            ),
                                            child: const Text(
                                              'Kayıt ol',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w500,
                                                letterSpacing: 0.8,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'FLUX · Electric vehicle community',
                style: TextStyle(
                  color: FluxColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _AgreementText extends StatelessWidget {
  final VoidCallback onTapTerms;
  final VoidCallback onTapPrivacy;

  const _AgreementText({
    required this.onTapTerms,
    required this.onTapPrivacy,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: FluxColors.textSecondary,
          height: 1.25,
        );

    final linkStyle = baseStyle?.copyWith(
      color: const Color(0xFF224A90),
      fontWeight: FontWeight.w500,
      decoration: TextDecoration.underline,
      decorationColor: const Color(0xFF224A90),
    );

    return Text.rich(
      TextSpan(
        text: 'Kullanım Şartları ve ',
        style: baseStyle,
        children: [
          TextSpan(
            text: 'Gizlilik Politikası\'nı',
            style: linkStyle,
            recognizer: TapGestureRecognizer()..onTap = onTapTerms,
          ),
          const TextSpan(text: ' okudum ve '),
          TextSpan(
            text: 'kabul ediyorum',
            style: linkStyle,
            recognizer: TapGestureRecognizer()..onTap = onTapPrivacy,
          ),
          const TextSpan(text: '.'),
        ],
      ),
    );
  }
}

class _FluxLogoHeader extends StatelessWidget {
  const _FluxLogoHeader();

  @override
  Widget build(BuildContext context) {
    const double size = 180;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.75,
            height: size * 0.75,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size * 0.25),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF224A90).withOpacity(0.35),
                  blurRadius: 40,
                  spreadRadius: 8,
                ),
              ],
            ),
          ),
          const FluxLogo(size: size),
        ],
      ),
    );
  }
}



