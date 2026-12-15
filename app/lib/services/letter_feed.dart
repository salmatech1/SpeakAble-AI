import '../models/sign_prediction.dart';

// Automatic mode: decides when a letter confirmed by the API is added to the
// message. The API does the stabilization. This class only avoids adding the
// same letter again while the hand stays in place. For a double letter (LL),
// take the hand away from the camera and show the sign again.
class LetterFeed {
  String? _last;

  String? next(SignPrediction prediction) {
    if (prediction.isNoHand) _last = null;
    if (!prediction.isModelConfirmed || prediction.sign == _last) return null;
    return _last = prediction.sign;
  }
}
