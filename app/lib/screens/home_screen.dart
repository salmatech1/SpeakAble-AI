import 'package:material_ui/material_ui.dart';

import '../widgets/accessible_button.dart';
import 'call_screen.dart';

// Screen 1: App title, short explanation, and a single Start button.
class HomeScreen extends StatelessWidget {
  final VoidCallback onStart;
  final VoidCallback onCompanion;

  const HomeScreen({
    super.key,
    required this.onStart,
    required this.onCompanion,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.sign_language_rounded,
                    size: 84,
                    color: Color(0xFF0B3D91),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'SpeakAble AI',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF111827),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Show an ASL sign to the camera, turn it into text, and speak or share it.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      height: 1.4,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Version 1 recognizes a limited set of isolated signs.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color: Color(0xFF4B5563),
                    ),
                  ),
                  const SizedBox(height: 36),
                  AccessibleButton(
                    label: 'Start',
                    icon: Icons.play_arrow_rounded,
                    onPressed: onStart,
                  ),
                  const SizedBox(height: 12),
                  AccessibleButton(
                    label: 'Companion mode (Google Meet)',
                    icon: Icons.forum_rounded,
                    onPressed: onCompanion,
                  ),
                  const SizedBox(height: 12),
                  AccessibleButton(
                    label: 'Video call',
                    icon: Icons.videocam,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CallScreen(),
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
