import 'package:flutter_test/flutter_test.dart';

import 'package:speakable_ai/main.dart';
import 'package:speakable_ai/services/companion_service.dart';

void main() {
  testWidgets('Companion mode opens from Home with both roles', (tester) async {
    await tester.pumpWidget(const SpeakAbleApp(autoInitCamera: false));
    final button = find.text('Companion mode (Google Meet)');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('I am Deaf'), findsOneWidget);
    expect(find.text('I am hearing'), findsOneWidget);
  });

  test('Session codes and server addresses', () {
    expect(CompanionService.newCode(), matches(r'^[A-Z0-9]{6}$'));
    expect(
      CompanionService.buildUri('https://example.com/', 'ABCD', 'deaf', '1')
          .toString(),
      'wss://example.com/companion/ABCD?role=deaf&id=1',
    );
    expect(CompanionService.buildUri('example', 'ABCD', 'deaf', '1'), isNull);
  });
}
