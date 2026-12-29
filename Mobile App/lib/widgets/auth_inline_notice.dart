import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

class AuthInlineNotice extends StatelessWidget {
  const AuthInlineNotice({super.key, required this.message, this.success = false});
  final String message;
  final bool success;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: success ? const Color(0xFF18362A) : const Color(0xFF392023),
          border: Border.all(color: success ? AppTheme.brandGreenBorder : const Color(0xFF85434A)),
          borderRadius: AppTheme.componentCorners,
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(success ? Icons.check_circle_outline : Icons.error_outline, size: 18, color: success ? AppTheme.brandGreen : const Color(0xFFF6A1A6)),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: TextStyle(fontSize: 13, height: 1.4, color: success ? const Color(0xFFC4ECD1) : const Color(0xFFFFC5CA)))),
        ]),
      ),
    );
  }
}
