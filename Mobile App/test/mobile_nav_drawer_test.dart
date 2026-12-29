import 'package:cpms_mobile/core/theme/app_theme.dart';
import 'package:cpms_mobile/widgets/cpms_web_nav_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('phone navigation opens a left drawer and selects destination', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int? destination;
    CpmsWebNavActions.onNavigate = (index) => destination = index;
    addTearDown(() => CpmsWebNavActions.onNavigate = null);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: CpmsMobileNavButton(selectedIndex: 2, hasAlerts: true),
          ),
        ),
      ),
    );
    expect(find.text('Account'), findsNothing);
    await tester.tap(find.byTooltip('Open navigation'));
    await tester.pumpAndSettle();
    for (final label in ['Home', 'Notifications', 'Account']) {
      expect(find.text(label), findsOneWidget);
      expect(tester.getTopLeft(find.text(label)).dx, lessThan(140));
    }
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(destination, 1);
    expect(find.text('Account'), findsNothing);
  });
}
