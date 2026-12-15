import 'package:flutter_tts/flutter_tts.dart';

// Handles text-to-speech playback (speak, stop, replay).
class SpeechService {
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  String _lastSpoken = '';

  String get lastSpoken => _lastSpoken;

  Future<void> _ensureReady() async {
    if (_initialized) return;
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.48);
    await _tts.setPitch(1.0);
    _initialized = true;
  }

  Future<void> speak(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    await _ensureReady();
    _lastSpoken = clean;
    await _tts.stop();
    await _tts.speak(clean);
  }

  Future<void> stop() async {
    await _tts.stop();
  }

  Future<void> replay(String fallbackText) async {
    final target = _lastSpoken.isNotEmpty ? _lastSpoken : fallbackText.trim();
    if (target.isEmpty) return;
    await speak(target);
  }
}
