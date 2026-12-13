import 'package:material_ui/material_ui.dart';

// Large, high-contrast button with an icon and clear text label.
class AccessibleButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double height;

  const AccessibleButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.isPrimary = true,
    this.backgroundColor,
    this.foregroundColor,
    this.height = 58,
  });

  @override
  Widget build(BuildContext context) {
    final bg =
        backgroundColor ?? (isPrimary ? const Color(0xFF0B3D91) : Colors.white);
    final fg =
        foregroundColor ?? (isPrimary ? Colors.white : const Color(0xFF0B3D91));

    final style = ElevatedButton.styleFrom(
      minimumSize: Size(double.infinity, height),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: bg,
      foregroundColor: fg,
      side: isPrimary && backgroundColor == null
          ? null
          : BorderSide(color: isPrimary ? bg : const Color(0xFF0B3D91), width: 2),
      elevation: isPrimary ? 2 : 0,
    );

    return ElevatedButton.icon(
      onPressed: onPressed,
      style: style,
      icon: Icon(icon, size: 24),
      label: Text(label, textAlign: TextAlign.center),
    );
  }
}
