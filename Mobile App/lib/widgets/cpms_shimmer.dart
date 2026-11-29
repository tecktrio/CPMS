import 'package:flutter/material.dart';

/// Animated shimmer effect wrapper for skeleton placeholders.
class CpmsShimmer extends StatefulWidget {
  const CpmsShimmer({
    super.key,
    required this.child,
    this.baseColor = const Color(0xFFE2E8F0),
    this.highlightColor = const Color(0xFFF8FAFC),
    this.duration = const Duration(milliseconds: 1400),
  });

  final Widget child;
  final Color baseColor;
  final Color highlightColor;
  final Duration duration;

  @override
  State<CpmsShimmer> createState() => _CpmsShimmerState();
}

class _CpmsShimmerState extends State<CpmsShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final slide = _controller.value * 2 - 1;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(-1.0 + slide, -0.3),
              end: Alignment(1.0 + slide, 0.3),
              colors: [
                widget.baseColor,
                widget.highlightColor,
                widget.baseColor,
              ],
              stops: const [0.1, 0.5, 0.9],
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

/// Basic rounded skeleton block for use inside [CpmsShimmer].
class CpmsShimmerBox extends StatelessWidget {
  const CpmsShimmerBox({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.borderRadius = 8,
  });

  final double width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Shimmering skeleton for list screens and split-view sidebars.
class CpmsShimmerList extends StatelessWidget {
  const CpmsShimmerList({
    super.key,
    this.itemCount = 7,
    this.showLeading = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  final int itemCount;
  final bool showLeading;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return CpmsShimmer(
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        padding: padding,
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                if (showLeading) ...[
                  const CpmsShimmerBox(
                    width: 40,
                    height: 40,
                    borderRadius: 20,
                  ),
                  const SizedBox(width: 12),
                ],
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CpmsShimmerBox(width: 180, height: 14, borderRadius: 6),
                      SizedBox(height: 8),
                      CpmsShimmerBox(width: 120, height: 11, borderRadius: 6),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const CpmsShimmerBox(width: 56, height: 22, borderRadius: 8),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Shimmering skeleton for detail pages.
class CpmsShimmerDetail extends StatelessWidget {
  const CpmsShimmerDetail({super.key});

  @override
  Widget build(BuildContext context) {
    return CpmsShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 520;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const CpmsShimmerBox(height: 120, borderRadius: 14),
                    const SizedBox(height: 16),
                    if (narrow) ...[
                      const CpmsShimmerBox(height: 72, borderRadius: 12),
                      const SizedBox(height: 12),
                      const CpmsShimmerBox(height: 72, borderRadius: 12),
                    ] else
                      const Row(
                        children: [
                          Expanded(
                            child: CpmsShimmerBox(height: 84, borderRadius: 12),
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: CpmsShimmerBox(height: 84, borderRadius: 12),
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: CpmsShimmerBox(height: 84, borderRadius: 12),
                          ),
                        ],
                      ),
                    const SizedBox(height: 16),
                    const CpmsShimmerBox(height: 180, borderRadius: 14),
                    const SizedBox(height: 16),
                    const CpmsShimmerBox(height: 140, borderRadius: 14),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Shimmering skeleton for dashboard / card grids.
class CpmsShimmerDashboard extends StatelessWidget {
  const CpmsShimmerDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return CpmsShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: const [
          CpmsShimmerBox(height: 96, borderRadius: 16),
          SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: CpmsShimmerBox(height: 88, borderRadius: 14)),
              SizedBox(width: 12),
              Expanded(child: CpmsShimmerBox(height: 88, borderRadius: 14)),
            ],
          ),
          SizedBox(height: 16),
          CpmsShimmerBox(height: 150, borderRadius: 14),
          SizedBox(height: 12),
          CpmsShimmerBox(height: 150, borderRadius: 14),
        ],
      ),
    );
  }
}

