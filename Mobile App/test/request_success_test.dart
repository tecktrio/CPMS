import 'package:cpms_mobile/core/constants/api_constants.dart';
import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:cpms_mobile/widgets/success_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('Successful POST, multipart POST and PUT each show a tick', (
    tester,
  ) async {
    var fallbackSounds = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemSound.play') fallbackSounds++;
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    final api = ApiClient();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        builder: (context, child) => RequestSuccessOverlay(
          successfulWrites: api.successfulWrites,
          child: child!,
        ),
        home: const Scaffold(body: Text('Original screen')),
      ),
    );

    Future<void> dismissSuccess() async {
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    Future<dynamic> request(Future<dynamic> Function() send, int status) {
      return http.runWithClient(
        send,
        () => MockClient((_) async => http.Response('{}', status)),
      );
    }

    await request(() => api.post('/create'), 201);
    await request(
      () => api.multipartPost('/upload', bytes: [1, 2], filename: 'image.png'),
      201,
    );
    await request(() => api.put('/update'), 204);

    navigator.currentState!.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Next screen')),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await dismissSuccess();
    }
    expect(find.byType(SuccessScreen), findsNothing);
    expect(find.text('Next screen'), findsOneWidget);
    expect(fallbackSounds, 3);

    await request(() => api.post(ApiConstants.signIn), 200);
    await request(() => api.post(ApiConstants.verifyOtp), 200);
    await request(() => api.post(ApiConstants.resendOtp), 200);
    await tester.pumpAndSettle();
    expect(find.byType(SuccessScreen), findsNothing);
    expect(fallbackSounds, 3);

    await request(() => api.get('/read'), 200);
    await request(() => api.patch('/patch'), 200);
    await request(() => api.delete('/delete'), 204);
    await expectLater(
      request(() => api.post('/create'), 400),
      throwsA(isA<ApiException>()),
    );
    await expectLater(
      request(() => api.put('/update'), 500),
      throwsA(isA<ApiException>()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SuccessScreen), findsNothing);
    expect(fallbackSounds, 3);
  });
}
