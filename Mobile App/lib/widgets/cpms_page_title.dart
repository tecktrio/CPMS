import 'package:flutter/material.dart';
import 'food_op_logo.dart';

/// Show branding in the top header and a page label in nested headers.
class CpmsPageTitle extends StatelessWidget {
  const CpmsPageTitle(this.title, {super.key, required this.icon, this.accent});
  final String title;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) => FoodOpLogo(pageLabel: title);
}
