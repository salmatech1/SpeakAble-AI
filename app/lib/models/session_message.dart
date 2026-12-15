// Model for a message saved during the current session.
class SessionMessage {
  final String text;
  final DateTime createdAt;

  const SessionMessage({
    required this.text,
    required this.createdAt,
  });
}
