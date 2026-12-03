import 'package:cpms_mobile/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Filled and elevated buttons render contrasting content', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Column(
            children: [
              FilledButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save'),
              ),
              FilledButton.tonalIcon(
                onPressed: () {},
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Update production'),
              ),
              ElevatedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Next'),
              ),
            ],
          ),
        ),
      ),
    );

    for (final (label, icon, expectedBackground) in [
      ('Save', Icons.save_outlined, AppTheme.brandGreen),
      ('Update production', Icons.edit_outlined, AppTheme.brandGreenBg),
      ('Next', Icons.arrow_forward, const Color(0xFFE2E8F0)),
    ]) {
      final text = find.text(label);
      final richText = tester.widget<RichText>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      final background = tester
          .widgetList<Material>(
            find.ancestor(of: text, matching: find.byType(Material)),
          )
          .first
          .color!;
      final labelColor = richText.text.style!.color!;
      final iconColor = IconTheme.of(tester.element(find.byIcon(icon))).color!;
      expect(background, expectedBackground);
      expect(_contrast(labelColor, background), greaterThanOrEqualTo(4.5));
      expect(_contrast(iconColor, background), greaterThanOrEqualTo(3));
    }
  });
}

double _contrast(Color foreground, Color background) {
  final front = foreground.computeLuminance();
  final back = background.computeLuminance();
  return front >= back
      ? (front + 0.05) / (back + 0.05)
      : (back + 0.05) / (front + 0.05);
}
