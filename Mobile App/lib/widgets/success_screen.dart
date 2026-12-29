import 'dart:async';

import '../core/theme/app_theme.dart';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_footer.dart';

/// Confirms each successful write over the current screen. The underlying
/// navigator can finish closing forms or opening the next step independently.
class RequestSuccessOverlay extends StatefulWidget {
  const RequestSuccessOverlay({
    super.key,
    required this.successfulWrites,
    required this.child,
  });

  final Stream<void> successfulWrites;
  final Widget child;

  @override
  State<RequestSuccessOverlay> createState() => _RequestSuccessOverlayState();
}

class _RequestSuccessOverlayState extends State<RequestSuccessOverlay> {
  late StreamSubscription<void> _subscription;
  int _received = 0;
  int _dismissed = 0;

  void _listen() {
    _subscription = widget.successfulWrites.listen((_) {
      setState(() => _received++);
    });
  }

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(RequestSuccessOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.successfulWrites != widget.successfulWrites) {
      unawaited(_subscription.cancel());
      _dismissed = _received;
      _listen();
    }
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showingSuccess = _received > _dismissed;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: showingSuccess,
          child: ExcludeSemantics(
            excluding: showingSuccess,
            child: IgnorePointer(ignoring: showingSuccess, child: widget.child),
          ),
        ),
        if (showingSuccess)
          SuccessScreen(
            key: ValueKey(_dismissed),
            title: 'Success',
            message: 'The server confirmed your request.',
            returnLabel: 'Continue',
            onContinue: () => setState(() => _dismissed++),
          ),
      ],
    );
  }
}

class SuccessScreen extends StatefulWidget {
  final String title;
  final String message;
  final String returnLabel;
  final VoidCallback? onContinue;

  const SuccessScreen({
    super.key,
    required this.title,
    required this.message,
    this.returnLabel = 'Return',
    this.onContinue,
  });

  @override
  State<SuccessScreen> createState() => _SuccessScreenState();
}

class _SuccessScreenState extends State<SuccessScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  final AudioPlayer _audioPlayer = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );
    _scale = CurvedAnimation(parent: _controller, curve: Curves.elasticOut);
    _controller.forward();
    _playSuccessSound();
  }

  Future<void> _playSuccessSound() async {
    try {
      unawaited(HapticFeedback.mediumImpact());
      await _audioPlayer.play(AssetSource('sounds/success.wav'));
    } catch (_) {
      // Fallback to system sound if asset audio cannot initialize
      if (mounted) await SystemSound.play(SystemSoundType.click);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF181B20),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Spacer(),
                  ScaleTransition(
                    scale: _scale,
                    child: Container(
                      width: 112,
                      height: 112,
                      decoration: const BoxDecoration(
                        color: AppTheme.workspaceBorder,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 72,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF3F4F6),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppTheme.secondaryInk,
                      height: 1.4,
                    ),
                  ),
                  const Spacer(flex: 2),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryActionGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: AppTheme.componentShape,
                      ),
                      onPressed:
                          widget.onContinue ??
                          () => Navigator.of(context).pop(),
                      child: Text(
                        widget.returnLabel,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                  const AppFooter(topPadding: 16, bottomPadding: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
