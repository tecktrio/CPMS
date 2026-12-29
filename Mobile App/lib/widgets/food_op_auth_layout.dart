import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../core/theme/app_theme.dart';
import 'app_footer.dart';

/// One responsive layout for the two account forms.
class FoodOpAuthLayout extends StatelessWidget {
  const FoodOpAuthLayout({super.key, required this.child, this.desktopMessages = const []});
  final Widget child;
  final List<String> desktopMessages;
  static const double splitWidth = 960;

  static bool usesDocumentArtwork(BuildContext context) => kIsWeb && MediaQuery.sizeOf(context).width < splitWidth;

  static Color scaffoldBackground(BuildContext context) => usesDocumentArtwork(context) ? Colors.transparent : AppTheme.workspaceCanvas;

  static double inputFontSize(BuildContext context) => MediaQuery.sizeOf(context).width < splitWidth ? 16 : 14;

  Widget _formPanel(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(0, constraints.maxHeight - 56)),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: child,
        )),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    const artwork = RepaintBoundary(
      child: ColoredBox(
        color: Color(0xFF102F21),
        child: Image(image: AssetImage('assets/images/foodop/auth-emerald.jpg'), fit: BoxFit.cover, filterQuality: FilterQuality.low, excludeFromSemantics: true, gaplessPlayback: true),
      ),
    );
    if (constraints.maxWidth >= splitWidth) {
      return Row(children: [
        const _AuthFooterSuppression(),
        Expanded(flex: 58, child: Stack(fit: StackFit.expand, children: [
          artwork,
          if (desktopMessages.isNotEmpty) ...[
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xB30A1911)]))),
            Positioned(left: 44, right: 44, bottom: 44, child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(child: _RotatingAuthMessage(messages: desktopMessages)),
              ],
            )),
          ],
        ])),
        Expanded(flex: 42, child: ColoredBox(color: AppTheme.workspaceCanvas, child: SafeArea(child: _formPanel(context)))),
      ]);
    }
    return Stack(fit: StackFit.expand, children: [
      if (!usesDocumentArtwork(context)) ...[
        artwork,
        const ColoredBox(color: Color(0xB8101716)),
      ],
      SafeArea(child: _formPanel(context)),
      const Positioned(top: 0, left: 0, child: _AuthFooterSuppression()),
    ]);
  });
}

class _AuthFooterSuppression extends StatefulWidget {
  const _AuthFooterSuppression();
  @override
  State<_AuthFooterSuppression> createState() => _AuthFooterSuppressionState();
}

class _AuthFooterSuppressionState extends State<_AuthFooterSuppression> {
  @override
  Widget build(BuildContext context) {
    final active = ModalRoute.of(context)?.isCurrent ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppCreditPlacement.setInlineVisible(this, active);
    });
    return const SizedBox.shrink();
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
