import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/share_service.dart';
import '../services/speech_service.dart';
import '../widgets/accessible_button.dart';
import '../widgets/simulation_banner.dart';
import 'reply_screen.dart';

// Screen 3: View/edit message, quick phrases, TTS, Copy, WhatsApp/Share, and AI agent.
class ComposerScreen extends StatefulWidget {
  final String initialMessage;
  final ValueChanged<String> onMessageChanged;
  final ValueChanged<String> onSaveToHistory;
  final VoidCallback onRestart;
  final VoidCallback onOpenHistory;
  final ApiService apiService;
  final SpeechService speechService;
  final ShareService shareService;

  const ComposerScreen({
    super.key,
    required this.initialMessage,
    required this.onMessageChanged,
    required this.onSaveToHistory,
    required this.onRestart,
    required this.onOpenHistory,
    required this.apiService,
    required this.speechService,
    required this.shareService,
  });

  @override
  State<ComposerScreen> createState() => _ComposerScreenState();
}

class _ComposerScreenState extends State<ComposerScreen> {
  static const List<String> _quickPhrases = [
    'I need help.',
    'Please wait.',
    'Thank you.',
  ];

  late final TextEditingController _controller;
  bool _isAskingAi = false;
  AgentSuggestion? _aiSuggestion;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialMessage);
  }

  @override
  void didUpdateWidget(covariant ComposerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialMessage != oldWidget.initialMessage &&
        widget.initialMessage != _controller.text) {
      _controller.text = widget.initialMessage;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<String> get _words => _controller.text
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();

  void _setMessage(String next) {
    _controller.text = next;
    _controller.selection = TextSelection.collapsed(offset: next.length);
    widget.onMessageChanged(next);
    setState(() => _errorMessage = null);
  }

  void _deleteWordAt(int index) {
    final words = _words;
    if (index < 0 || index >= words.length) return;
    words.removeAt(index);
    _setMessage(words.join(' '));
  }

  void _addQuickPhrase(String phrase) {
    final current = _controller.text.trim();
    final next = current.isEmpty ? phrase : '$current $phrase';
    _setMessage(next);
  }

  void _clearMessage() {
    _aiSuggestion = null;
    _setMessage('');
  }

  void _addSpace() {
    final current = _controller.text;
    if (current.isEmpty || current.endsWith(' ')) return;
    _setMessage('$current ');
  }

  void _restartFlow() {
    _clearMessage();
    widget.onRestart();
  }

  Future<void> _speak() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorMessage = 'Write or sign a message first.');
      return;
    }
    try {
      widget.onSaveToHistory(text);
      await widget.speechService.speak(text);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Text-to-speech failed on this device.');
    }
  }

  Future<void> _stopSpeech() async {
    try {
      await widget.speechService.stop();
    } catch (_) {}
  }

  Future<void> _replaySpeech() async {
    final text = _controller.text.trim();
    if (text.isEmpty && widget.speechService.lastSpoken.isEmpty) {
      setState(() => _errorMessage = 'Nothing to replay yet.');
      return;
    }
    try {
      await widget.speechService.replay(text);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Could not replay audio.');
    }
  }

  Future<void> _copy() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorMessage = 'Write or sign a message first.');
      return;
    }
    await widget.shareService.copyText(text);
    widget.onSaveToHistory(text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Message copied.')),
    );
  }

  Future<void> _shareWhatsApp() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorMessage = 'Write or sign a message first.');
      return;
    }
    final err = await widget.shareService.shareToWhatsApp(text);
    if (!mounted) return;
    if (err != null) {
      setState(() => _errorMessage = err);
    } else {
      widget.onSaveToHistory(text);
    }
  }

  Future<void> _shareOther() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorMessage = 'Write or sign a message first.');
      return;
    }
    try {
      await widget.shareService.shareToOtherApp(text);
      widget.onSaveToHistory(text);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Could not open share dialog.');
    }
  }

  Future<void> _askAiAgent() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorMessage = 'Write or sign a message first.');
      return;
    }
    setState(() {
      _isAskingAi = true;
      _errorMessage = null;
      _aiSuggestion = null;
    });

    try {
      final result = await widget.apiService.processSentence(text);
      if (!mounted) return;
      setState(() {
        _isAskingAi = false;
        _aiSuggestion = result;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isAskingAi = false;
        _errorMessage = e.message;
      });
    }
  }

  void _acceptAiSuggestion() {
    final suggestion = _aiSuggestion?.suggestion;
    if (suggestion == null) return;
    _aiSuggestion = null;
    _setMessage(suggestion);
  }

  @override
  Widget build(BuildContext context) {
    final words = _words;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Message Composer'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ReplyScreen()),
            ),
            icon: const Icon(Icons.reply),
            label: const Text('Reply'),
          ),
          TextButton.icon(
            onPressed: widget.onOpenHistory,
            icon: const Icon(Icons.history_rounded),
            label: const Text('History'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SimulationBanner(
                    apiService: widget.apiService,
                    onConfigChanged: () => setState(() {}),
                  ),
                  const SizedBox(height: 14),

                  // Removable word chips for easy one-tap deletion
                  if (words.isNotEmpty) ...[
                    const Text(
                      'Tap X on a word to delete it:',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF374151),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < words.length; i++)
                          InputChip(
                            label: Text(
                              words[i],
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onDeleted: () => _deleteWordAt(i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],

                  TextField(
                    controller: _controller,
                    minLines: 3,
                    maxLines: 5,
                    style: const TextStyle(fontSize: 20, height: 1.35),
                    decoration: const InputDecoration(
                      labelText: 'Your message',
                      hintText: 'Signed words appear here, or type text...',
                      border: OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    onChanged: (val) {
                      widget.onMessageChanged(val);
                      setState(() => _errorMessage = null);
                    },
                  ),
                  const SizedBox(height: 10),

                  // Space, Clear & Restart
                  Row(
                    children: [
                      Expanded(
                        child: AccessibleButton(
                          label: 'Space',
                          icon: Icons.space_bar_rounded,
                          isPrimary: false,
                          height: 48,
                          onPressed: _addSpace,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AccessibleButton(
                          label: 'Clear',
                          icon: Icons.backspace_rounded,
                          isPrimary: false,
                          height: 48,
                          onPressed: _clearMessage,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AccessibleButton(
                          label: 'Restart',
                          icon: Icons.refresh_rounded,
                          isPrimary: false,
                          height: 48,
                          onPressed: _restartFlow,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Quick phrases
                  const Text(
                    'Quick phrases',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF374151),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _quickPhrases
                        .map(
                          (phrase) => ActionChip(
                            avatar: const Icon(Icons.bolt_rounded, size: 18),
                            label: Text(
                              phrase,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: () => _addQuickPhrase(phrase),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),

                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFDC2626)),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: Color(0xFF991B1B),
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // AI agent suggestion card (only replaces text if user accepts)
                  if (_isAskingAi)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(width: 12),
                          Text(
                            'Asking AI assistant...',
                            style: TextStyle(fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                  if (_aiSuggestion != null) ...[
                    Card(
                      color: const Color(0xFFEFF6FF),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: Color(0xFF2563EB)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _aiSuggestion!.isSimulation
                                  ? 'AI Suggestion (SIMULATION)'
                                  : 'AI Suggestion',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF1E40AF),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _aiSuggestion!.suggestion,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _acceptAiSuggestion,
                                    icon: const Icon(Icons.check_rounded),
                                    label: const Text('Accept'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        setState(() => _aiSuggestion = null),
                                    child: const Text('Keep mine'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Actions on message: Speak / Stop / Replay
                  AccessibleButton(
                    label: 'Speak',
                    icon: Icons.volume_up_rounded,
                    onPressed: _speak,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: AccessibleButton(
                          label: 'Stop',
                          icon: Icons.stop_circle_rounded,
                          backgroundColor: const Color(0xFFB91C1C),
                          foregroundColor: Colors.white,
                          height: 52,
                          onPressed: _stopSpeech,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AccessibleButton(
                          label: 'Replay',
                          icon: Icons.replay_rounded,
                          isPrimary: false,
                          height: 52,
                          onPressed: _replaySpeech,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Ask AI + Copy
                  Row(
                    children: [
                      Expanded(
                        child: AccessibleButton(
                          label: 'Ask AI',
                          icon: Icons.auto_awesome_rounded,
                          isPrimary: false,
                          height: 52,
                          onPressed: _isAskingAi ? null : _askAiAgent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AccessibleButton(
                          label: 'Copy',
                          icon: Icons.copy_rounded,
                          isPrimary: false,
                          height: 52,
                          onPressed: _copy,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Share to WhatsApp or another app
                  Row(
                    children: [
                      Expanded(
                        child: AccessibleButton(
                          label: 'WhatsApp',
                          icon: Icons.chat_rounded,
                          backgroundColor: const Color(0xFF15803D),
                          foregroundColor: Colors.white,
                          height: 54,
                          onPressed: _shareWhatsApp,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AccessibleButton(
                          label: 'Share',
                          icon: Icons.share_rounded,
                          isPrimary: false,
                          height: 54,
                          onPressed: _shareOther,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AccessibleButton(
                    label: 'Reply (show signs)',
                    icon: Icons.reply,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ReplyScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
