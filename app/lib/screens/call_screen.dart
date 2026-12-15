import 'dart:convert';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config.dart';
import '../services/api_service.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({super.key});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final _local = RTCVideoRenderer();
  final _remote = RTCVideoRenderer();
  final _room = TextEditingController(text: 'demo');
  final _draft = TextEditingController();
  final _speech = SpeechToText();
  final _api = ApiService(useSimulation: false);
  RTCPeerConnection? _pc;
  RTCDataChannel? _channel;
  MediaStream? _stream;
  WebSocketChannel? _socket;
  String _status = 'Enter the same room name on both devices.';
  String _received = '';
  String? _letter;
  bool _joined = false;
  bool _busy = false;
  bool _deaf = true;
  bool _peerHere = false;
  final _tts = FlutterTts();
  Future<void> _queue = Future.value();

  @override
  void initState() {
    super.initState();
    _local.initialize();
    _remote.initialize();
  }

  @override
  void dispose() {
    _socket?.sink.close();
    _channel?.close();
    _pc?.close();
    _stream?.getTracks().forEach((t) => t.stop());
    _stream?.dispose();
    _local.dispose();
    _remote.dispose();
    _speech.cancel();
    _tts.stop();
    _room.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _say(String status) {
    if (mounted) setState(() => _status = status);
  }

  void _signal(Map<String, dynamic> data) =>
      _socket?.sink.add(jsonEncode(data));

  void _useChannel(RTCDataChannel channel) {
    _channel = channel;
    channel.onMessage = (message) => _receive(message.text);
  }

  void _receive(String text) {
    if (!mounted) return;
    setState(() => _received = text);
    // The hearing person also hears the message.
    if (!_deaf) _tts.speak(text.toLowerCase());
  }

  Future<void> _join() async {
    setState(() => _joined = true);
    try {
      _stream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': {'facingMode': 'user'},
      });
      _local.srcObject = _stream;
      await _createPeer();

      _socket = WebSocketChannel.connect(Uri.parse(
          '${AppConfig.signalUrl}/ws/${Uri.encodeComponent(_room.text.trim())}'));
      await _socket!.ready;
      // Handle messages one at a time: the offer must be applied before ICE.
      _socket!.stream.listen(
        (raw) => _queue = _queue
            .then((_) => _onSignal(raw))
            .catchError((Object e) => _say('Connection error: $e')),
        onError: (_) => _say('Connection lost.'),
        onDone: () {
          _peerHere = false;
          _say('Server closed: room full or server stopped.');
        },
      );
      _say('Waiting for the other person...');
    } catch (_) {
      _say('Could not start. Check camera, microphone and server.');
    }
  }

  // A new connection is needed each time the other person comes back.
  Future<void> _createPeer() async {
    final pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        // Relay used when the two networks cannot reach each other directly.
        // Credentials are given at build time, never written in the code.
        if (const String.fromEnvironment('TURN_USER') != '')
          {
            'urls': [
              'turn:global.relay.metered.ca:80',
              'turn:global.relay.metered.ca:80?transport=tcp', 'turn:global.relay.metered.ca:443', 'turn:global.relay.metered.ca:443?transport=tcp',
              'turns:global.relay.metered.ca:443?transport=tcp',
            ],
            'username': const String.fromEnvironment('TURN_USER'),
            'credential': const String.fromEnvironment('TURN_PASS'),
          },
      ],
    });
    _pc = pc;
    for (final track in _stream!.getTracks()) {
      await pc.addTrack(track, _stream!);
    }
    pc.onTrack = (event) {
      if (event.streams.isEmpty || !mounted) return;
      setState(() => _remote.srcObject = event.streams.first);
      _say('Connected.');
    };
    pc.onIceCandidate =
        (c) => _signal({'type': 'ice', 'candidate': c.toMap()});
    pc.onDataChannel = _useChannel;
    pc.onConnectionState = (state) {
      if (identical(pc, _pc)) {
        _say('Connection: ${state.name.split('State').last}');
      }
    };
  }

  Future<void> _onSignal(dynamic raw) async {
    if (!mounted) return;
    final data = jsonDecode(raw as String) as Map<String, dynamic>;
    final pc = _pc!;
    switch (data['type']) {
      case 'text':
        _receive(data['text'].toString());
      case 'peer-left':
        _peerHere = false;
        _channel = null;
        _remote.srcObject = null;
        _pc = null;
        await pc.close();
        if (!mounted) return;
        await _createPeer();
        _say('The other person left. Waiting...');
      case 'peer-joined':
        _peerHere = true;
        _say('Other person joined. Connecting...');
        _useChannel(
            await pc.createDataChannel('text', RTCDataChannelInit()));
        final offer = await pc.createOffer();
        await pc.setLocalDescription(offer);
        _signal({'type': 'offer', 'sdp': offer.sdp});
      case 'offer':
        _peerHere = true;
        _say('Call received. Connecting...');
        await pc.setRemoteDescription(
            RTCSessionDescription(data['sdp'] as String, 'offer'));
        final answer = await pc.createAnswer();
        await pc.setLocalDescription(answer);
        _signal({'type': 'answer', 'sdp': answer.sdp});
      case 'answer':
        await pc.setRemoteDescription(
            RTCSessionDescription(data['sdp'] as String, 'answer'));
      case 'ice':
        final c = data['candidate'] as Map<String, dynamic>;
        await pc.addCandidate(RTCIceCandidate(c['candidate'] as String?,
            c['sdpMid'] as String?, c['sdpMLineIndex'] as int?));
    }
  }

  // Takes a frame from the call video and asks the AI which letter it is.
  Future<void> _recognize() async {
    setState(() {
      _busy = true;
      _letter = null;
    });
    try {
      final frame = await _stream!.getVideoTracks().first.captureFrame();
      final result = await _api.predictSign(frame.asUint8List(),
          filename: 'sign.png');
      if (result.isModelConfirmed) {
        _letter = result.sign;
        _say('Detected $_letter. Press Add if it is correct.');
      } else {
        _say(result.isNoHand ? 'No hand detected.' : 'Not sure. Try again.');
      }
    } catch (e) {
      _say('Recognition failed: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  void _send() {
    final text = _draft.text.trim();
    if (text.isEmpty) return;
    if (_channel?.state == RTCDataChannelState.RTCDataChannelOpen) {
      _channel!.send(RTCDataChannelMessage(text));
    } else if (_peerHere) {
      // The direct link failed or is not ready: the server passes the text on.
      _signal({'type': 'text', 'text': text});
    } else {
      _say('The other person is not connected yet.');
      return;
    }
    _draft.clear();
  }

  Future<void> _dictate() async {
    if (!await _speech.initialize()) {
      _say('Speech to text is not available. Please type.');
      return;
    }
    await _speech.listen(onResult: (r) => _draft.text = r.recognizedWords);
  }

  Widget _signs(String text) => Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          for (final word in text.toUpperCase().split(' '))
            Wrap(children: [
              for (final char in word.split(''))
                if (RegExp(r'[A-Z]').hasMatch(char))
                  Image.asset('assets/asl/${char.toLowerCase()}.png',
                      height: 64),
            ]),
        ],
      );

  Widget _video(RTCVideoRenderer renderer, String label) => Expanded(
        child: Column(children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: ColoredBox(
                color: const Color(0xFF111827),
                child: RTCVideoView(renderer)),
          ),
          Text(label),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Video call')),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Row(children: [
              _video(_remote, 'Other person'),
              const SizedBox(width: 8),
              _video(_local, 'Me'),
            ]),
            Text(_status, textAlign: TextAlign.center),
            if (!_joined) ...[
              TextField(
                  controller: _room,
                  decoration: const InputDecoration(labelText: 'Room name')),
              const SizedBox(height: 8),
              FilledButton.icon(
                  onPressed: () {
                    _deaf = true;
                    _join();
                  },
                  icon: const Icon(Icons.sign_language),
                  label: const Text('Join as Deaf person')),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                  onPressed: () {
                    _deaf = false;
                    _join();
                  },
                  icon: const Icon(Icons.hearing),
                  label: const Text('Join as hearing person')),
            ] else ...[
              if (_received.isNotEmpty) ...[
                Text(_received,
                    style: const TextStyle(
                        fontSize: 30, fontWeight: FontWeight.w800)),
                if (_deaf) _signs(_received),
              ],
              TextField(
                  controller: _draft,
                  decoration:
                      const InputDecoration(labelText: 'My message')),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (_deaf)
                  FilledButton.icon(
                    onPressed: _busy || _stream == null ? null : _recognize,
                    icon: const Icon(Icons.sign_language),
                    label: const Text('Capture sign')),
                if (_deaf && _letter != null)
                  FilledButton(
                      onPressed: () => setState(() {
                            _draft.text += _letter!;
                            _letter = null;
                          }),
                      child: Text('Add $_letter')),
                if (_deaf)
                  OutlinedButton(
                    onPressed: () => _draft.text += ' ',
                    child: const Text('Space')),
                if (!_deaf)
                  OutlinedButton.icon(
                    onPressed: _dictate,
                    icon: const Icon(Icons.mic),
                    label: const Text('Dictate')),
                FilledButton.icon(
                    onPressed: _send,
                    icon: const Icon(Icons.send),
                    label: const Text('Send')),
              ]),
            ],
          ],
        ),
      );
}
