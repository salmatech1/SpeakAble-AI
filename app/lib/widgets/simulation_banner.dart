import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';

// Displays whether the app is in SIMULATION mode or connected to the live API.
// Tapping "Configure" opens a small dialog without creating an extra screen.
class SimulationBanner extends StatelessWidget {
  final ApiService apiService;
  final VoidCallback onConfigChanged;

  const SimulationBanner({
    super.key,
    required this.apiService,
    required this.onConfigChanged,
  });

  Future<void> _openConfigDialog(BuildContext context) async {
    final controller = TextEditingController(text: apiService.baseUrl);
    bool simulation = apiService.useSimulation;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('API Connection'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('SIMULATION mode'),
                subtitle: const Text(
                  'Turn off when your teammate’s FastAPI server is running.',
                ),
                value: simulation,
                onChanged: (v) => setDialogState(() => simulation = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Server URL',
                  hintText: 'http://127.0.0.1:8000',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      apiService.updateConfig(
        newBaseUrl: controller.text,
        simulation: simulation,
      );
      onConfigChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSim = apiService.useSimulation;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isSim ? const Color(0xFFFEF3C7) : const Color(0xFFDCFCE7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSim ? const Color(0xFFD97706) : const Color(0xFF15803D),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isSim ? Icons.science_rounded : Icons.cloud_done_rounded,
            color: isSim ? const Color(0xFF92400E) : const Color(0xFF166534),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isSim
                  ? 'SIMULATION mode active (mock API)'
                  : 'LIVE API: ${apiService.baseUrl}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isSim
                    ? const Color(0xFF92400E)
                    : const Color(0xFF166534),
              ),
            ),
          ),
          TextButton(
            onPressed: () => _openConfigDialog(context),
            child: const Text(
              'Change',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
