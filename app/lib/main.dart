import 'package:material_ui/material_ui.dart';

import 'models/session_message.dart';
import 'screens/companion_screen.dart';
import 'screens/composer_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/recognition_screen.dart';
import 'services/api_service.dart';
import 'services/share_service.dart';
import 'services/speech_service.dart';

void main() {
  runApp(const SpeakAbleApp());
}

// Root widget managing the 4 screens and current session state.
class SpeakAbleApp extends StatefulWidget {
  final ApiService? apiService;
  final SpeechService? speechService;
  final ShareService? shareService;
  final bool autoInitCamera;

  const SpeakAbleApp({
    super.key,
    this.apiService,
    this.speechService,
    this.shareService,
    this.autoInitCamera = true,
  });

  @override
  State<SpeakAbleApp> createState() => _SpeakAbleAppState();
}

class _SpeakAbleAppState extends State<SpeakAbleApp> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  late final ApiService _apiService;
  late final SpeechService _speechService;
  late final ShareService _shareService;

  String _currentMessage = '';
  final List<SessionMessage> _history = [];

  @override
  void initState() {
    super.initState();
    _apiService = widget.apiService ?? ApiService();
    _speechService = widget.speechService ?? SpeechService();
    _shareService = widget.shareService ?? ShareService();
  }

  // Confirmed single letters join directly to form words; Space separates words.
  void _appendConfirmedSign(String sign) {
    final clean = sign.trim();
    if (clean.isEmpty) return;
    setState(() {
      if (clean.length == 1 && RegExp(r'^[A-Za-z]$').hasMatch(clean)) {
        _currentMessage = '$_currentMessage$clean';
      } else if (_currentMessage.isEmpty || _currentMessage.endsWith(' ')) {
        _currentMessage = '$_currentMessage$clean';
      } else {
        _currentMessage = '$_currentMessage $clean';
      }
    });
  }

  void _addSpace() {
    if (_currentMessage.isEmpty || _currentMessage.endsWith(' ')) return;
    setState(() {
      _currentMessage = '$_currentMessage ';
    });
  }

  void _updateMessage(String text) {
    setState(() => _currentMessage = text);
  }

  void _saveToHistory(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    if (_history.isNotEmpty && _history.first.text == clean) return;
    setState(() {
      _history.insert(
        0,
        SessionMessage(text: clean, createdAt: DateTime.now()),
      );
    });
  }

  MaterialPageRoute<void> _composerRoute() {
    return MaterialPageRoute(
      settings: const RouteSettings(name: '/composer'),
      builder: (_) => ComposerScreen(
        initialMessage: _currentMessage,
        onMessageChanged: _updateMessage,
        onSaveToHistory: _saveToHistory,
        onRestart: () {
          _updateMessage('');
          _navKey.currentState?.pop();
        },
        onOpenHistory: _openHistory,
        apiService: _apiService,
        speechService: _speechService,
        shareService: _shareService,
      ),
    );
  }

  void _openRecognition() {
    _navKey.currentState?.push(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/recognition'),
        builder: (_) => RecognitionScreen(
          apiService: _apiService,
          getCurrentMessage: () => _currentMessage,
          onConfirmSign: _appendConfirmedSign,
          onAddSpace: _addSpace,
          onOpenComposer: _openComposer,
          onOpenHistory: _openHistory,
          autoInitCamera: widget.autoInitCamera,
        ),
      ),
    );
  }

  void _openCompanion() {
    _navKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => CompanionScreen(
          apiService: _apiService,
          speechService: _speechService,
        ),
      ),
    );
  }

  void _openComposer() {
    _navKey.currentState?.push(_composerRoute());
  }

  void _openHistory() {
    _navKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => HistoryScreen(
          messages: List.unmodifiable(_history),
          onReuseMessage: (text) {
            _updateMessage(text);
            bool foundComposer = false;
            _navKey.currentState?.popUntil((route) {
              if (route.settings.name == '/composer') {
                foundComposer = true;
                return true;
              }
              return route.settings.name == '/recognition' || route.isFirst;
            });
            if (foundComposer) {
              _navKey.currentState?.pushReplacement(_composerRoute());
            } else {
              _navKey.currentState?.push(_composerRoute());
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navKey,
      title: 'SpeakAble AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B3D91),
          brightness: Brightness.light,
        ),
      ),
      home: HomeScreen(
        onStart: _openRecognition,
        onCompanion: _openCompanion,
      ),
    );
  }
}
