import 'dart:async';

import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:cpms_mobile/widgets/cpms_loading_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('Loading covers navigation until foreground requests finish', (
    tester,
  ) async {
    final api = ApiClient();
    final saveResponse = Completer<http.Response>();
    final pageResponse = Completer<http.Response>();
    Future<dynamic>? save;
    Future<void>? page;
    var destinationTaps = 0;

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            CpmsLoadingOverlay(loading: api.loading, child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                save = http.runWithClient(
                  () => api.post('/save'),
                  () => MockClient((_) => saveResponse.future),
                );
                page = http.runWithClient(
                  () => api.loadPage('/next', onData: (_) {}),
                  () => MockClient((_) => pageResponse.future),
                );
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      body: TextButton(
                        onPressed: () => destinationTaps++,
                        child: const Text('Continue'),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Open next page'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open next page'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Hold on'), findsOneWidget);
    final nextButton = find.text('Continue');
    await tester.tap(nextButton, warnIfMissed: false);
    expect(destinationTaps, 0);

    saveResponse.complete(http.Response('{}', 200));
    await save;
    await tester.pump();
    expect(find.text('Hold on'), findsOneWidget);

    final failedPage = expectLater(page, throwsA(isA<ApiException>()));
    pageResponse.complete(http.Response('{"message":"Unavailable"}', 500));
    await failedPage;
    await tester.pumpAndSettle();
    expect(find.text('Hold on'), findsNothing);
    await tester.tap(nextButton);
    expect(destinationTaps, 1);

    final backgroundResponse = Completer<http.Response>();
    final refresh = http.runWithClient(
      () => api.runInBackground(() => api.loadPage('/next', onData: (_) {})),
      () => MockClient((_) => backgroundResponse.future),
    );
    await tester.pump();
    expect(find.text('Hold on'), findsNothing);
    backgroundResponse.complete(http.Response('{}', 200));
    await refresh;
  });
}
