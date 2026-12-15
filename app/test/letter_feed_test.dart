import 'package:flutter_test/flutter_test.dart';

import 'package:speakable_ai/models/sign_prediction.dart';
import 'package:speakable_ai/services/letter_feed.dart';

void main() {
  test('A held sign is added once, a repeated sign twice', () {
    final feed = LetterFeed();
    var word = '';
    // '?' = uncertain, '-' = no hand.
    for (final c in 'BB?BAA-LL?L--LLY'.split('')) {
      word += feed.next(SignPrediction(
            modality: 'asl_static_sign',
            sign: c == '?' || c == '-' ? null : c,
            confidence: 0.9,
            status: switch (c) {
              '?' => 'uncertain',
              '-' => 'no_hand',
              _ => 'confirmed',
            },
          )) ??
          '';
    }
    expect(word, 'BALLY');
  });
}
