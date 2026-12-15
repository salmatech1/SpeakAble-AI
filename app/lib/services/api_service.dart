import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/sign_prediction.dart';

// User-friendly error thrown by ApiService.
class ApiException implements Exception {
  final String message;

  const ApiException(this.message);

  @override
  String toString() => message;
}

// Response from POST /agent/process.
class AgentSuggestion {
  final String suggestion;
  final bool isSimulation;

  const AgentSuggestion({
    required this.suggestion,
    this.isSimulation = false,
  });
}

// Centralizes all backend API calls (configurable URL + SIMULATION fallback).
class ApiService {
  // Field name for the photo upload (confirm exact name with teammate).
  static const String photoFieldName = 'file';

  String baseUrl;
  bool useSimulation;
  final http.Client _client;
  int _simIndex = 0;

  ApiService({
    String? baseUrl,
    this.useSimulation = true,
    http.Client? client,
  })  : baseUrl = _normalizeUrl(baseUrl ?? AppConfig.apiUrl),
        _client = client ?? http.Client();

  static String _normalizeUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  void updateConfig({required String newBaseUrl, required bool simulation}) {
    baseUrl = _normalizeUrl(newBaseUrl);
    AppConfig.apiUrl = baseUrl; // Also used by the video call.
    useSimulation = simulation;
  }

  // 1. POST /recognition/predict
  Future<SignPrediction> predictSign(
    Uint8List imageBytes, {
    String filename = 'sign.jpg',
  }) async {
    if (useSimulation) {
      await Future.delayed(const Duration(milliseconds: 450));
      return _simulatePrediction();
    }

    final uri = Uri.tryParse('$baseUrl/recognition/predict');
    if (uri == null || !uri.hasScheme) {
      throw const ApiException('Invalid API server address.');
    }

    try {
      final request = http.MultipartRequest('POST', uri)..headers['ngrok-skip-browser-warning'] = 'true'
        ..files.add(
          http.MultipartFile.fromBytes(
            photoFieldName,
            imageBytes,
            filename: filename,
          ),
        );

      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 12));
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          'Server error (${response.statusCode}). Please try again.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException('Invalid response from recognition server.');
      }
      return SignPrediction.fromJson(decoded);
    } on TimeoutException {
      throw const ApiException(
        'Server took too long to respond. Please try again.',
      );
    } on FormatException {
      throw const ApiException('Invalid response from recognition server.');
    } on http.ClientException catch (e) {
      throw ApiException(_friendlyNetworkMessage(e.message));
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(_friendlyNetworkMessage(e.toString()));
    }
  }

  // 2. POST /agent/process
  Future<AgentSuggestion> processSentence(String rawText) async {
    final cleaned = rawText.trim();
    if (cleaned.isEmpty) {
      throw const ApiException('Write or sign a message first.');
    }

    if (useSimulation) {
      await Future.delayed(const Duration(milliseconds: 400));
      return AgentSuggestion(
        suggestion: _simulateSentence(cleaned),
        isSimulation: true,
      );
    }

    final uri = Uri.tryParse('$baseUrl/agent/process');
    if (uri == null || !uri.hasScheme) {
      throw const ApiException('Invalid API server address.');
    }

    try {
      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'ngrok-skip-browser-warning': 'true',
            },
            body: jsonEncode({'text': cleaned}),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          'AI agent error (${response.statusCode}). Please try again.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException('Invalid response from AI agent.');
      }

      final suggestion = (decoded['suggestion'] ??
              decoded['sentence'] ??
              decoded['text'] ??
              decoded['result'])
          ?.toString()
          .trim();

      if (suggestion == null || suggestion.isEmpty) {
        throw const ApiException('AI agent returned an empty suggestion.');
      }
      return AgentSuggestion(suggestion: suggestion);
    } on TimeoutException {
      throw const ApiException(
        'AI agent took too long to respond. Please try again.',
      );
    } on FormatException {
      throw const ApiException('Invalid response from AI agent.');
    } on http.ClientException catch (e) {
      throw ApiException(_friendlyNetworkMessage(e.message));
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(_friendlyNetworkMessage(e.toString()));
    }
  }

  SignPrediction _simulatePrediction() {
    // Matches Salma's format and V1 letters (A, B, C, L, Y) plus uncertain and no_hand.
    const samples = [
      {'modality': 'asl_static_sign', 'sign': 'C', 'confidence': 0.92, 'status': 'confirmed'},
      {'modality': 'asl_static_sign', 'sign': 'A', 'confidence': 0.89, 'status': 'confirmed'},
      {'modality': 'asl_static_sign', 'sign': null, 'confidence': 0.41, 'status': 'uncertain'},
      {'modality': 'asl_static_sign', 'sign': 'B', 'confidence': 0.91, 'status': 'confirmed'},
      {'modality': 'asl_static_sign', 'sign': null, 'confidence': 0.0, 'status': 'no_hand'},
      {'modality': 'asl_static_sign', 'sign': 'L', 'confidence': 0.87, 'status': 'confirmed'},
      {'modality': 'asl_static_sign', 'sign': 'Y', 'confidence': 0.90, 'status': 'confirmed'},
    ];
    final sample = samples[_simIndex % samples.length];
    _simIndex += 1;

    return SignPrediction.fromJson(sample, isSimulation: true);
  }

  String _simulateSentence(String input) {
    final normalized = input.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) return '';
    final lower = normalized.toLowerCase();
    final capitalized = '${lower[0].toUpperCase()}${lower.substring(1)}';
    if (capitalized.endsWith('.') ||
        capitalized.endsWith('!') ||
        capitalized.endsWith('?')) {
      return capitalized;
    }
    return '$capitalized.';
  }

  String _friendlyNetworkMessage(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('offline')) {
      return 'No internet connection. Check your network or use Simulation.';
    }
    return 'Server unreachable ($baseUrl). Check the API address or use Simulation.';
  }
}
