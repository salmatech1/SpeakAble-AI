// Model matching Salma's asl_module/predict.py response format:
// {"modality": "asl_static_sign", "sign": "A", "confidence": 0.92, "status": "confirmed"}
class SignPrediction {
  final String modality;
  final String? sign; // Null when status is "uncertain" or "no_hand".
  final double confidence;
  final String status; // "confirmed", "uncertain", or "no_hand".
  final bool isSimulation;

  const SignPrediction({
    required this.modality,
    required this.sign,
    required this.confidence,
    required this.status,
    this.isSimulation = false,
  });

  bool get isNoHand => status == 'no_hand';
  bool get isUncertain =>
      status == 'uncertain' || (!isNoHand && (sign == null || sign!.trim().isEmpty));
  bool get isModelConfirmed =>
      status == 'confirmed' && sign != null && sign!.trim().isNotEmpty;

  factory SignPrediction.fromJson(
    Map<String, dynamic> json, {
    bool isSimulation = false,
  }) {
    final rawStatus = json['status']?.toString();
    if (rawStatus != 'confirmed' &&
        rawStatus != 'uncertain' &&
        rawStatus != 'no_hand') {
      throw const FormatException('Invalid prediction status.');
    }

    final rawSign = json['sign'];
    final rawConfidence = json['confidence'];

    return SignPrediction(
      modality: (json['modality'] ?? 'asl_static_sign').toString(),
      sign: rawSign?.toString(),
      confidence: rawConfidence is num ? rawConfidence.toDouble() : 0.0,
      status: rawStatus!,
      isSimulation: isSimulation,
    );
  }
}
