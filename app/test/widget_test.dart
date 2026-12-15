import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:speakable_ai/main.dart';
import 'package:speakable_ai/services/api_service.dart';
import 'package:speakable_ai/services/share_service.dart';
import 'package:speakable_ai/services/speech_service.dart';

class _FakeSpeechService extends SpeechService {
  final List<String> spoken = [];
  bool stopped = false;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }

  @override
  Future<void> replay(String fallbackText) async {
    spoken.add('REPLAY:$fallbackText');
  }
}

class _FakeShareService extends ShareService {
  String? copied;
  String? whatsAppError;

  @override
  Future<void> copyText(String text) async {
    copied = text;
  }

  @override
  Future<String?> shareToWhatsApp(String text) async => whatsAppError;

  @override
  Future<void> shareToOtherApp(String text) async {}
}

void main() {
  testWidgets('Full 4-screen flow: A,B,C,L,Y, uncertain, no_hand, Space', (
    tester,
  ) async {
    final speech = _FakeSpeechService();
    final share = _FakeShareService()
      ..whatsAppError = 'WhatsApp is not installed. Use Share for another app.';

    await tester.pumpWidget(
      SpeakAbleApp(
        apiService: ApiService(useSimulation: true),
        speechService: speech,
        shareService: share,
        autoInitCamera: false,
      ),
    );

    // 1. Home screen
    expect(find.text('SpeakAble AI'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    // 2. Sign Recognition screen (SIMULATION)
    expect(find.text('Sign Recognition'), findsOneWidget);
    expect(find.textContaining('SIMULATION mode active'), findsOneWidget);

    // Capture 1 -> C (confirmed by model, still requires user confirmation)
    await tester.tap(find.text('Simulate capture (SIMULATION)'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('92% confidence'), findsOneWidget);
    expect(find.text('(No letters confirmed yet)'), findsOneWidget);

    await tester.ensureVisible(find.text('Confirm "C"'));
    await tester.tap(find.text('Confirm "C"'));
    await tester.pumpAndSettle();
    expect(find.text('C'), findsOneWidget);

    // Capture 2 -> A -> joins into "CA"
    await tester.ensureVisible(find.text('Simulate capture (SIMULATION)'));
    await tester.tap(find.text('Simulate capture (SIMULATION)'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Confirm "A"'));
    await tester.tap(find.text('Confirm "A"'));
    await tester.pumpAndSettle();
    expect(find.text('CA'), findsOneWidget);

    // Capture 3 -> uncertain -> clear message & discard without inventing
    await tester.ensureVisible(find.text('Simulate capture (SIMULATION)'));
    await tester.tap(find.text('Simulate capture (SIMULATION)'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Uncertain prediction'), findsOneWidget);
    await tester.ensureVisible(find.text('Discard'));
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('CA'), findsOneWidget);

    // Capture 4 -> B -> joins into "CAB", then Space -> "CAB "
    await tester.ensureVisible(find.text('Simulate capture (SIMULATION)'));
    await tester.tap(find.text('Simulate capture (SIMULATION)'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Confirm "B"'));
    await tester.tap(find.text('Confirm "B"'));
    await tester.pumpAndSettle();
    expect(find.text('CAB'), findsOneWidget);

    await tester.ensureVisible(find.text('Space'));
    await tester.tap(find.text('Space'));
    await tester.pumpAndSettle();
    expect(find.text('CAB '), findsOneWidget);

    // Capture 5 -> no_hand -> clear message & dismiss
    await tester.ensureVisible(find.text('Simulate capture (SIMULATION)'));
    await tester.tap(find.text('Simulate capture (SIMULATION)'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('No hand detected'), findsOneWidget);
    await tester.ensureVisible(find.text('Dismiss'));
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();

    // Capture 6 -> L -> becomes "CAB L"
    await tester.ensureVisible(find.text('Simulate capture (SIMULATION)'));
    await tester.tap(find.text('Simulate capture (SIMULATION)'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Confirm "L"'));
    await tester.tap(find.text('Confirm "L"'));
    await tester.pumpAndSettle();
    expect(find.text('CAB L'), findsOneWidget);

    // 3. Message Composer screen
    await tester.ensureVisible(find.text('Message Composer'));
    await tester.tap(find.text('Message Composer'));
    await tester.pumpAndSettle();
    expect(find.text('Message Composer'), findsOneWidget);

    await tester.ensureVisible(find.text('Ask AI'));
    await tester.tap(find.text('Ask AI'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('AI Suggestion (SIMULATION)'), findsOneWidget);
    expect(find.text('Cab l.'), findsOneWidget);

    await tester.ensureVisible(find.text('Accept'));
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Speak'));
    await tester.tap(find.text('Speak'));
    await tester.pumpAndSettle();
    expect(speech.spoken, contains('Cab l.'));

    await tester.ensureVisible(find.text('WhatsApp'));
    await tester.tap(find.text('WhatsApp'));
    await tester.pumpAndSettle();
    expect(
      find.text('WhatsApp is not installed. Use Share for another app.'),
      findsOneWidget,
    );

    // 4. History screen -> tap message to reuse
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Session History'), findsOneWidget);
    expect(find.text('Cab l.'), findsOneWidget);

    await tester.tap(find.text('Cab l.'));
    await tester.pumpAndSettle();
    expect(find.text('Message Composer'), findsOneWidget);
  });

  test('ApiService follows Salma format and handles errors', () async {
    final mockClient = MockClient((request) async {
      if (request.url.path == '/recognition/predict') {
        return http.Response(
          jsonEncode({
            'modality': 'asl_static_sign',
            'sign': 'Y',
            'confidence': 0.91,
            'status': 'confirmed',
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'suggestion': 'Yes.'}), 200);
    });

    final api = ApiService(useSimulation: false, client: mockClient);
    final pred = await api.predictSign(Uint8List.fromList([1, 2]));
    expect(pred.sign, 'Y');
    expect(pred.confidence, 0.91);
    expect(pred.status, 'confirmed');
    expect(pred.isModelConfirmed, isTrue);

    final ai = await api.processSentence('Y');
    expect(ai.suggestion, 'Yes.');

    // Uncertain and no_hand cases
    final mockNoHand = MockClient((_) async => http.Response(
          jsonEncode({
            'modality': 'asl_static_sign',
            'sign': null,
            'confidence': 0.0,
            'status': 'no_hand',
          }),
          200,
        ));
    final noHand = await ApiService(useSimulation: false, client: mockNoHand)
        .predictSign(Uint8List.fromList([1]));
    expect(noHand.isNoHand, isTrue);
    expect(noHand.sign, isNull);

    // Invalid status throws ApiException
    final mockBadStatus = MockClient((_) async => http.Response(
          jsonEncode({'sign': 'A', 'confidence': 0.9, 'status': 'unknown'}),
          200,
        ));
    await expectLater(
      ApiService(useSimulation: false, client: mockBadStatus)
          .predictSign(Uint8List.fromList([1])),
      throwsA(isA<ApiException>()),
    );

    // Timeout throws ApiException
    final mockTimeout = MockClient((_) async => throw TimeoutException('slow'));
    await expectLater(
      ApiService(useSimulation: false, client: mockTimeout)
          .processSentence('A'),
      throwsA(isA<ApiException>()),
    );
  });
}
