import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'spinning_flux_logo.dart';

/// Konuşma çubuğu: Genel/Teknik sohbet, talep yorumları ve feed yorumlarında aynı estetik.
/// [premiumStyle] true: kapsül alan, turkuaz gönder, yorumlar sheet için.
class ChatInputBar extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  final String hintText;
  final bool showAttachButton;
  final bool sending;
  final bool premiumStyle;
  final VoidCallback? onAttachTap;
  /// When true, send button is enabled (e.g. image draft ready to send).
  final bool hasImageDraft;
  /// Optional callback for text changes (used for typing indicator, etc.).
  final ValueChanged<String>? onChanged;
  final int maxMessageLength;
  final int cooldownSeconds;

  const ChatInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    this.hintText = 'Mesaj yazın',
    this.showAttachButton = true,
    this.sending = false,
    this.premiumStyle = false,
    this.onAttachTap,
    this.hasImageDraft = false,
    this.onChanged,
    this.maxMessageLength = 500,
    this.cooldownSeconds = 0,
  });

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar>
    with TickerProviderStateMixin {
  late final AnimationController _sendAnim;
  late final Animation<double> _sendScale;
  late final AnimationController _cooldownAnim;

  Timer? _cooldownTimer;
  int _remainingCooldown = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
    _sendAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      lowerBound: 0.0,
      upperBound: 1.0,
    );
    _sendScale = Tween<double>(begin: 1.0, end: 0.78).animate(
      CurvedAnimation(parent: _sendAnim, curve: Curves.easeInOut),
    );
    _cooldownAnim = AnimationController(vsync: this);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    widget.controller.removeListener(_onTextChanged);
    _sendAnim.dispose();
    _cooldownAnim.dispose();
    super.dispose();
  }

  void _startCooldown() {
    if (widget.cooldownSeconds <= 0) return;
    setState(() {
      _remainingCooldown = widget.cooldownSeconds;
    });

    _cooldownAnim.duration = Duration(seconds: widget.cooldownSeconds);
    _cooldownAnim.reverse(from: 1.0);

    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _remainingCooldown--;
        if (_remainingCooldown <= 0) {
          _remainingCooldown = 0;
          timer.cancel();
        }
      });
    });
  }

  Future<void> _onSendTapped() async {
    if (!_canSend || widget.sending || _remainingCooldown > 0) return;
    // WhatsApp hissi: gönderimi bekletmeden anında tetikle.
    // Bounce animasyonunu arkada non-blocking çalıştırıyoruz.
    _sendAnim.forward(from: 0).then((_) {
      if (mounted) {
        _sendAnim.reverse();
      }
    });
    widget.onSend();
    _startCooldown();
  }

  void _onTextChanged() => setState(() {});

  bool get _hasText => widget.controller.text.trim().isNotEmpty;
  bool get _canSend => _hasText || widget.hasImageDraft;

  // Gönder tuşu rengi: daha parlak, iştah açıcı royal blue
  static const Color _turquoiseSend = FluxColors.chatAccent;

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final usePremium = widget.premiumStyle;

    if (usePremium) {
      return ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20.0, sigmaY: 20.0),
          child: Container(
            color: Colors.transparent,
            padding: EdgeInsets.fromLTRB(10, 8, 10, 10 + bottomPadding),
            child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.showAttachButton) ...[
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.sending ? null : widget.onAttachTap,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: Colors.white.withOpacity(0.08),
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.attach_file_outlined, color: Colors.white70, size: 16),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: TextField(
                controller: widget.controller,
                enabled: !widget.sending,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.newline,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(widget.maxMessageLength),
                ],
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                cursorColor: _turquoiseSend,
                cursorWidth: 2,
                style: const TextStyle(color: FluxColors.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: widget.hintText,
                  hintStyle: const TextStyle(color: Colors.white54, fontSize: 14),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.08),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
                maxLines: 6,
                minLines: 1,
                buildCounter: (
                  BuildContext context, {
                  required int currentLength,
                  required bool isFocused,
                  required int? maxLength,
                }) {
                  return const SizedBox.shrink();
                },
                onChanged: widget.onChanged,
              ),
            ),
            const SizedBox(width: 8),
            ScaleTransition(
              scale: _sendScale,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _onSendTapped,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    child: widget.sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: SpinningFluxLogo(size: 18),
                          )
                        : (_remainingCooldown > 0
                            ? Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    width: 32,
                                    height: 32,
                                    child: AnimatedBuilder(
                                      animation: _cooldownAnim,
                                      builder: (context, _) {
                                        return CircularProgressIndicator(
                                          value: _cooldownAnim.value,
                                          strokeWidth: 2,
                                          color: _turquoiseSend.withOpacity(0.8),
                                          backgroundColor: Colors.white12,
                                        );
                                      },
                                    ),
                                  ),
                                  Text(
                                    '$_remainingCooldown',
                                    style: TextStyle(
                                      color: _turquoiseSend,
                                      fontWeight: FontWeight.w500,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              )
                            : Icon(
                                Icons.send_rounded,
                                color: _canSend ? _turquoiseSend : Colors.white54,
                                size: 18,
                              )),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(10, 4, 10, 6 + bottomPadding),
      color: Colors.transparent,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.showAttachButton) ...[
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.sending ? null : widget.onAttachTap,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: FluxColors.surfaceElevated,
                    border: Border.all(
                      color: FluxColors.textSecondary.withOpacity(0.3),
                      width: 0.6,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.attach_file_outlined,
                    color: FluxColors.textPrimary,
                    size: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: _hasText ? 14 : 6,
                  sigmaY: _hasText ? 14 : 6,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  constraints: const BoxConstraints(minHeight: 28),
                  decoration: BoxDecoration(
                    color: _hasText
                        ? FluxColors.surface.withOpacity(0.92)
                        : FluxColors.surface.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: FluxColors.textSecondary.withOpacity(_hasText ? 0.38 : 0.3),
                      width: 0.8,
                    ),
                  ),
                  padding: const EdgeInsets.only(left: 12, right: 4, top: 2, bottom: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: widget.controller,
                          enabled: !widget.sending,
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.newline,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(widget.maxMessageLength),
                          ],
                          maxLengthEnforcement: MaxLengthEnforcement.enforced,
                          cursorColor: Color.lerp(
                            FluxColors.chatMyBubbleBright,
                            FluxColors.neonCyan,
                            0.35,
                          )!,
                          cursorWidth: 2,
                          style: const TextStyle(color: FluxColors.textPrimary, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: widget.hintText,
                            hintStyle: TextStyle(
                              color: FluxColors.textSecondary.withOpacity(0.85),
                              fontSize: 14,
                            ),
                            filled: true,
                            fillColor: Colors.transparent,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                          maxLines: 6,
                          minLines: 1,
                          buildCounter: (
                            BuildContext context, {
                            required int currentLength,
                            required bool isFocused,
                            required int? maxLength,
                          }) {
                            return const SizedBox.shrink();
                          },
                          onChanged: widget.onChanged,
                        ),
                      ),
                      const SizedBox(width: 6),
                      ScaleTransition(
                        scale: _sendScale,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _onSendTapped,
                            borderRadius: BorderRadius.circular(14),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 30,
                              height: 30,
                              decoration: _canSend && !widget.sending && _remainingCooldown == 0
                                  ? BoxDecoration(
                                      color: _turquoiseSend,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: _turquoiseSend.withOpacity(0.45),
                                          blurRadius: 10,
                                          spreadRadius: 0,
                                        ),
                                      ],
                                    )
                                  : const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.transparent,
                                    ),
                              alignment: Alignment.center,
                              child: widget.sending
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: SpinningFluxLogo(size: 18),
                                    )
                                  : (_remainingCooldown > 0
                                      ? Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            SizedBox(
                                              width: 28,
                                              height: 28,
                                              child: AnimatedBuilder(
                                                animation: _cooldownAnim,
                                                builder: (context, _) {
                                                  return CircularProgressIndicator(
                                                    value: _cooldownAnim.value,
                                                    strokeWidth: 1.5,
                                                    color: FluxColors.chatAccent,
                                                    backgroundColor: Colors.white12,
                                                  );
                                                },
                                              ),
                                            ),
                                            Text(
                                              '$_remainingCooldown',
                                              style: TextStyle(
                                                color: Colors.white.withOpacity(0.9),
                                                fontWeight: FontWeight.w600,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        )
                                      : Icon(
                                          Icons.send_rounded,
                                          color: _canSend
                                              ? Colors.white
                                              : _turquoiseSend.withOpacity(0.55),
                                          size: 17,
                                        )),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
