import 'package:cpms_mobile/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// A local placeholder. Its animation repaints only the masked area.
class CpmsSkeleton extends StatefulWidget {
  const CpmsSkeleton({
    super.key,
    this.width,
    this.height = 14,
    this.label = 'Loading',
    this.child,
  });

  final double? width;
  final double height;
  final String label;
  final Widget? child;

  static ImageFrameBuilder imageFrame(double size) =>
      (_, child, frame, synchronous) => synchronous || frame != null
      ? child
      : CpmsSkeleton(width: size, height: size, label: 'Loading image');

  @override
  State<CpmsSkeleton> createState() => _CpmsSkeletonState();
}

class _CpmsSkeletonState extends State<CpmsSkeleton>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    excludeSemantics: true,
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: _animation,
        child:
            widget.child ??
            SizedBox(
              width: widget.width ?? double.infinity,
              height: widget.height,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFF20242B),
                  borderRadius: BorderRadius.all(Radius.circular(AppTheme.componentRadius)),
                ),
              ),
            ),
        builder: (_, child) => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) {
            final x = _animation.value * 4 - 2;
            return LinearGradient(
              begin: Alignment(x - 1, 0),
              end: Alignment(x + 1, 0),
              colors: const [
                Color(0xFF343A44),
                Color(0xFF20242B),
                Color(0xFF343A44),
              ],
            ).createShader(bounds);
          },
          child: child,
        ),
      ),
    ),
  );
}

/// Represents only the rows belonging to a pending collection.
class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key, this.count = 3});
  final int count;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => Align(
      alignment: Alignment.topLeft,
      heightFactor: 1,
      child: CpmsSkeleton(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count && (i + 1) * 60 <= bounds.maxHeight; i++)
              const SizedBox(
                height: 60,
                child: Row(
                  children: [
                    CircleAvatar(radius: 18, backgroundColor: Color(0xFF20242B)),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FractionallySizedBox(widthFactor: .65, child: _Bar()),
                          SizedBox(height: 8),
                          FractionallySizedBox(widthFactor: .4, child: _Bar()),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (bounds.maxHeight < 60) const _Bar(),
          ],
        ),
      ),
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar();
  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 12,
    width: double.infinity,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Color(0xFF20242B),
        borderRadius: BorderRadius.all(Radius.circular(AppTheme.componentRadius)),
      ),
    ),
  );
}
