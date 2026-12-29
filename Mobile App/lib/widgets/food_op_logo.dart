import 'package:flutter/material.dart';
import 'cpms_web_nav_actions.dart';

/// Replace this PNG to change the platform branding without editing screens.
class FoodOpLogo extends StatelessWidget {
  const FoodOpLogo({super.key, this.pageLabel, this.height = 32});
  final String? pageLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final shellHeaderVisible = context.dependOnInheritedWidgetOfExactType<CpmsNavScope>()?.headerVisible ?? false;
    final inDetailPane = context.dependOnInheritedWidgetOfExactType<CpmsDetailPane>() != null;
    if (shellHeaderVisible || inDetailPane) {
      return pageLabel == null
          ? const SizedBox.shrink()
          : Text(pageLabel!, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600));
    }
    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      heightFactor: 1,
      child: Tooltip(
        message: pageLabel == null ? 'Food Op' : 'Food Op · $pageLabel',
        child: Image.asset(
          'assets/images/foodop/logo.png',
          height: height,
          width: height * 3.125,
          fit: BoxFit.contain,
          alignment: Alignment.centerLeft,
          semanticLabel: 'Food Op',
          errorBuilder: (_, __, ___) => const Text('Food Op', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}
