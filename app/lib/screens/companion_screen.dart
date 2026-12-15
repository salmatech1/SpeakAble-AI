import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../config.dart';
import '../models/sign_prediction.dart';
import '../services/api_service.dart';
import '../services/companion_service.dart';
import '../services/letter_feed.dart';
import '../services/speech_service.dart';
import '../widgets/accessible_button.dart';
import '../widgets/simulation_banner.dart';

// Companion mode: a text link used next to Google Meet. Both people join the
// same code, one as Deaf and one as hearing. No video is sent to the other
// person: only the text they choose to send.
class CompanionScreen extends StatefulWidget {
  final ApiService apiService;
  final SpeechService speechService;

  const CompanionScreen({
    super.key,
    required this.apiService,
    required this.speechService,
  });

  @override
  State<CompanionScreen> createState() => _CompanionScreenState();
}

class _CompanionScreenState extends State<CompanionScreen> {
  final _code = TextEditingController(text: CompanionService.newCode());
  final _server = TextEditingController(text: AppConfig.signalUrl);
  final _draft = TextEditingController();
  final _speech = SpeechToText();
  late final CompanionService _link;

  bool _joined = false;
  bool _deaf = true;
  bool _readAloud = true;
  bool _listening = false;
  String? _notice;

  CameraController? _camera;
  bool _cameraBusy = false;
  bool _recognizing = false;
  bool _auto = false;
  bool _autoRunning = false;
  String? _letter;

  @override
  void initState() {
    super.initState();
    _link = CompanionService(
      onChange: () {
        if (mounted) setState(() {});
      },
      onReceived: (text) {
        // The hearing person also hears the message.
        if (!_deaf && _readAloud) _speak(text);
      },
    );
  }

  @override
  void dispose() {
    _link.leave();
    _camera?.dispose();
    _speech.cancel();
    _stopVoice();
    _code.dispose();
    _server.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _say(String? notice) {
    if (mounted) setState(() => _notice = notice);
  }

  Future<void> _speak(String text) async {
    try {
      // Lower case, so that "CAB" is read as a word and not spelled.
      await widget.speechService.speak(text.toLowerCase());
    } catch (_) {
      _say('Text-to-speech is not available on this device.');
    }
  }

  Future<void> _stopVoice() async {
    try {
      await widget.speechService.stop();
    } catch (_) {}
  }

  void _join({required bool deaf}) {
    AppConfig.signalUrl = _server.text.trim();
    _link.join(
      server: _server.text,
      code: _code.text,
      role: deaf ? 'deaf' : 'hearing',
    );
    if (_link.error != null) return; // Wrong code or address, shown on screen.
    setState(() {
      _deaf = deaf;
      _joined = true;
      _notice = null;
    });
  }

  Future<void> _leave() async {
    _link.leave();
    _speech.cancel();
    _stopVoice();
    setState(() {
      _joined = false;
      _listening = false;
      _auto = false;
      _letter = null;
      _notice = null;
    });
    await _cameraOff();
  }

  // --- Deaf person: camera and letters ---

  Future<void> _cameraOn() async {
    setState(() {
      _cameraBusy = true;
      _notice = null;
    });
    CameraController? controller;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _say('No camera found. You can still type your message.');
        return;
      }
      controller = CameraController(
        cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => cameras.first,
        ),
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted || !_joined) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
    } catch (_) {
      await controller?.dispose();
      _say('The camera did not start. Allow camera access and check that no '
          'other application is using it. You can still type your message.');
    } finally {
      if (mounted) setState(() => _cameraBusy = false);
    }
  }

  Future<void> _cameraOff() async {
    final old = _camera;
    if (old == null) return;
    setState(() {
      _camera = null;
      _auto = false;
    });
    await old.dispose();
  }

  Future<SignPrediction> _predict() async {
    final camera = _camera;
    final bytes = camera == null
        ? Uint8List.fromList([0]) // Simulation without a camera.
        : await (await camera.takePicture()).readAsBytes();
    return widget.apiService.predictSign(bytes);
  }

  // Automatic mode: photos are sent one after the other until it is turned off.
  Future<void> _setAuto(bool on) async {
    setState(() {
      _auto = on;
      _letter = null;
      _notice = null;
    });
    if (!on || _autoRunning) return;
    _autoRunning = true;
    final feed = LetterFeed();
    bool active() =>
        mounted && _auto && _camera != null && !widget.apiService.useSimulation;
    try {
      while (active()) {
        final result = await _predict();
        if (!active()) break;
        final letter = feed.next(result);
        if (letter != null) _setDraft(_draft.text + letter);
        _say(result.isModelConfirmed
            ? 'Seen: ${result.sign}'
            : (result.isNoHand ? 'Show your hand.' : 'Hold the sign still...'));
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
    } on ApiException catch (e) {
      if (active()) _say('Automatic letters stopped. ${e.message}');
    } catch (_) {
      if (active()) _say('Automatic letters stopped. The photo failed.');
    } finally {
      _autoRunning = false;
      if (mounted) setState(() => _auto = false);
    }
  }

  // One photo is sent to the recognition API when the button is pressed.
  Future<void> _capture() async {
    setState(() {
      _recognizing = true;
      _letter = null;
      _notice = null;
    });
    try {
      final result = await _predict();
      if (result.isModelConfirmed) {
        _letter = result.sign;
        _say(result.isSimulation
            ? 'SIMULATION result, not from the camera.'
            : 'Detected with ${(result.confidence * 100).round()}% confidence. '
                'Add it if it is correct.');
      } else {
        _say(result.isNoHand
            ? 'No hand detected. Show one hand in good light.'
            : 'The model is not sure. Please try again.');
      }
    } on ApiException catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Could not take the photo. Please try again.');
    } finally {
      if (mounted) setState(() => _recognizing = false);
    }
  }

  void _setDraft(String text) {
    _draft.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  // --- Hearing person: dictation ---

  Future<void> _dictate() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    try {
      final ready = await _speech.initialize(
        onStatus: (status) {
          if (mounted && (status == 'done' || status == 'notListening')) {
            setState(() => _listening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _listening = false);
          _say('I could not hear that. Try again or type.');
        },
      );
      if (!mounted) return;
      if (!ready) {
        _say('Speech to text is not available here. Please type.');
        return;
      }
      setState(() {
        _listening = true;
        _notice = null;
      });
      await _speech.listen(onResult: (result) {
        if (mounted && _listening) _setDraft(result.recognizedWords);
      });
    } catch (_) {
      if (mounted) setState(() => _listening = false);
      _say('Speech to text failed. Please type.');
    }
  }

  // --- Both ---

  void _send() {
    final text = _draft.text.trim();
    if (text.isEmpty) {
      _say('Write or sign a message first.');
      return;
    }
    if (_listening) {
      _speech.cancel();
      _listening = false;
    }
    if (_link.send(text)) {
      _draft.clear();
      _say(null);
    } else {
      _say('Not connected yet. Your message is kept, try again soon.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Companion mode'),
        actions: [
          if (_joined)
            TextButton.icon(
              onPressed: _leave,
              icon: const Icon(Icons.logout),
              label: const Text('Leave'),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: _joined ? _session() : _joinForm(),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _joinForm() => [
        const Text(
          'Use this next to Google Meet. Both people enter the same code.',
          style: TextStyle(fontSize: 18),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          maxLength: 12,
          style: const TextStyle(
              fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 4),
          decoration: const InputDecoration(
            labelText: 'Session code',
            border: OutlineInputBorder(),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _code.text = CompanionService.newCode(),
            icon: const Icon(Icons.refresh),
            label: const Text('New code'),
          ),
        ),
        if (_link.error != null) _errorText(_link.error!),
        const SizedBox(height: 8),
        AccessibleButton(
          label: 'I am Deaf',
          icon: Icons.sign_language,
          onPressed: () => _join(deaf: true),
        ),
        const SizedBox(height: 12),
        AccessibleButton(
          label: 'I am hearing',
          icon: Icons.hearing,
          isPrimary: false,
          onPressed: () => _join(deaf: false),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _server,
          decoration: const InputDecoration(
            labelText: 'Communication server',
            border: OutlineInputBorder(),
          ),
        ),
      ];

  List<Widget> _session() {
    final received = _link.messages.where((m) => !m.mine).lastOrNull;
    return [
      _statusBox(),
      if (_link.error != null) _errorText(_link.error!),
      const SizedBox(height: 12),
      if (received != null) ...[
        Semantics(
          liveRegion: true,
          child: Text(received.text,
              style:
                  const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
        ),
        if (_deaf) _signs(received.text),
        const SizedBox(height: 12),
      ],
      if (_deaf) ..._deafTools() else ..._hearingTools(),
      const SizedBox(height: 12),
      TextField(
        controller: _draft,
        maxLength: 500,
        style: const TextStyle(fontSize: 20),
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _send(),
        decoration: const InputDecoration(
          labelText: 'My message',
          border: OutlineInputBorder(),
        ),
      ),
      if (_notice != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(_notice!, style: const TextStyle(fontSize: 16)),
        ),
      AccessibleButton(label: 'Send', icon: Icons.send, onPressed: _send),
      const SizedBox(height: 16),
      for (final message in _link.messages.reversed) _bubble(message),
    ];
  }

  List<Widget> _deafTools() {
    final camera = _camera;
    final canSimulate = widget.apiService.useSimulation && camera == null;
    return [
      SimulationBanner(
        apiService: widget.apiService,
        onConfigChanged: () => setState(() {}),
      ),
      const SizedBox(height: 12),
      if (camera != null) ...[
        SizedBox(height: 240, child: Center(child: CameraPreview(camera))),
        const SizedBox(height: 12),
      ],
      Row(children: [
        Expanded(
          child: AccessibleButton(
            label: camera == null ? 'Camera on' : 'Camera off',
            icon: camera == null ? Icons.videocam : Icons.videocam_off,
            isPrimary: false,
            onPressed: _cameraBusy || _recognizing
                ? null
                : (camera == null ? _cameraOn : _cameraOff),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AccessibleButton(
            label: canSimulate ? 'Simulate sign' : 'Capture sign',
            icon: Icons.camera_alt,
            onPressed: _recognizing || _auto || _cameraBusy ||
                    (camera == null && !canSimulate)
                ? null
                : _capture,
          ),
        ),
      ]),
      const SizedBox(height: 10),
      if (camera != null && !widget.apiService.useSimulation)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Automatic letters'),
          subtitle: const Text('Photos go to the recognition API while this is '
              'on. Double letter: lower your hand, then sign again.'),
          value: _auto,
          onChanged: _recognizing ? null : _setAuto,
        ),
      if (_recognizing) const LinearProgressIndicator(),
      Wrap(spacing: 10, runSpacing: 10, children: [
        if (_letter != null)
          FilledButton.icon(
            onPressed: () {
              _setDraft(_draft.text + _letter!);
              setState(() {
                _letter = null;
                _notice = null;
              });
            },
            icon: const Icon(Icons.add),
            label: Text('Add $_letter',
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800)),
          ),
        OutlinedButton.icon(
          onPressed: () {
            if (_draft.text.isNotEmpty && !_draft.text.endsWith(' ')) {
              _setDraft('${_draft.text} ');
            }
          },
          icon: const Icon(Icons.space_bar),
          label: const Text('Space'),
        ),
        OutlinedButton.icon(
          onPressed: () {
            final text = _draft.text;
            if (text.isNotEmpty) {
              _setDraft(text.characters.skipLast(1).toString());
            }
          },
          icon: const Icon(Icons.backspace),
          label: const Text('Delete'),
        ),
      ]),
    ];
  }

  List<Widget> _hearingTools() => [
        AccessibleButton(
          label: _listening ? 'Stop dictation' : 'Dictate',
          icon: _listening ? Icons.stop : Icons.mic,
          isPrimary: false,
          onPressed: _dictate,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Read received messages aloud'),
          value: _readAloud,
          onChanged: (value) {
            setState(() => _readAloud = value);
            if (!value) _stopVoice();
          },
        ),
      ];

  Widget _statusBox() {
    final (text, ok) = switch (_link.status) {
      CompanionStatus.connected when _link.peerOnline => (
          'Connected. The other person is here.',
          true
        ),
      CompanionStatus.connected => ('Waiting for the other person...', false),
      CompanionStatus.connecting => ('Connecting...', false),
      CompanionStatus.reconnecting => ('Reconnecting...', false),
      CompanionStatus.offline => ('Disconnected', false),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Icon(ok ? Icons.check_circle : Icons.hourglass_top),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        SelectableText(_code.text.trim().toUpperCase(),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      ]),
    );
  }

  Widget _errorText(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(text,
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF991B1B))),
      );

  Widget _bubble(CompanionMessage message) {
    final state = switch (message.delivered) {
      true => ' · delivered',
      false => ' · NOT delivered',
      null => ' · sending...',
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(message.text, style: const TextStyle(fontSize: 18)),
      subtitle: Text(message.mine ? 'Me$state' : 'Other person'),
      trailing: message.mine && message.delivered == false
          ? TextButton(
              onPressed: () => _setDraft(message.text),
              child: const Text('Use again'),
            )
          : null,
    );
  }

  // Fingerspelling images, as in the video call.
  Widget _signs(String text) => Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          for (final word in text.toUpperCase().split(' '))
            Wrap(children: [
              for (final char in word.split(''))
                if (RegExp(r'^[A-Z]$').hasMatch(char))
                  Image.asset('assets/asl/${char.toLowerCase()}.png',
                      height: 56, semanticLabel: char),
            ]),
        ],
      );
}
