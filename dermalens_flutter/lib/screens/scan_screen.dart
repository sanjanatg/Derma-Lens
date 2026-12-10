import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:dermalens_app/app_router.dart';
import 'package:dermalens_app/providers/analysis_provider.dart';
import 'package:dermalens_app/services/image_quality_service.dart';
import 'package:dermalens_app/theme/app_theme.dart';

class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  CameraController? _controller;
  String? _imagePath;
  String? _cameraMessage;
  bool _permanentlyDenied = false;
  bool _loadingCamera = true;
  bool _analyzing = false;
  bool _flashOn = false;
  int _cameraGeneration = 0;
  Offset _focusCenter = const Offset(0.5, 0.48);
  final _qualityService = const ImageQualityService();
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);
    _prepareCamera(requestPermission: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _cameraGeneration++;
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed && _imagePath == null) {
      _prepareCamera(requestPermission: false);
    }
  }

  Future<void> _prepareCamera({required bool requestPermission}) async {
    if (!mounted) return;
    final generation = ++_cameraGeneration;
    setState(() {
      _loadingCamera = true;
      _cameraMessage = null;
    });
    await _disposeCamera();
    if (!mounted || generation != _cameraGeneration) return;

    var status = await Permission.camera.status;
    if (!mounted || generation != _cameraGeneration) return;
    if (!status.isGranted && requestPermission) {
      status = await Permission.camera.request();
      if (!mounted || generation != _cameraGeneration) return;
    }
    if (!status.isGranted) {
      if (!mounted) return;
      setState(() {
        _permanentlyDenied = status.isPermanentlyDenied || status.isRestricted;
        _cameraMessage = 'Camera access is needed to capture a scan image.';
        _loadingCamera = false;
      });
      return;
    }

    try {
      final available = await availableCameras();
      if (available.isEmpty) throw StateError('No camera is available.');
      final camera = available.firstWhere(
        (item) => item.lensDirection == CameraLensDirection.back,
        orElse: () => available.first,
      );
      Object? lastError;
      for (final preset in [ResolutionPreset.medium, ResolutionPreset.low]) {
        final controller = CameraController(
          camera,
          preset,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.jpeg,
        );
        _controller = controller;
        try {
          await controller.initialize();
          if (!mounted || generation != _cameraGeneration) {
            if (identical(_controller, controller)) _controller = null;
            await controller.dispose();
            return;
          }
          setState(() {
            _loadingCamera = false;
            _cameraMessage = null;
          });
          return;
        } catch (error) {
          lastError = error;
          if (identical(_controller, controller)) _controller = null;
          try {
            await controller.dispose();
          } catch (_) {}
          if (generation != _cameraGeneration) return;
        }
      }
      debugPrint('[ScanScreen] Camera preview could not start: $lastError');
      throw StateError('No supported preview configuration.');
    } catch (error) {
      if (!mounted || generation != _cameraGeneration) return;
      setState(() {
        _cameraMessage =
            'This phone could not start the camera preview. Try again, or close and reopen Scan.';
        _loadingCamera = false;
      });
    }
  }

  Future<void> _disposeCamera() async {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      if (_flashOn && controller.value.isInitialized) {
        try {
          await controller.setFlashMode(FlashMode.off);
        } catch (_) {}
      }
      try {
        await controller.dispose();
      } catch (_) {}
    }
    _flashOn = false;
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final enable = !_flashOn;
    try {
      await controller.setFlashMode(enable ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _flashOn = enable);
    } catch (_) {
      _showMessage('Flash is not available on this camera.');
    }
  }

  void _moveFocus(Offset localPosition, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final next = Offset(
      (localPosition.dx / size.width).clamp(0.08, 0.92),
      (localPosition.dy / size.height).clamp(0.08, 0.92),
    );
    setState(() => _focusCenter = next);
  }

  Future<void> _focusCamera(Offset localPosition, Size size) async {
    _moveFocus(localPosition, size);
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final point = Offset(
      (localPosition.dx / size.width).clamp(0.0, 1.0),
      (localPosition.dy / size.height).clamp(0.0, 1.0),
    );
    try {
      await controller.setFocusPoint(point);
      await controller.setExposurePoint(point);
    } catch (_) {
      // Some camera devices do not expose tap-to-focus or exposure controls.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulseController.dispose();
    _disposeCamera();
    super.dispose();
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      final capture = await controller.takePicture();
      await _disposeCamera();
      await _checkImage(capture.path);
      if (mounted && _imagePath == null) {
        await _prepareCamera(requestPermission: false);
      }
    } catch (error) {
      await _disposeCamera();
      _showMessage('Could not capture the image. Please try again.');
    }
  }

  Future<void> _checkImage(String path) async {
    final report = await _qualityService.inspectFile(path);
    if (!report.isUsable) {
      try {
        await File(path).delete();
      } catch (_) {}
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Please retake the photo'),
          content: Text(report.issues.join('\n\n')),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Try again'),
            ),
          ],
        ),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _imagePath = path);
  }

  Future<void> _analyze() async {
    final path = _imagePath;
    if (path == null || _analyzing) return;
    setState(() => _analyzing = true);
    try {
      await _disposeCamera();
      final service = ref.read(inferenceServiceProvider);
      await service.loadModel();
      final result = await service.runInference(path);
      if (result == null) {
        throw StateError('The model could not analyze this image.');
      }
      ref.read(analysisResultProvider.notifier).state = result.copyWith(
        focusRegion: _focusRegion(_focusCenter),
      );
      if (mounted) context.push(AppRoutes.results);
    } catch (error) {
      _showMessage(
          'Analysis is unavailable right now. Your image was not analyzed. Please try again later.');
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  List<double> _focusRegion(Offset center) {
    const halfWidth = 0.18;
    const halfHeight = 0.14;
    final left = (center.dx - halfWidth).clamp(0.0, 1.0);
    final top = (center.dy - halfHeight).clamp(0.0, 1.0);
    final right = (center.dx + halfWidth).clamp(0.0, 1.0);
    final bottom = (center.dy + halfHeight).clamp(0.0, 1.0);
    return [left, top, right, bottom];
  }

  Future<void> _retryPermission() async {
    if (_permanentlyDenied) {
      await openAppSettings();
      return;
    }
    await _prepareCamera(requestPermission: true);
  }

  Future<void> _retake() async {
    final previousPath = _imagePath;
    setState(() => _imagePath = null);
    _focusCenter = const Offset(0.5, 0.48);
    if (previousPath != null) {
      try {
        await File(previousPath).delete();
      } catch (_) {}
    }
    await _prepareCamera(requestPermission: false);
  }

  Future<void> _discardCapture() async {
    final path = _imagePath;
    setState(() => _imagePath = null);
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
    await _prepareCamera(requestPermission: false);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final imagePath = _imagePath;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset(
                'assets/AI Dermatology Leaf Lens.png',
                width: 26,
                height: 26,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'DermaLens',
              style: text.titleLarge?.copyWith(
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'About this research prototype',
            onPressed: () => context.push(AppRoutes.about),
            icon: const Icon(Icons.info_outline_rounded,
                color: AppColors.primary),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        children: [
          // ── Editorial Header (Stitch) ─────────────────────────────────
          Text(
            imagePath == null ? 'Skin Scan' : 'Review Capture',
            style: text.headlineLarge?.copyWith(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            imagePath == null
                ? 'Align the area of interest to begin your analysis.'
                : 'Check that the area is in focus and well lit before running the experimental model.',
            style: text.bodyMedium?.copyWith(
              color: AppColors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 22),

          // ── Square Dashed Viewfinder (Stitch) ─────────────────────────
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: AspectRatio(
                aspectRatio: 1.0,
                child: CustomPaint(
                  foregroundPainter: const _DashedBorderPainter(
                    color: AppColors.earthyTan,
                    radius: 32,
                    strokeWidth: 2.5,
                    dashLength: 10,
                    gapLength: 10,
                  ),
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: imagePath != null
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              Semantics(
                                image: true,
                                label: 'Captured skin image for review',
                                child: Image.file(
                                  File(imagePath),
                                  fit: BoxFit.cover,
                                ),
                              ),
                              _focusGesture(isLive: false),
                            ],
                          )
                        : _loadingCamera
                            ? const Center(child: CircularProgressIndicator())
                            : controller != null &&
                                    controller.value.isInitialized
                                ? Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Semantics(
                                        image: true,
                                        label:
                                            'Live camera preview. Move the manual guide over the spot and tap to focus.',
                                        child: CameraPreview(controller),
                                      ),
                                      _focusGesture(isLive: true),
                                      Positioned(
                                        top: 12,
                                        right: 12,
                                        child: IconButton.filledTonal(
                                          tooltip: _flashOn
                                              ? 'Turn flash off'
                                              : 'Turn flash on',
                                          style: IconButton.styleFrom(
                                            backgroundColor: Colors.black
                                                .withValues(alpha: 0.55),
                                            foregroundColor: Colors.white,
                                          ),
                                          onPressed: _toggleFlash,
                                          icon: Icon(_flashOn
                                              ? Icons.flash_on_rounded
                                              : Icons.flash_off_rounded),
                                        ),
                                      ),
                                      const Positioned(
                                        bottom: 14,
                                        left: 16,
                                        right: 16,
                                        child: IgnorePointer(
                                          child: Text(
                                            'Position lesion within frame',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              shadows: [
                                                Shadow(
                                                  color: Colors.black54,
                                                  blurRadius: 6,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : _CameraUnavailable(
                                    message:
                                        _cameraMessage ?? 'Camera unavailable.',
                                    actionLabel: _permanentlyDenied
                                        ? 'Open settings'
                                        : 'Try again',
                                    onAction: _retryPermission,
                                  ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Manual guide only — tap or drag inside the frame to mark your area. This app does not automatically detect lesions.',
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 22),

          // ── Action Cluster (Stitch) ───────────────────────────────────
          if (imagePath == null) ...[
            FilledButton.icon(
              onPressed: _loadingCamera || controller == null ? null : _capture,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.onSurface,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 58),
                shape: const StadiumBorder(),
                textStyle: text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              icon: const Icon(Icons.center_focus_weak_rounded),
              label: const Text('Scan Now'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => context.push(AppRoutes.symptomNotes),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryContainer,
                foregroundColor: AppColors.onPrimaryContainer,
                minimumSize: const Size(double.infinity, 52),
                shape: const StadiumBorder(),
                textStyle: text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Add Symptom Notes'),
            ),
          ] else ...[
            FilledButton.icon(
              onPressed: _analyzing ? null : _analyze,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.onSurface,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 58),
                shape: const StadiumBorder(),
              ),
              icon: _analyzing
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.science_outlined),
              label: Text(
                  _analyzing ? 'Running research model…' : 'Run Experiment'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _analyzing ? null : _retake,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryContainer,
                foregroundColor: AppColors.onPrimaryContainer,
                minimumSize: const Size(double.infinity, 52),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retake Photo'),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _analyzing ? null : _discardCapture,
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Discard image'),
            ),
          ],
          const SizedBox(height: 24),

          // ── Dermatologist Tip Card (Stitch Chestnut) ──────────────────
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.chestnut,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lightbulb_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'DERMATOLOGIST TIP',
                        style: text.labelSmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.8),
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ensure good lighting for best results. Indirect sunlight is ideal.',
                        style: text.bodyMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── Research Limitation Safeguard ─────────────────────────────
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primaryFixed.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'Research limitation: model scores are experimental and not calibrated probabilities. The held-out DDI evaluation found no reliable ranking signal for FST V-VI (AUC 0.484; 95% CI 0.382-0.585). Capture modality also affected outputs. Do not use scores to diagnose or rule out a concern.',
              style: text.bodySmall?.copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _focusGesture({required bool isLive}) => Positioned.fill(
        child: LayoutBuilder(
          builder: (context, constraints) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: (details) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              if (isLive) {
                _focusCamera(details.localPosition, size);
              } else {
                _moveFocus(details.localPosition, size);
              }
            },
            onPanUpdate: (details) => _moveFocus(
              details.localPosition,
              Size(constraints.maxWidth, constraints.maxHeight),
            ),
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, _) => CustomPaint(
                painter: _FocusGuidePainter(
                  center: _focusCenter,
                  pulse: _pulseController.value,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
    required this.dashLength,
    required this.gapLength,
  });

  final Color color;
  final double radius;
  final double strokeWidth;
  final double dashLength;
  final double gapLength;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _FocusGuidePainter extends CustomPainter {
  const _FocusGuidePainter({required this.center, required this.pulse});

  final Offset center;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final point = Offset(center.dx * size.width, center.dy * size.height);
    final baseRadius = size.shortestSide * 0.27;
    final outerRadius = baseRadius * (1.0 + 0.05 * pulse);
    final innerRadius = baseRadius * 0.90;

    final outerPaint = Paint()
      ..color = AppColors.earthyTan.withValues(alpha: 0.65 + 0.25 * pulse)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final glowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0;

    final innerPaint = Paint()
      ..color = const Color(0xFFE5EDC2).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(point, outerRadius, glowPaint);
    canvas.drawCircle(point, outerRadius, outerPaint);
    canvas.drawCircle(point, innerRadius, innerPaint);

    final crosshair = Paint()
      ..color = const Color(0xFFE5EDC2).withValues(alpha: 0.85)
      ..strokeWidth = 1.5;
    canvas.drawLine(point.translate(-8, 0), point.translate(8, 0), crosshair);
    canvas.drawLine(point.translate(0, -8), point.translate(0, 8), crosshair);
  }

  @override
  bool shouldRepaint(_FocusGuidePainter oldDelegate) =>
      oldDelegate.center != center || oldDelegate.pulse != pulse;
}

class _CameraUnavailable extends StatelessWidget {
  const _CameraUnavailable({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.onSurface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined,
                  color: Colors.white70, size: 44),
              const SizedBox(height: 14),
              Text(message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white)),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                ),
                child: Text(actionLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
