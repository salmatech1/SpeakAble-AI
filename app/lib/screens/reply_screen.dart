import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

// The hearing person types or speaks; the reply is shown in large text and
// spelled letter by letter with images from assets/asl/a.png ... z.png.
class ReplyScreen extends StatefulWidget {
  const ReplyScreen({super.key});

  @override
  State<ReplyScreen> createState() => _ReplyScreenState();
}

class _ReplyScreenState extends State<ReplyScreen> {
  final _input = TextEditingController();
  final _speech = SpeechToText();
  Timer? _timer;
  String _text = '';
  String? _error;
  bool _listening = false;
  int _index = 0;
  // One step = one word sign (asset path) or one character to spell.
  List<String> _steps = [];
  Map<String, String> _words = {};

  @override
  void initState() {
    super.initState();
    _loadWords();
  }

  // Finds the word signs in assets/words/ (hello.gif, thank_you.gif ...).
  Future<void> _loadWords() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    _words = {
      for (final path in manifest.listAssets())
        if (path.startsWith('assets/words/') &&
            (path.endsWith('.gif') || path.endsWith('.png')))
          path.split('/').last.split('.').first.replaceAll('_', ' ').toUpperCase():
              path,
    };
  }

  List<String> _buildSteps(String text) {
    final words = text.split(RegExp(r'\s+'));
    final steps = <String>[];
    for (var i = 0; i < words.length; i++) {
      String clean(String w) => w.replaceAll(RegExp(r'[^A-Z0-9]'), '');
      final one = clean(words[i]);
      final two =
          i + 1 < words.length ? '$one ${clean(words[i + 1])}' : null;
      if (two != null && _words.containsKey(two)) {
        steps.add(_words[two]!);
        i++;
      } else if (_words.containsKey(one)) {
        steps.add(_words[one]!);
      } else {
        steps.addAll(one.split(''));
      }
      if (i < words.length - 1) steps.add(' ');
    }
    return steps;
  }

  void _playFrom(int index) {
    setState(() => _index = index);
    if (index >= _steps.length - 1) return;
    final isWord = _steps[index].startsWith('assets/');
    _timer = Timer(Duration(milliseconds: isWord ? 3000 : 1200), () {
      if (mounted) _playFrom(index + 1);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _speech.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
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
          if (!mounted) return;
          setState(() {
            _listening = false;
            _error = 'I could not hear that. Try again or type.';
          });
        },
      );
      if (!mounted) return;
      if (!ready) {
        setState(() => _error = 'Microphone not available. Please type.');
        return;
      }
      setState(() {
        _listening = true;
        _error = null;
      });
      await _speech.listen(
        onResult: (result) {
          if (mounted) _input.text = result.recognizedWords;
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _listening = false;
        _error = 'Speech to text failed. Please type.';
      });
    }
  }

  // Shows the typed text, then one letter every 1.2 seconds. Also used to replay.
  void _show() {
    final text = _input.text.trim().toUpperCase();
    if (text.isEmpty) {
      setState(() => _error = 'Type or speak a reply first.');
      return;
    }
    _timer?.cancel();
    final steps = _buildSteps(text);
    if (steps.isEmpty) {
      setState(() => _error = 'Nothing to show in signs.');
      return;
    }
    setState(() {
      _text = text;
      _steps = steps;
      _error = null;
    });
    _playFrom(0);
  }

  Widget _sign(String char) {
    if (char.startsWith('assets/')) {
      final word = char.split('/').last.split('.').first.replaceAll('_', ' ');
      return Column(
        children: [
          Expanded(child: Image.asset(char, key: ValueKey('$char$_index'))),
          Text(word.toUpperCase(),
              style:
                  const TextStyle(fontSize: 40, fontWeight: FontWeight.w800)),
        ],
      );
    }
    if (!RegExp(r'^[A-Z]$').hasMatch(char)) {
      return Center(
        child: Text(char == ' ' ? '(space)' : char,
            style: const TextStyle(fontSize: 48)),
      );
    }
    return Column(
      children: [
        Expanded(
          child: Image.asset(
            'assets/asl/${char.toLowerCase()}.png',
            errorBuilder: (_, _, _) => const Center(
              child: Text('No sign image yet'),
            ),
          ),
        ),
        Text(char,
            style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800)),
        if (char == 'J' || char == 'Z')
          const Text('This letter needs a movement.'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reply')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _input,
              minLines: 2,
              maxLines: 4,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(
                labelText: 'Hearing person: type or speak',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _listen,
              icon: Icon(_listening ? Icons.stop : Icons.mic),
              label: Text(_listening ? 'Stop listening' : 'Speak'),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _show,
              icon: const Icon(Icons.sign_language),
              label: Text(_text.isEmpty ? 'Show in signs' : 'Show / Replay'),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Color(0xFF991B1B))),
            if (_text.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(_text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 36, fontWeight: FontWeight.w800)),
              SizedBox(height: 300, child: _sign(_steps[_index])),
            ],
          ],
        ),
      ),
    );
  }
}
