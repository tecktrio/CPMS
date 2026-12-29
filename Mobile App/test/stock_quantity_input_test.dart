import 'dart:async';

import 'package:cpms_mobile/widgets/cpms_stock_quantity_input.dart';
import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('successful write notification can be suppressed per request', () async {
    final api = ApiClient();
    var count = 0;
    final sub = api.successfulWrites.listen((_) => count++);
    final mock = MockClient((request) async => http.Response('{"data":{}}', 200));
    await http.runWithClient(() async {
      await api.put('/simulated-stock', body: {'quantity': 2}, reportSuccess: false);
      await Future<void>.delayed(Duration.zero);
      expect(count, 0);
      await api.put('/simulated-ordinary-save', body: {'name': 'test'});
      await Future<void>.delayed(Duration.zero);
      expect(count, 1);
    }, () => mock);
    await sub.cancel();
  });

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
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.add), findsNothing);
    expect(find.byIcon(Icons.remove), findsOneWidget);
    await tester.tap(find.byTooltip('Increase stock'));
    await tester.tap(find.byTooltip('Decrease stock'));
    expect(updates, [1]);
    expect(find.text('0'), findsOneWidget);

    write.complete(true);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.add), findsOneWidget);
    await showQuantity(1);
    expect(find.text('1'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });
}
