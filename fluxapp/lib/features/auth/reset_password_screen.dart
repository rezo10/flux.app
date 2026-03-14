import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/spinning_flux_logo.dart';
import 'login_screen.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _submitting = false;
  bool _initializing = true;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ensureRecoverySession();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _ensureRecoverySession() async {
    try {
      // If session already exists (mobile deep-link flow), continue.
      if (supabase.auth.currentSession != null) {
        if (mounted) setState(() => _initializing = false);
        return;
      }

      // Web recovery links often come with an auth code.
      if (kIsWeb) {
        final uri = Uri.base;

        String? accessToken = uri.queryParameters['access_token'];
        String? code = uri.queryParameters['code'];
        String? refreshToken = uri.queryParameters['refresh_token'];
        String? tokenHash = uri.queryParameters['token_hash'];
        String? type = uri.queryParameters['type'];
        if (code == null && uri.fragment.isNotEmpty) {
          final frag = uri.fragment.startsWith('/')
              ? uri.fragment.substring(1)
              : uri.fragment;
          final idx = frag.indexOf('?');
          if (idx >= 0 && idx < frag.length - 1) {
            final params = Uri.splitQueryString(frag.substring(idx + 1));
            accessToken ??= params['access_token'];
            code = params['code'];
            refreshToken ??= params['refresh_token'];
            tokenHash ??= params['token_hash'];
            type ??= params['type'];
          } else if (frag.contains('=')) {
            final params = Uri.splitQueryString(frag);
            accessToken ??= params['access_token'];
            code = params['code'];
            refreshToken ??= params['refresh_token'];
            tokenHash ??= params['token_hash'];
            type ??= params['type'];
          }
        }

        if (code != null && code.isNotEmpty) {
          await supabase.auth.exchangeCodeForSession(code);
        } else if (accessToken != null &&
            accessToken.isNotEmpty &&
            refreshToken != null &&
            refreshToken.isNotEmpty) {
          await supabase.auth.setSession(refreshToken);
        } else if (refreshToken != null && refreshToken.isNotEmpty) {
          await supabase.auth.setSession(refreshToken);
        } else if (tokenHash != null &&
            tokenHash.isNotEmpty &&
            (type ?? '').toLowerCase() == 'recovery') {
          await supabase.auth.verifyOTP(
            type: OtpType.recovery,
            tokenHash: tokenHash,
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _initializing = false;
        if (supabase.auth.currentSession == null) {
          _error =
              'Recovery oturumu bulunamadı. E-postadaki en son şifre sıfırlama bağlantısını tekrar aç.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error =
            'Şifre sıfırlama oturumu oluşturulamadı. Lütfen yeni bir reset linki isteyip tekrar dene.';
      });
    }
  }

  Future<void> _saveNewPassword() async {
    if (!_formKey.currentState!.validate()) return;
    if (supabase.auth.currentSession == null) {
      setState(() {
        _error =
            'Auth session missing. Lütfen e-postadaki en güncel şifre sıfırlama bağlantısını tekrar aç.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await supabase.auth.updateUser(
        UserAttributes(password: _passwordController.text.trim()),
      );
      await supabase.auth.signOut();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Şifren başarıyla güncellendi. Yeni şifrenle giriş yapabilirsin.',
          ),
        ),
      );
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FluxColors.background,
      appBar: AppBar(
        title: const Text('Yeni Şifre Belirle'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.3),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Hesabın için yeni bir şifre belirle.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: FluxColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (_initializing) ...[
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: SpinningFluxLogo(size: 24),
                        ),
                      ),
                    ],
                    TextFormField(
                      controller: _passwordController,
                      enabled: !_initializing && !_submitting,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Yeni Şifre',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                            size: 20,
                          ),
                          onPressed: () {
                            setState(() => _obscurePassword = !_obscurePassword);
                          },
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Yeni şifre gerekli';
                        }
                        if (value.length < 6) return 'En az 6 karakter olmalı';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _confirmController,
                      enabled: !_initializing && !_submitting,
                      obscureText: _obscureConfirm,
                      decoration: InputDecoration(
                        labelText: 'Yeni Şifre (Tekrar)',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_off
                                : Icons.visibility,
                            size: 20,
                          ),
                          onPressed: () {
                            setState(() => _obscureConfirm = !_obscureConfirm);
                          },
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Şifre tekrarı gerekli';
                        }
                        if (value != _passwordController.text) {
                          return 'Şifreler eşleşmiyor';
                        }
                        return null;
                      },
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: (_submitting || _initializing)
                          ? null
                          : _saveNewPassword,
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: SpinningFluxLogo(size: 20),
                            )
                          : const Text('Şifreyi Güncelle'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

