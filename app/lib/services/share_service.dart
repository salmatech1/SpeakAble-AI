import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

// Handles clipboard copy, WhatsApp sharing, and native app sharing.
class ShareService {
  Future<void> copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }

  // Returns null on success, or a short error message when WhatsApp is missing.
  Future<String?> shareToWhatsApp(String text) async {
    final encoded = Uri.encodeComponent(text);

    if (!kIsWeb) {
      final nativeUri = Uri.parse('whatsapp://send?text=$encoded');
      if (!await canLaunchUrl(nativeUri)) {
        return 'WhatsApp is not installed. Use Share for another app.';
      }
      final launched = await launchUrl(
        nativeUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        return 'Could not open WhatsApp. Use Share for another app.';
      }
      return null;
    }

    final webUri = Uri.parse('https://wa.me/?text=$encoded');
    final launched = await launchUrl(
      webUri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      return 'Could not open WhatsApp. Use Share for another app.';
    }
    return null;
  }

  Future<void> shareToOtherApp(String text) async {
    await SharePlus.instance.share(ShareParams(text: text));
  }
}
