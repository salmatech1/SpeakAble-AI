import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

enum CompanionStatus { offline, connecting, connected, reconnecting }

class CompanionMessage {
  final int id;
  final String text;
  final bool mine;
  bool? delivered; // Null while waiting for the server answer.

  CompanionMessage(this.id, this.text, {required this.mine, this.delivered});
}

// Text link between the Deaf and the hearing person (signaling/signaling.py,
// route /companion). The Chrome extension uses the same route.
class CompanionService {
  final void Function() onChange;
  final void Function(String text)? onReceived;

  CompanionStatus status = CompanionStatus.offline;
  bool peerOnline = false;
  String? error;
  final List<CompanionMessage> messages = [];

  final String _clientId = _random(12);
  Uri? _uri;
  WebSocketChannel? _socket;
  Timer? _retry;
  int _attempt = 0;
  int _nextId = 0;

  CompanionService({required this.onChange, this.onReceived});

  // Without 0/O and 1/I, which are easy to confuse.
  static String _random(int length) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(length, (_) => chars[random.nextInt(chars.length)])
        .join();
  }

  static String newCode() => _random(6);

  // Accepts http(s):// as well as ws(s)://. Returns null if it is not valid.
  static Uri? buildUri(
      String server, String code, String role, String clientId) {
    final base = server
        .trim()
        .replaceFirst(RegExp(r'^http', caseSensitive: false), 'ws')
        .replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse('$base/companion/${Uri.encodeComponent(code)}'
        '?role=$role&id=$clientId');
    final valid = uri != null &&
        (uri.scheme == 'ws' || uri.scheme == 'wss') &&
        uri.host.isNotEmpty;
    return valid ? uri : null;
  }

  void join({
    required String server,
    required String code,
    required String role,
  }) {
    leave();
    messages.clear();
    error = null;
    final clean = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{4,12}$').hasMatch(clean)) {
      error = 'The code must have 4 to 12 letters or numbers.';
    } else {
      _uri = buildUri(server, clean, role, _clientId);
      if (_uri == null) error = 'Invalid server address.';
    }
    if (error != null) {
      onChange();
      return;
    }
    _connect();
  }

  Future<void> _connect() async {
    status = _attempt == 0
        ? CompanionStatus.connecting
        : CompanionStatus.reconnecting;
    onChange();
    final WebSocketChannel socket;
    try {
      socket = WebSocketChannel.connect(_uri!);
    } catch (_) {
      _lost(null);
      return;
    }
    _socket = socket;
    // Events of an old connection are ignored.
    socket.stream.listen(
      (raw) {
        if (identical(socket, _socket)) _onData(raw);
      },
      onError: (_) {},
      onDone: () {
        if (identical(socket, _socket)) _lost(socket);
      },
    );
    try {
      await socket.ready;
    } catch (_) {
      if (identical(socket, _socket)) _lost(socket);
    }
  }

  void _onData(dynamic raw) {
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (data['type']) {
      case 'joined':
        _attempt = 0;
        error = null;
        status = CompanionStatus.connected;
        peerOnline = data['peer'] == true;
      case 'peer':
        peerOnline = data['online'] == true;
      case 'message':
        final text = data['text'].toString();
        messages.add(CompanionMessage(_nextId++, text, mine: false));
        onReceived?.call(text);
      case 'sent':
        for (final message in messages) {
          if (message.mine && message.id == data['id']) {
            message.delivered = data['delivered'] == true;
          }
        }
    }
    onChange();
  }

  void _lost(WebSocketChannel? socket) {
    _socket = null;
    peerOnline = false;
    // No answer came for these messages, so they count as not delivered.
    for (final message in messages) {
      if (message.mine) message.delivered ??= false;
    }
    final code = socket?.closeCode ?? 0;
    if (code >= 4400 && code < 4500) {
      // The server refused: trying again would not help.
      status = CompanionStatus.offline;
      error = switch (code) {
        4409 => 'Someone already has this role in this session. '
            'Choose the other role or another code.',
        4410 => 'This session was opened in another window.',
        _ => 'The server refused this code.',
      };
      _uri = null;
    } else {
      _attempt++;
      status = CompanionStatus.reconnecting;
      error = 'Cannot reach the server. Trying again...';
      _retry = Timer(Duration(seconds: min(_attempt, 8)), _connect);
    }
    onChange();
  }

  // Returns false if there is no connection: the text must then be kept.
  bool send(String text) {
    final clean = text.trim();
    final socket = _socket;
    if (clean.isEmpty ||
        socket == null ||
        status != CompanionStatus.connected) {
      return false;
    }
    final message = CompanionMessage(_nextId++, clean, mine: true);
    messages.add(message);
    socket.sink.add(jsonEncode({'id': message.id, 'text': clean}));
    onChange();
    return true;
  }

  // Stops everything without calling onChange (safe in dispose).
  void leave() {
    _retry?.cancel();
    final socket = _socket;
    _socket = null;
    _uri = null;
    _attempt = 0;
    peerOnline = false;
    status = CompanionStatus.offline;
    socket?.sink.close();
  }
}
