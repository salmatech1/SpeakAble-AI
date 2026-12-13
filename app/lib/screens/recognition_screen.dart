import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/sign_prediction.dart';
import '../services/api_service.dart';
import '../widgets/accessible_button.dart';
import '../widgets/simulation_banner.dart';

// Screen 2: Camera preview, capture, prediction + confidence, confirm or correct.
class RecognitionScreen extends StatefulWidget {
  final ApiService apiService;
  final String Function() getCurrentMessage;
  final ValueChanged<String> onConfirmSign;
  final VoidCallback onAddSpace;
  final VoidCallback onOpenComposer;
  final VoidCallback onOpenHistory;
  final bool autoInitCamera;

  const RecognitionScreen({
    super.key,
    required this.apiService,
    required this.getCurrentMessage,
    required this.onConfirmSign,
    required this.onAddSpace,
    required this.onOpenComposer,
    required this.onOpenHistory,
    this.autoInitCamera = true,
  });

  @override
  State<RecognitionScreen> createState() => _RecognitionScreenState();
}

class _RecognitionScreenState extends State<RecognitionScreen> {
  // Matches Salma's V1 static ASL alphabet in asl_module/config.py.
  static const List<String> _v1Signs = ['A', 'B', 'C', 'L', 'Y'];

  CameraController? _controller;
  bool _cameraOn = false;
  bool _cameraBusy = false;
  String? _cameraError;
  bool _permanentlyDenied = false;

  bool _isPredicting = false;
  String? _apiError;
  String? _lastAdded;
  SignPrediction? _prediction;
  String? _selectedSign;

  @override
  void initState() {
    super.initState();
    if (widget.autoInitCamera) {
      _turnCameraOn();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _turnCameraOn() async {
    setState(() {
      _cameraBusy = true;
      _cameraError = null;
      _permanentlyDenied = false;
    });

    try {
      if (!kIsWeb) {
        final status = await Permission.camera.request();
        if (!mounted) return;
        if (status.isPermanentlyDenied) {
          setState(() {
            _cameraBusy = false;
            _cameraOn = false;
            _permanentlyDenied = true;
            _cameraError =
                'Camera permission refused. Enable it in phone settings.';
          });
          return;
        }
        if (!status.isGranted) {
          setState(() {
            _cameraBusy = false;
            _cameraOn = false;
            _cameraError =
                'Camera permission refused. Allow access to sign.';
          });
          return;
        }
      }

      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(() {
          _cameraBusy = false;
          _cameraOn = false;
          _cameraError =
              'No camera found on this device. You can still type in Composer.';
        });
        return;
      }

      final chosen = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        chosen,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      await _controller?.dispose();
      setState(() {
        _controller = controller;
        _cameraOn = true;
        _cameraBusy = false;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final lower = (e.description ?? e.code).toLowerCase();
      final refused = lower.contains('permission') ||
          lower.contains('denied') ||
          lower.contains('notallowed');
      setState(() {
        _cameraBusy = false;
        _cameraOn = false;
        _cameraError = refused
            ? 'Camera permission refused. Allow camera access and try again.'
            : 'Camera unavailable right now (${e.code}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cameraBusy = false;
        _cameraOn = false;
        _cameraError = 'Could not start the camera. Check permissions.';
      });
    }
  }

  Future<void> _turnCameraOff() async {
    final old = _controller;
    setState(() {
      _controller = null;
      _cameraOn = false;
    });
    await old?.dispose();
  }

  Future<void> _captureAndPredict({bool simulatedOnly = false}) async {
    setState(() {
      _isPredicting = true;
      _apiError = null;
      _lastAdded = null;
      _prediction = null;
    });

    try {
      Uint8List bytes;
      if (simulatedOnly) {
        bytes = Uint8List.fromList([0]);
      } else {
        final controller = _controller;
        if (controller == null || !controller.value.isInitialized) {
          setState(() {
            _isPredicting = false;
            _apiError = 'Turn the camera on before capturing a sign.';
          });
          return;
        }
        final shot = await controller.takePicture();
        bytes = await shot.readAsBytes();
      }

      final result = await widget.apiService.predictSign(bytes);
      if (!mounted) return;

      setState(() {
        _isPredicting = false;
        _prediction = result;
        _selectedSign = result.isModelConfirmed ? result.sign : null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isPredicting = false;
        _apiError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isPredicting = false;
        _apiError = 'Could not capture sign. Please try again.';
      });
    }
  }

  void _confirmSelectedSign() {
    final value = _selectedSign?.trim();
    if (value == null || value.isEmpty) return;

    widget.onConfirmSign(value);
    setState(() {
      _prediction = null;
      _selectedSign = null;
      _apiError = null;
      _lastAdded = 'Confirmed and added: $value';
    });
  }

  List<String> _dropdownOptions(SignPrediction pred) {
    final options = <String>[..._v1Signs];
    if (pred.sign != null &&
        pred.sign!.trim().isNotEmpty &&
        !options.contains(pred.sign)) {
      options.insert(0, pred.sign!);
    }
    return options;
  }

  @override
  Widget build(BuildContext context) {
    final cameraReady =
        _cameraOn && _controller != null && _controller!.value.isInitialized;
    final currentMsg = widget.getCurrentMessage();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sign Recognition'),
        actions: [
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

                  // Camera preview box
                  Container(
                    height: 250,
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF374151),
                        width: 2,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _buildCameraContent(cameraReady),
                  ),
                  const SizedBox(height: 12),

                  // Camera On/Off + Capture buttons
                  Row(
                    children: [
                      Expanded(
                        child: AccessibleButton(
                          label: _cameraOn ? 'Camera off' : 'Camera on',
                          icon: _cameraOn
                              ? Icons.videocam_off_rounded
                              : Icons.videocam_rounded,
                          isPrimary: false,
                          height: 54,
                          onPressed: _cameraBusy
                              ? null
                              : (_cameraOn ? _turnCameraOff : _turnCameraOn),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AccessibleButton(
                          label: 'Capture sign',
                          icon: Icons.camera_alt_rounded,
                          height: 54,
                          onPressed: (!cameraReady || _isPredicting)
                              ? null
                              : () => _captureAndPredict(),
                        ),
                      ),
                    ],
                  ),

                  // Fallback when testing in SIMULATION without a webcam
                  if (!cameraReady && widget.apiService.useSimulation) ...[
                    const SizedBox(height: 10),
                    AccessibleButton(
                      label: 'Simulate capture (SIMULATION)',
                      icon: Icons.science_rounded,
                      isPrimary: false,
                      height: 52,
                      onPressed: _isPredicting
                          ? null
                          : () => _captureAndPredict(simulatedOnly: true),
                    ),
                  ],

                  const SizedBox(height: 14),

                  if (_isPredicting)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(width: 16),
                            Text(
                              'Recognizing sign...',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  if (_apiError != null) _buildErrorBox(_apiError!),

                  if (_lastAdded != null) _buildSuccessBox(_lastAdded!),

                  if (_prediction != null) _buildPredictionCard(_prediction!),

                  const SizedBox(height: 14),

                  // Live preview of the word/message being built + Space button
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFD1D5DB)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Current message:',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF4B5563),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          currentMsg.isEmpty ? '(No letters confirmed yet)' : currentMsg,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: currentMsg.isEmpty
                                ? const Color(0xFF9CA3AF)
                                : const Color(0xFF111827),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  Row(
                    children: [
                      Expanded(
                        child: AccessibleButton(
                          label: 'Space',
                          icon: Icons.space_bar_rounded,
                          isPrimary: false,
                          height: 54,
                          onPressed: currentMsg.trim().isEmpty
                              ? null
                              : () {
                                  widget.onAddSpace();
                                  setState(() {});
                                },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: AccessibleButton(
                          label: 'Message Composer',
                          icon: Icons.edit_note_rounded,
                          isPrimary: currentMsg.trim().isNotEmpty,
                          height: 54,
                          onPressed: widget.onOpenComposer,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCameraContent(bool cameraReady) {
    if (_cameraBusy) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 12),
            Text(
              'Starting camera...',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
      );
    }

    if (_cameraError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.no_photography_rounded,
                color: Color(0xFFFCA5A5),
                size: 44,
              ),
              const SizedBox(height: 10),
              Text(
                _cameraError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (_permanentlyDenied) ...[
                const SizedBox(height: 10),
                ElevatedButton(
                  onPressed: openAppSettings,
                  child: const Text('Open settings'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (cameraReady) {
      return Center(child: CameraPreview(_controller!));
    }

    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.videocam_off_rounded, color: Colors.white70, size: 48),
          SizedBox(height: 8),
          Text(
            'Camera is off',
            style: TextStyle(color: Colors.white70, fontSize: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessBox(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFDCFCE7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF15803D), width: 1.5),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, color: Color(0xFF166534)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF166534),
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBox(String message) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDC2626), width: 1.5),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFF991B1B)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF991B1B),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPredictionCard(SignPrediction pred) {
    final options = _dropdownOptions(pred);
    final pct = (pred.confidence * 100).round();

    if (pred.isNoHand) {
      return Card(
        color: const Color(0xFFFEF2F2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFDC2626)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.front_hand_rounded, color: Color(0xFF991B1B)),
                  SizedBox(width: 8),
                  Text(
                    'No hand detected',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF991B1B),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Show one hand clearly in good light and capture again.',
                style: TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _prediction = null),
                  child: const Text('Dismiss'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pred.isUncertain) ...[
              const Text(
                'Uncertain prediction',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFB45309),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'The model is not sure ($pct% confidence). Try again or pick the right letter below.',
                style: const TextStyle(fontSize: 16),
              ),
            ] else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    pred.sign!,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0B3D91),
                    ),
                  ),
                  Chip(
                    label: Text(
                      '$pct% confidence',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const Text(
                'Please confirm or correct before adding:',
                style: TextStyle(fontSize: 14, color: Color(0xFF374151)),
              ),
              if (pred.isSimulation)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'SIMULATION result (not from real camera model)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedSign,
              decoration: const InputDecoration(
                labelText: 'Confirm or correct sign (A, B, C, L, Y)',
                border: OutlineInputBorder(),
              ),
              items: options
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (val) => setState(() => _selectedSign = val),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AccessibleButton(
                    label: _selectedSign == null
                        ? 'Choose a letter'
                        : 'Confirm "$_selectedSign"',
                    icon: Icons.check_circle_rounded,
                    height: 54,
                    onPressed:
                        _selectedSign == null ? null : _confirmSelectedSign,
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => setState(() {
                    _prediction = null;
                    _selectedSign = null;
                  }),
                  child: const Text('Discard'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
