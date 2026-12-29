import 'package:cpms_mobile/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Search input shared by CPMS workspaces.
class CpmsSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final double height;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final EdgeInsetsGeometry? margin;
  final Color? accentColor;
  final Widget? filter;
  final bool dark;

  const CpmsSearchBar({
    super.key,
    required this.controller,
    this.hintText = 'Search...',
    this.onChanged,
    this.onClear,
    this.height = 46,
    this.focusNode,
    this.autofocus = false,
    this.onSubmitted,
    this.margin,
    this.accentColor,
    this.filter,
    this.dark = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border.all(color: AppTheme.strongBorder),
        borderRadius: AppTheme.componentCorners,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Icon(
              Icons.search,
              color: dark ? Colors.white : accentColor ?? AppTheme.ink,
              size: 20,
            ),
          ),
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                return TextField(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: autofocus,
                  onSubmitted: onSubmitted,
                  onChanged: onChanged,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: dark ? Colors.white : AppTheme.ink,
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: TextStyle(
                      color: dark
                          ? const Color(0xFFCBD0D8)
                          : AppTheme.secondaryInk,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w400,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    fillColor: Colors.transparent,
                    filled: false,
                  ),
                );
              },
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              if (value.text.isEmpty) {
                return const SizedBox(width: 8);
              }
              return IconButton(
                icon: Icon(
                  Icons.clear,
                  color: dark ? Colors.white70 : AppTheme.muted,
                  size: 18,
                ),
                tooltip: 'Clear search',
                splashRadius: 18,
                onPressed: () {
                  controller.clear();
                  if (onClear != null) {
                    onClear!();
                  } else if (onChanged != null) {
                    onChanged!('');
                  }
                },
              );
            },
          ),
          if (filter != null)
            IconTheme.merge(
              data: IconThemeData(
                color: dark ? const Color(0xFFCBD0D8) : AppTheme.ink,
              ),
              child: filter!,
            ),
        ],
      ),
    );
  }
}
