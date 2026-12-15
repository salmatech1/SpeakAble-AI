import 'package:flutter/foundation.dart';

// The only place where server addresses are written.
// To change them without editing code, add for example:
//   flutter run -d chrome --dart-define=API_URL=https://example.com
// They can also be changed inside the app.
class AppConfig {
  // Salma's recognition API (temporary ngrok address).
  static String apiUrl = const String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://reprimand-same-domestic.ngrok-free.dev',
  );

  // Server in the signaling folder (video call and companion mode).
  static String signalUrl = _defaultSignalUrl();

  static String _defaultSignalUrl() {
    const custom = String.fromEnvironment('SIGNAL_URL');
    if (custom != '') return custom;
    // With "flutter run" the server is on port 8000. Otherwise the server also
    // serves the app ("flutter build web"), so both share the same address.
    if (kDebugMode || !Uri.base.hasAuthority || Uri.base.port == 8081) {
      return 'ws://127.0.0.1:8000';
    }
    final scheme = Uri.base.scheme == 'https' ? 'wss' : 'ws';
    return '$scheme://${Uri.base.authority}';
  }
}
