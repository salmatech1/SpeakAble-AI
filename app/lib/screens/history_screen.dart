import 'package:material_ui/material_ui.dart';

import '../models/session_message.dart';

// Screen 4: Messages from the current session; tap one to reuse it.
class HistoryScreen extends StatelessWidget {
  final List<SessionMessage> messages;
  final ValueChanged<String> onReuseMessage;

  const HistoryScreen({
    super.key,
    required this.messages,
    required this.onReuseMessage,
  });

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Session History')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: messages.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 64,
                          color: Color(0xFF6B7280),
                        ),
                        SizedBox(height: 12),
                        Text(
                          'No messages yet in this session.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF374151),
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Messages you speak, copy, or share will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = messages[index];
                      return Card(
                        elevation: 1.5,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          leading: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: Color(0xFF0B3D91),
                          ),
                          title: Text(
                            item.text,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            '${_formatTime(item.createdAt)} · Tap to reuse',
                            style: const TextStyle(fontSize: 14),
                          ),
                          trailing: const Icon(Icons.arrow_forward_ios_rounded),
                          onTap: () => onReuseMessage(item.text),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
