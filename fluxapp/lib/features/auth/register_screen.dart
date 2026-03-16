import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/flux_logo.dart';
import '../../widgets/spinning_flux_logo.dart';
import 'privacy_policy_page.dart';
import 'terms_of_service_page.dart';
import 'email_verification_screen.dart';
import '../../services/notification_service.dart';
import '../home/main_scaffold.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _hasAgreed = false;
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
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

  Future<void> _signUp() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_hasAgreed) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text.trim();

      final username = _usernameController.text.trim();

      // E-posta doğrulama linkinin yönlendiği adres.
      // Native (iOS/Android): fluxapp://auth-callback → uygulama açılır.
      // Web: mevcut origin kullanılır.
      final emailRedirectTo = kIsWeb
          ? Uri.base.origin
          : 'fluxapp://auth-callback';

      final response = await supabase.auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: emailRedirectTo,
        data: {
          'username': username,
          'full_name': username,
        },
      );

      if (response.user == null) {
        setState(() {
          _error = 'Kayıt işlemi tamamlanamadı. Lütfen e-posta onayını kontrol edin.';
        });
        return;
      }

      // Supabase güvenlik sebebiyle var olan maillerle kayıtta hata atmaz, sahte user döner.
      // Ancak "identities" dizisi boş olur (eğer mail daha önce alınmışsa).
      if (response.user!.identities == null || response.user!.identities!.isEmpty) {
        setState(() {
          _error = 'Bu e-posta adresi ile zaten kayıtlı bir hesap var.';
        });
        return;
      }

      // Profil satırını hemen oluştur; sohbet/feed'de isim görünsün (nickname).
      try {
        await supabase.from('profiles').upsert(
          {
            'id': response.user!.id,
            'nickname': username.isNotEmpty
                ? username
                : response.user!.email ?? 'Kullanıcı',
          },
          onConflict: 'id',
        );
      } catch (_) {}

      if (!mounted) return;

      // E-posta doğrulaması gerekiyorsa verification ekranına yönlendir
      final emailConfirmedAt = response.user?.emailConfirmedAt;
      if (emailConfirmedAt == null || emailConfirmedAt.isEmpty) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => EmailVerificationScreen(
              email: email,
              password: password,
            ),
          ),
          (route) => false,
        );
      } else {
        // Bildirim token'ını kullanıcı ile eşleştir
        await NotificationService.instance.updateToken();
        
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MainScaffold()),
          (route) => false,
        );
      }
    } on AuthException catch (e) {
      String errorMsg = e.message;
      if (errorMsg.contains('Database error saving new user') ||
          errorMsg.contains('unexpected_failure')) {
        errorMsg = 'Bu kullanıcı adı önceden alınmış.';
      } else if (errorMsg.contains('User already registered') || e.statusCode == '400') {
        errorMsg = 'Bu e-posta adresi ile zaten kayıtlı bir hesap var.';
      }
      setState(() => _error = errorMsg);
    } catch (e) {
      String errorMsg = e.toString();
      if (errorMsg.contains('Database error saving new user') ||
          errorMsg.contains('unexpected_failure')) {
        errorMsg = 'Bu kullanıcı adı önceden alınmış.';
      }
      setState(() => _error = errorMsg);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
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
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SafeArea(
                child: Column(
                  children: [
                    Expanded(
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
                                    const _RegisterLogoHeader(),
                                    const SizedBox(height: 20),
                                    Text(
                                      'Aramıza katıl. FLUX topluluğuna bağlan.',
                                      textAlign: TextAlign.center,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        color: FluxColors.textSecondary,
                                        letterSpacing: 1.1,
                                      ),
                                    ),
                                    const SizedBox(height: 28),
                                    Form(
                                      key: _formKey,
                                      child: Column(
                                        children: [
                                          TextFormField(
                                            controller: _usernameController,
                                            textCapitalization:
                                                TextCapitalization.none,
                                            autocorrect: false,
                                            textInputAction:
                                                TextInputAction.next,
                                            decoration: const InputDecoration(
                                              labelText: 'Kullanıcı Adı',
                                            ),
                                            validator: (value) {
                                              final trimmed =
                                                  value?.trim() ?? '';
                                              if (trimmed.isEmpty) {
                                                return 'Kullanıcı adı gerekli';
                                              }
                                              return null;
                                            },
                                          ),
                                          const SizedBox(height: 16),
                                          TextFormField(
                                            controller: _emailController,
                                            keyboardType:
                                                TextInputType.emailAddress,
                                            textInputAction:
                                                TextInputAction.next,
                                            decoration: const InputDecoration(
                                              labelText: 'E-posta',
                                            ),
                                            validator: (value) {
                                              final trimmed =
                                                  value?.trim() ?? '';
                                              if (trimmed.isEmpty) {
                                                return 'Lütfen geçerli bir e-posta adresi girin.';
                                              }
                                              final emailRegex = RegExp(
                                                  r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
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
                                            obscureText: _obscurePassword,
                                            textInputAction:
                                                TextInputAction.next,
                                            decoration: InputDecoration(
                                              labelText: 'Şifre',
                                              suffixIcon: IconButton(
                                                icon: Icon(
                                                  _obscurePassword
                                                      ? Icons.visibility_off
                                                      : Icons.visibility,
                                                  size: 20,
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
                                          const SizedBox(height: 16),
                                          TextFormField(
                                            controller:
                                                _confirmPasswordController,
                                            obscureText:
                                                _obscureConfirmPassword,
                                            textInputAction:
                                                TextInputAction.done,
                                            decoration: InputDecoration(
                                              labelText: 'Şifre (Tekrar)',
                                              suffixIcon: IconButton(
                                                icon: Icon(
                                                  _obscureConfirmPassword
                                                      ? Icons.visibility_off
                                                      : Icons.visibility,
                                                  size: 20,
                                                ),
                                                onPressed: () {
                                                  setState(() {
                                                    _obscureConfirmPassword =
                                                        !_obscureConfirmPassword;
                                                  });
                                                },
                                              ),
                                            ),
                                            validator: (value) {
                                              if (value == null ||
                                                  value.isEmpty) {
                                                return 'Lütfen şifreyi tekrar girin';
                                              }
                                              if (value !=
                                                  _passwordController.text) {
                                                return 'Şifreler eşleşmiyor';
                                              }
                                              return null;
                                            },
                                          ),
                                          const SizedBox(height: 18),
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Checkbox(
                                                value: _hasAgreed,
                                                activeColor:
                                                    const Color(0xFF224A90),
                                                onChanged: (value) {
                                                  setState(() => _hasAgreed =
                                                      value ?? false);
                                                },
                                              ),
                                              const SizedBox(width: 4),
                                              Expanded(
                                                child: _AgreementTextRegister(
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
                                                  bottom: 12.0),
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
                                              onPressed:
                                                  _isLoading || !_hasAgreed
                                                      ? null
                                                      : _signUp,
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFF224A90),
                                                foregroundColor: Colors.white,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 16),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(18),
                                                ),
                                              ),
                                              child: _isLoading
                                                  ? const SizedBox(
                                                      width: 24,
                                                      height: 24,
                                                      child: SpinningFluxLogo(
                                                          size: 24),
                                                    )
                                                  : const Text(
                                                      'Kayıt Ol',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        letterSpacing: 0.9,
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ],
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
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                      child: Text.rich(
                        TextSpan(
                          text: 'Zaten hesabın var mı? ',
                          style: const TextStyle(
                            color: FluxColors.textSecondary,
                            fontSize: 11,
                            letterSpacing: 1.1,
                          ),
                          children: [
                            TextSpan(
                              text: 'Giriş yap',
                              style: const TextStyle(
                                color: Color(0xFF224A90),
                                fontSize: 11,
                                letterSpacing: 1.1,
                                fontWeight: FontWeight.w500,
                                decoration: TextDecoration.underline,
                                decorationColor: Color(0xFF224A90),
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () {
                                  Navigator.of(context).pop();
                                },
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ),
    );
  }
}

class _AgreementTextRegister extends StatelessWidget {
  final VoidCallback onTapTerms;
  final VoidCallback onTapPrivacy;

  const _AgreementTextRegister({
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

class _RegisterLogoHeader extends StatelessWidget {
  const _RegisterLogoHeader();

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
