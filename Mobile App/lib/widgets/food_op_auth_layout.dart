import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import 'app_footer.dart';

/// One responsive layout for the two account forms.
class FoodOpAuthLayout extends StatelessWidget {
  const FoodOpAuthLayout({super.key, required this.child, this.desktopMessages = const []});
  final Widget child;
  final List<String> desktopMessages;
  static const double splitWidth = 960;

  Widget _formPanel(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(0, constraints.maxHeight - 56)),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: child)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    const artwork = RepaintBoundary(child: CustomPaint(painter: _EmeraldTexture(), child: SizedBox.expand()));
    if (constraints.maxWidth >= splitWidth) {
      return Row(children: [
        Expanded(flex: 58, child: Stack(fit: StackFit.expand, children: [
          artwork,
          if (desktopMessages.isNotEmpty) ...[
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xB30A1911)]))),
            Positioned(left: 44, right: 44, bottom: 44, child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const _InlineAuthCredit(),
                const SizedBox(height: 10),
                _RotatingAuthMessage(messages: desktopMessages),
              ],
            )),
          ],
        ])),
        Expanded(flex: 42, child: ColoredBox(color: AppTheme.workspaceCanvas, child: SafeArea(child: _formPanel(context)))),
      ]);
    }
    return Stack(fit: StackFit.expand, children: [
      artwork,
      const ColoredBox(color: Color(0xB8101716)),
      SafeArea(child: _formPanel(context)),
    ]);
  });
}

class _InlineAuthCredit extends StatefulWidget {
  const _InlineAuthCredit();
  @override
  State<_InlineAuthCredit> createState() => _InlineAuthCreditState();
}

class _InlineAuthCreditState extends State<_InlineAuthCredit> {
  @override
  Widget build(BuildContext context) {
    final active = ModalRoute.of(context)?.isCurrent ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppCreditPlacement.setInlineVisible(this, active);
    });
    return const Text(AppCreditPlacement.text,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: Color(0xFFD0DED3)));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) => AppCreditPlacement.setInlineVisible(this, false));
    super.dispose();
  }
}

class _RotatingAuthMessage extends StatefulWidget {
  const _RotatingAuthMessage({required this.messages});
  final List<String> messages;
  @override
  State<_RotatingAuthMessage> createState() => _RotatingAuthMessageState();
}

class _RotatingAuthMessageState extends State<_RotatingAuthMessage> {
  int _index = 0;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (!MediaQuery.disableAnimationsOf(context) && widget.messages.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (mounted) setState(() => _index = (_index + 1) % widget.messages.length);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final fontSize = (constraints.maxWidth * .055).clamp(22.0, 32.0);
    final message = widget.messages[_index % widget.messages.length];
    final style = TextStyle(fontSize: fontSize, height: 1.24, letterSpacing: -0.3, fontWeight: FontWeight.w400, color: const Color(0xFFF2F7F3));
    var reservedHeight = 0.0;
    for (final phrase in widget.messages) {
      final painter = TextPainter(text: TextSpan(text: phrase, style: style), textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context))..layout(maxWidth: constraints.maxWidth);
      reservedHeight = math.max(reservedHeight, painter.height);
      painter.dispose();
    }
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: reservedHeight + 2,
      child: AnimatedSwitcher(
        duration: reducedMotion ? Duration.zero : const Duration(milliseconds: 800),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation.drive(CurveTween(curve: const Interval(0.5, 1, curve: Curves.easeInOut))),
          child: child,
        ),
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, if (current != null) current]),
        child: Text(message, key: ValueKey(message), style: style),
      ),
    );
  });
}

/// A resolution-independent abstract emerald background. The fine contour lines
/// and seeded grain render like a textured image at every display size.
class _EmeraldTexture extends CustomPainter {
  const _EmeraldTexture();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..shader = const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFF102F21), Color(0xFF0A2018), Color(0xFF07140F)],
    ).createShader(rect));
    canvas.drawRect(rect, Paint()..shader = const RadialGradient(
      center: Alignment(-0.65, -0.55), radius: 1.15,
      colors: [Color(0xFF287443), Color(0x22164C2E), Color(0x00071910)],
      stops: [0, .55, 1],
    ).createShader(rect));
    canvas.drawRect(rect, Paint()..shader = const RadialGradient(
      center: Alignment(0.9, 0.7), radius: .95,
      colors: [Color(0xFF124B2C), Color(0x00124B2C)],
    ).createShader(rect));
    final ribbon = Path()
      ..moveTo(-w * .4, h * .78)
      ..cubicTo(w * .12, h * .98, w * .23, h * .08, w * 1.25, h * .18)
      ..lineTo(w * 1.25, h * .44)
      ..cubicTo(w * .42, h * .21, w * .32, h * 1.12, -w * .4, h * 1.02)
      ..close();
    canvas.drawPath(ribbon, Paint()..shader = LinearGradient(
      begin: Alignment.topRight, end: Alignment.bottomLeft,
      colors: [const Color(0xFF287745).withValues(alpha: .38), const Color(0xFF113E28).withValues(alpha: .05)],
    ).createShader(rect));
    final lines = Paint()..style = PaintingStyle.stroke..strokeWidth = .7;
    for (var i = 0; i < 82; i++) {
      final t = i / 81;
      final y = h * (-.27 + 1.58 * t);
      final path = Path()..moveTo(-w * .15, y)
        ..cubicTo(w * .26, y + h * .28, w * .42, y - h * .47, w * 1.17, y - h * .37);
      lines.color = Color.lerp(const Color(0xFFBADBC3), const Color(0xFF357D4B), t)!.withValues(alpha: .045 + .045 * math.sin(t * math.pi));
      canvas.drawPath(path, lines);
    }
    final rng = math.Random(71);
    final light = <Offset>[], dark = <Offset>[];
    for (var i = 0; i < 11000; i++) {
      final point = Offset(rng.nextDouble() * w, rng.nextDouble() * h);
      (i.isEven ? light : dark).add(point);
    }
    canvas.drawPoints(ui.PointMode.points, light, Paint()..color = const Color(0x16C6F0D0)..strokeWidth = 1);
    canvas.drawPoints(ui.PointMode.points, dark, Paint()..color = const Color(0x19020A05)..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant _EmeraldTexture oldDelegate) => false;
}
