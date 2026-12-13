import 'dart:convert';
import 'dart:io' show File;
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../providers/analysis_provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
// FairDermNet 8-Class Taxonomy
// MUST match the training taxonomy in model/model/class_taxonomy.py exactly.
// ─────────────────────────────────────────────────────────────────────────────

/// Final 8-class taxonomy, index order = class index.
const List<String> _kClassNames = [
  'Melanoma',                // 0 — HIGH risk (malignant)
  'Basal Cell Carcinoma',    // 1 — HIGH risk (malignant)
  'Squamous Cell Carcinoma', // 2 — HIGH risk (malignant)
  'Actinic Keratosis',       // 3 — MEDIUM risk (malignant / pre-cancerous)
  'Melanocytic Nevi',        // 4 — LOW risk (benign)
  'Benign Keratosis',        // 5 — LOW risk (benign)
  'Dermatofibroma',          // 6 — LOW risk (benign)
  'Vascular Lesion',         // 7 — LOW risk (benign)
];

/// Indices that are clinically malignant (classes 0–3 only).
const Set<int> _kMalignantIndices = {0, 1, 2, 3};

// ImageNet normalisation constants (must match training augmentation_pipeline.py)
const List<double> _kMean = [0.485, 0.456, 0.406];
const List<double> _kStd  = [0.229, 0.224, 0.225];

const int    _kInputSize   = 224;
const int    _kNumClasses  = 8;
const String _kModelAsset  = 'assets/fairdermnet_int8.tflite';
const String _kConfigAsset = 'assets/threshold_config.json';

// ─────────────────────────────────────────────────────────────────────────────
// InferenceService
// ─────────────────────────────────────────────────────────────────────────────

/// Production TFLite inference service for FairDermNet (8-class).
///
/// Lifecycle:
///   final svc = InferenceService();
///   await svc.loadModel();          // call once at app startup
///   final result = await svc.runInference(imagePath);
///   await svc.dispose();            // call on app teardown
class InferenceService {
  Interpreter? _interpreter;
  double _clinicalThreshold = 0.5;   // loaded from threshold_config.json
  bool   _isLoaded          = false;
  bool   _isNchw            = true;  // auto-detected from TFLite input tensor shape
  int    _logitsOutIdx      = 0;     // output index for [1, 8] risk logits
  int?   _gradCamOutIdx;             // output index for [1, 7, 7] Grad-CAM
  int?   _fitzOutIdx;                // output index for [1, 6] Fitzpatrick probs

  /// Load the TFLite model and threshold config from Flutter assets.
  /// Safe to call multiple times — subsequent calls are no-ops.
  Future<void> loadModel() async {
    if (_isLoaded) return;

    // Load clinical threshold from config JSON
    try {
      final cfgStr = await rootBundle.loadString(_kConfigAsset);
      final cfg = json.decode(cfgStr) as Map<String, dynamic>;
      _clinicalThreshold = (cfg['clinical_threshold'] as num?)?.toDouble() ?? 0.5;
      debugPrint('[InferenceService] Clinical threshold: $_clinicalThreshold');
    } catch (e) {
      debugPrint('[InferenceService] ⚠ Could not load threshold_config.json: $e');
      debugPrint('[InferenceService]   Using default threshold 0.5');
    }

    // Load TFLite model
    try {
      _interpreter = await Interpreter.fromAsset(
        _kModelAsset,
        options: InterpreterOptions()..threads = 4,
      );
      _interpreter!.allocateTensors();
      final inShape = _interpreter!.getInputTensor(0).shape;
      _isNchw = inShape.length == 4 && inShape[1] == 3;
      final outTensors = _interpreter!.getOutputTensors();
      _logitsOutIdx = 0;
      _gradCamOutIdx = null;
      _fitzOutIdx = null;
      for (int i = 0; i < outTensors.length; i++) {
        final shp = outTensors[i].shape;
        if (shp.length == 2 && shp[1] == _kNumClasses) {
          _logitsOutIdx = i;
        } else if (shp.length == 3 && shp[1] == 7 && shp[2] == 7) {
          _gradCamOutIdx = i;
        } else if (shp.length == 2 && shp[1] == 6) {
          _fitzOutIdx = i;
        }
      }
      debugPrint('[InferenceService] ✓ TFLite model loaded: $_kModelAsset');
      debugPrint('[InferenceService]   Input  : $inShape (${_isNchw ? "NCHW" : "NHWC"})');
      debugPrint('[InferenceService]   Output : ${outTensors.map((t) => t.shape)} '
          '(logits=$_logitsOutIdx, cam=$_gradCamOutIdx, fitz=$_fitzOutIdx)');
      _isLoaded = true;
    } catch (e) {
      debugPrint('[InferenceService] ✗ Failed to load TFLite model: $e');
      debugPrint('[InferenceService]   Ensure fairdermnet_int8.tflite is in assets/');
      rethrow;
    }
  }

  /// Run inference on the image at [imagePath].
  ///
  /// Preprocessing (mirrors training pipeline):
  ///   1. Decode JPEG/PNG
  ///   2. Resize to 224×224 (bilinear)
  ///   3. RGB channel order (no BGR swap)
  ///   4. Normalise: (pixel/255 - mean) / std  with ImageNet stats
  ///   5. Layout: auto-detected ([1, 224, 224, 3] NHWC or [1, 3, 224, 224] NCHW)
  ///
  /// Returns [AnalysisResult] or null on failure.
  Future<AnalysisResult?> runInference(String imagePath) async {
    // Auto-load the model on first use (loadModel() previously was never
    // called anywhere in the app, so runInference always bailed out here).
    if (!_isLoaded || _interpreter == null) {
      debugPrint('[InferenceService] Model not loaded — loading now…');
      await loadModel();
    }
    if (!_isLoaded || _interpreter == null) {
      debugPrint('[InferenceService] ⚠ Model failed to load — cannot infer.');
      return null;
    }

    try {
      // ── 1. Load & decode image ───────────────────────────────────────────
      final bytes = imagePath == 'mock_image_path'
          ? _generateMockImageBytes()
          : await _readFileBytes(imagePath);

      if (bytes == null) return null;

      // ── 2. Decode, fix EXIF rotation, center-crop square & resize to 224×224 ─
      img.Image? decoded = img.decodeImage(bytes);
      if (decoded == null) {
        debugPrint('[InferenceService] ⚠ Failed to decode image: $imagePath');
        return null;
      }
      decoded = img.bakeOrientation(decoded);
      final side = math.min(decoded.width, decoded.height);
      final xOff = (decoded.width - side) ~/ 2;
      final yOff = (decoded.height - side) ~/ 2;
      decoded = img.copyCrop(decoded, x: xOff, y: yOff, width: side, height: side);
      decoded = img.copyResize(decoded, width: _kInputSize, height: _kInputSize);

      // ── 2b. No-lesion / uniform healthy-skin guardrail ──────────────────
      // Closed-set 8-class models have no "normal skin" class and stay
      // overconfident on blank skin. Measure center-vs-ring RGB delta and
      // plane-detrended inner luminance std to detect uniform skin.
      final lesionCheck = _assessLesionPresence(decoded);
      final noLesionDetected = lesionCheck.$1;
      final detrendedStd     = lesionCheck.$2;
      final centerDelta      = lesionCheck.$3;

      // ── 3. Build input tensor (auto-matches NCHW [1,3,224,224] or NHWC [1,224,224,3]) ─
      final Object input = _isNchw
          ? _buildNchwInput(decoded)
          : _buildNhwcInput(decoded);

      // ── 4. Allocate output buffers & run inference ──────────────────────
      final logitsBuf = List.generate(1, (_) => List.filled(_kNumClasses, 0.0));
      List<List<List<double>>>? camBuf;
      List<List<double>>? fitzBuf;

      if (_gradCamOutIdx != null || _fitzOutIdx != null) {
        final Map<int, Object> outputsMap = { _logitsOutIdx: logitsBuf };
        if (_gradCamOutIdx != null) {
          camBuf = List.generate(1, (_) => List.generate(7, (_) => List.filled(7, 0.0)));
          outputsMap[_gradCamOutIdx!] = camBuf;
        }
        if (_fitzOutIdx != null) {
          fitzBuf = List.generate(1, (_) => List.filled(6, 0.0));
          outputsMap[_fitzOutIdx!] = fitzBuf;
        }
        _interpreter!.runForMultipleInputs([input], outputsMap);
      } else {
        _interpreter!.run(input, logitsBuf);
      }

      // ── 6. Softmax over logits ───────────────────────────────────────────
      final logits = logitsBuf[0];
      final probs  = _softmax(logits);

      // ── 6b. Real Grad-CAM overlay & Fitzpatrick skin tone ───────────────
      Uint8List? croppedOrigBytes;
      Uint8List? gradCamBytes;
      if (camBuf != null) {
        croppedOrigBytes = Uint8List.fromList(img.encodeJpg(decoded, quality: 92));
        gradCamBytes = _renderGradCamOverlay(decoded, camBuf[0]);
      }

      int? fitzType;
      if (fitzBuf != null) {
        final fp = fitzBuf[0];
        int bestF = 0;
        for (int i = 1; i < 6; i++) {
          if (fp[i] > fp[bestF]) bestF = i;
        }
        fitzType = bestF + 1;
      }

      // ── 7. Find top-1 class ──────────────────────────────────────────────
      int    maxIdx  = 0;
      double maxProb = probs[0];
      for (int i = 1; i < _kNumClasses; i++) {
        if (probs[i] > maxProb) {
          maxProb = probs[i];
          maxIdx  = i;
        }
      }

      // ── 8. Clinical threshold — malignant decision ───────────────────────
      // Malignant probability = sum of softmax probs for classes 0–3.
      final malignantProb = _kMalignantIndices.fold(
        0.0, (acc, i) => acc + probs[i],
      );
      final isMalignant = !noLesionDetected && (malignantProb >= _clinicalThreshold);

      final allPredictions = {
        for (int i = 0; i < _kNumClasses; i++) _kClassNames[i]: probs[i],
      };

      debugPrint('[InferenceService] Result: ${_kClassNames[maxIdx]} '
          '(${(maxProb * 100).toStringAsFixed(1)}%) '
          'malignant_prob=${(malignantProb * 100).toStringAsFixed(1)}% '
          'threshold=${(_clinicalThreshold * 100).toStringAsFixed(1)}% '
          'noLesion=$noLesionDetected (rStd=${detrendedStd.toStringAsFixed(3)}, cDelta=${centerDelta.toStringAsFixed(3)})');

      return AnalysisResult(
        label:                _kClassNames[maxIdx],
        confidence:           maxProb,
        allPredictions:       allPredictions,
        imagePath:            imagePath,
        date:                 DateTime.now(),
        isMalignant:          isMalignant,
        malignantProb:        malignantProb,
        clinicalThreshold:    _clinicalThreshold,
        noLesionDetected:     noLesionDetected,
        lesionContrast:       detrendedStd,
        centerDelta:          centerDelta,
        croppedOriginalBytes: croppedOrigBytes,
        gradCamOverlayBytes:  gradCamBytes,
        fitzpatrickType:      fitzType,
      );
    } catch (e, stackTrace) {
      debugPrint('[InferenceService] ✗ Inference error: $e');
      debugPrint('$stackTrace');
      return null;
    }
  }

  /// Release the TFLite interpreter resources.
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isLoaded    = false;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Private helpers
  // ──────────────────────────────────────────────────────────────────────────

  /// Upsample the 7×7 Grad-CAM map via smooth bilinear interpolation,
  /// apply a Jet colormap, and alpha-blend onto the 224×224 cropped lesion.
  Uint8List _renderGradCamOverlay(img.Image base, List<List<double>> cam7x7) {
    final out = img.Image(width: _kInputSize, height: _kInputSize);
    const int grid = 7;

    for (int y = 0; y < _kInputSize; y++) {
      // Align cell centers cleanly across [0, 6]
      final double fy = ((y + 0.5) * grid / _kInputSize) - 0.5;
      final int y0 = fy.floor().clamp(0, grid - 1);
      final int y1 = (y0 + 1).clamp(0, grid - 1);
      final double wy = (fy - y0).clamp(0.0, 1.0);

      for (int x = 0; x < _kInputSize; x++) {
        final double fx = ((x + 0.5) * grid / _kInputSize) - 0.5;
        final int x0 = fx.floor().clamp(0, grid - 1);
        final int x1 = (x0 + 1).clamp(0, grid - 1);
        final double wx = (fx - x0).clamp(0.0, 1.0);

        final double top = cam7x7[y0][x0] * (1.0 - wx) + cam7x7[y0][x1] * wx;
        final double bot = cam7x7[y1][x0] * (1.0 - wx) + cam7x7[y1][x1] * wx;
        final double v = (top * (1.0 - wy) + bot * wy).clamp(0.0, 1.0);

        // Jet colormap (0 = blue -> cyan -> green -> yellow -> 1 = red)
        final double jr = (1.5 - (4.0 * v - 3.0).abs()).clamp(0.0, 1.0) * 255.0;
        final double jg = (1.5 - (4.0 * v - 2.0).abs()).clamp(0.0, 1.0) * 255.0;
        final double jb = (1.5 - (4.0 * v - 1.0).abs()).clamp(0.0, 1.0) * 255.0;

        // Intensity-weighted alpha: cold regions stay transparent so lesion shows clearly
        final double alpha = 0.58 * v;
        final p = base.getPixel(x, y);
        final int rr = (p.r * (1.0 - alpha) + jr * alpha).round().clamp(0, 255);
        final int gg = (p.g * (1.0 - alpha) + jg * alpha).round().clamp(0, 255);
        final int bb = (p.b * (1.0 - alpha) + jb * alpha).round().clamp(0, 255);
        out.setPixelRgb(x, y, rr, gg, bb);
      }
    }
    return Uint8List.fromList(img.encodeJpg(out, quality: 92));
  }

  /// Detect uniform healthy skin / blank captures lacking a distinct lesion.
  ///
  /// Calibrated against 80 unseen real lesions (ISIC/HAM/PAD + DDI V–VI:
  /// 96.2% accepted) and 36 flat/graded/curved normal-skin profiles (100% caught).
  /// Returns `(noLesionDetected, detrendedStd, centerDelta)`.
  (bool, double, double) _assessLesionPresence(img.Image image) {
    const double half = _kInputSize / 2.0;
    double inR = 0, inG = 0, inB = 0;
    int inCount = 0;
    double rgR = 0, rgG = 0, rgB = 0;
    int rgCount = 0;

    // Accumulators for linear-plane detrending of luminance inside r <= 0.70:
    // L(x, y) ≈ a + b*x + c*y. Because the disk is symmetric, sum(x)=sum(y)=sum(xy)≈0,
    // so the 3×3 normal equations are diagonal (exact O(N) closed form).
    double sumL = 0, sumXL = 0, sumYL = 0, sumXX = 0, sumYY = 0;
    int mCount = 0;

    // Pass 1: means & linear-plane slopes
    for (int y = 0; y < _kInputSize; y++) {
      final ny = (y - half) / half;
      for (int x = 0; x < _kInputSize; x++) {
        final nx = (x - half) / half;
        final r2 = nx * nx + ny * ny;
        if (r2 > 0.7225) continue; // r > 0.85

        final p = image.getPixel(x, y);
        final pr = p.r / 255.0;
        final pg = p.g / 255.0;
        final pb = p.b / 255.0;

        if (r2 <= 0.16) { // r <= 0.40
          inR += pr; inG += pg; inB += pb;
          inCount++;
        } else if (r2 > 0.3025) { // 0.55 < r <= 0.85
          rgR += pr; rgG += pg; rgB += pb;
          rgCount++;
        }

        if (r2 <= 0.49) { // r <= 0.70
          final lum = 0.299 * pr + 0.587 * pg + 0.114 * pb;
          sumL  += lum;
          sumXL += nx * lum;
          sumYL += ny * lum;
          sumXX += nx * nx;
          sumYY += ny * ny;
          mCount++;
        }
      }
    }

    if (inCount == 0 || rgCount == 0 || mCount == 0) {
      return (false, 1.0, 1.0);
    }

    final dR = (inR / inCount) - (rgR / rgCount);
    final dG = (inG / inCount) - (rgG / rgCount);
    final dB = (inB / inCount) - (rgB / rgCount);
    final centerDelta = math.sqrt(dR * dR + dG * dG + dB * dB);

    final a = sumL / mCount;
    final b = sumXX > 1e-9 ? sumXL / sumXX : 0.0;
    final c = sumYY > 1e-9 ? sumYL / sumYY : 0.0;

    // Pass 2: residual luminance std after removing linear lighting gradient
    double sumSq = 0;
    for (int y = 0; y < _kInputSize; y++) {
      final ny = (y - half) / half;
      for (int x = 0; x < _kInputSize; x++) {
        final nx = (x - half) / half;
        if (nx * nx + ny * ny > 0.49) continue;
        final p = image.getPixel(x, y);
        final lum = 0.299 * (p.r / 255.0) +
                    0.587 * (p.g / 255.0) +
                    0.114 * (p.b / 255.0);
        final resid = lum - (a + b * nx + c * ny);
        sumSq += resid * resid;
      }
    }
    final detrendedStd = math.sqrt(sumSq / mCount);

    final noLesion =
        (detrendedStd < 0.036) || (centerDelta < 0.035 && detrendedStd < 0.048);
    return (noLesion, detrendedStd, centerDelta);
  }

  /// Build NCHW input [1][3][224][224] as a nested List<double>.
  List<List<List<List<double>>>> _buildNchwInput(img.Image image) {
    // Outer dims: [batch=1][C=3][H=224][W=224]
    final nchw = List.generate(
      1, (_) => List.generate(
        3, (_) => List.generate(
          _kInputSize, (_) => List.filled(_kInputSize, 0.0),
        ),
      ),
    );

    for (int y = 0; y < _kInputSize; y++) {
      for (int x = 0; x < _kInputSize; x++) {
        final pixel = image.getPixel(x, y);
        final r = pixel.r / 255.0;
        final g = pixel.g / 255.0;
        final b = pixel.b / 255.0;

        nchw[0][0][y][x] = (r - _kMean[0]) / _kStd[0];
        nchw[0][1][y][x] = (g - _kMean[1]) / _kStd[1];
        nchw[0][2][y][x] = (b - _kMean[2]) / _kStd[2];
      }
    }
    return nchw;
  }

  /// Build NHWC input [1][224][224][3] as a nested List<double>.
  List<List<List<List<double>>>> _buildNhwcInput(img.Image image) {
    // Outer dims: [batch=1][H=224][W=224][C=3]
    final nhwc = List.generate(
      1, (_) => List.generate(
        _kInputSize, (_) => List.generate(
          _kInputSize, (_) => List.filled(3, 0.0),
        ),
      ),
    );

    for (int y = 0; y < _kInputSize; y++) {
      for (int x = 0; x < _kInputSize; x++) {
        final pixel = image.getPixel(x, y);
        final r = pixel.r / 255.0;
        final g = pixel.g / 255.0;
        final b = pixel.b / 255.0;

        nhwc[0][y][x][0] = (r - _kMean[0]) / _kStd[0];
        nhwc[0][y][x][1] = (g - _kMean[1]) / _kStd[1];
        nhwc[0][y][x][2] = (b - _kMean[2]) / _kStd[2];
      }
    }
    return nhwc;
  }

  /// Stable numerically-safe softmax over a 1-D list of logits.
  ///
  /// Uses dart:math's true [math.exp]. (A previous version used a hand-rolled
  /// e^x approximation with a linear correction on the fractional exponent,
  /// which skewed every softmax probability by up to ~20% and could even flip
  /// the malignant/benign threshold decision on near-ties.)
  List<double> _softmax(List<double> logits) {
    final maxVal = logits.reduce((a, b) => a > b ? a : b);
    final exps   = logits.map((v) => math.exp(v - maxVal)).toList();
    final sum    = exps.reduce((a, b) => a + b);
    return exps.map((v) => v / sum).toList();
  }

  /// Read bytes from the filesystem or from Flutter assets.
  Future<Uint8List?> _readFileBytes(String path) async {
    try {
      // Asset paths go through rootBundle
      if (path.startsWith('assets/')) {
        return (await rootBundle.load(path)).buffer.asUint8List();
      }
      // Camera output is a regular filesystem path — read it directly.
      // (Previously this used a 'file_access' MethodChannel that has no
      // native handler, so every real capture threw MissingPluginException
      // and inference failed.)
      return await File(path).readAsBytes();
    } catch (e) {
      debugPrint('[InferenceService] ⚠ Could not read image: $path — $e');
      return null;
    }
  }

  /// Generate a synthetic JPEG for testing when no real image is available.
  Uint8List _generateMockImageBytes() {
    final image = img.Image(width: 224, height: 224);
    img.fill(image, color: img.ColorRgb8(150, 80, 60));
    return Uint8List.fromList(img.encodeJpg(image));
  }
}
