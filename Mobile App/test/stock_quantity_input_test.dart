import 'dart:async';

import 'package:cpms_mobile/widgets/cpms_stock_quantity_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('stock buttons show the server quantity while saving', (
    tester,
  ) async {
    final write = Completer<bool>();
    final updates = <double>[];

    Future<void> showQuantity(double quantity) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CpmsStockQuantityInput(
            quantity: quantity,
            itemName: 'Materials',
            onChanged: (value) {
              updates.add(value);
              return write.future;
            },
          ),
        ),
      ),
    );

    await showQuantity(0);
    await tester.tap(find.byTooltip('Decrease stock'));
    expect(updates, isEmpty);
    await tester.tap(find.byTooltip('Increase stock'));
    await tester.pump();
    await tester.tap(find.byTooltip('Increase stock'));
    expect(updates, [1]);
    expect(find.text('0'), findsOneWidget);

    write.complete(true);
    await tester.pump();
    await showQuantity(1);
    expect(find.text('1'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });
}
