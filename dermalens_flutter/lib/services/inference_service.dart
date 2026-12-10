import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/analysis_result.dart';

const int _inputSize = 224;
const int _numClasses = 8;
const String _modelAsset = 'assets/fairdermnet_int8.tflite';

/// SHA-256 for the bundled model exported from commit fb1d9f9.
/// Update only alongside a new reviewed model and its parity baseline.
const String bundledModelSha256 =
    '9b12dda46370f4451c5e26ff85e3172e1f5db2f90f65f4a1b357cf19682f72ba';

const List<double> _mean = [0.485, 0.456, 0.406];
const List<double> _std = [0.229, 0.224, 0.225];

class InferenceService {
  Interpreter? _interpreter;
  bool _isLoaded = false;

  bool get isLoaded => _isLoaded;

  Future<void> loadModel() async {
    if (_isLoaded) return;

    final modelBytes =
        (await rootBundle.load(_modelAsset)).buffer.asUint8List();
    final actualHash = sha256.convert(modelBytes).toString();
    if (actualHash != bundledModelSha256) {
      throw StateError(
          'Bundled model checksum mismatch. Expected $bundledModelSha256, got $actualHash.');
    }

    final interpreter = await Interpreter.fromAsset(
      _modelAsset,
      options: InterpreterOptions()..threads = 4,
    );
    interpreter.allocateTensors();
    final inputShape = interpreter.getInputTensors().first.shape;
    final outputShape = interpreter.getOutputTensors().first.shape;
    if (!listEquals(inputShape, const [1, 3, _inputSize, _inputSize]) ||
        !listEquals(outputShape, const [1, _numClasses])) {
      interpreter.close();
      throw StateError(
          'Unexpected model tensor shapes: input $inputShape, output $outputShape.');
    }
    _interpreter = interpreter;
    _isLoaded = true;
  }

  /// Returns uncalibrated, relative model scores for research display only.
  /// These scores are not a clinical risk assessment or diagnosis.
  Future<AnalysisResult?> runInference(String imagePath) async {
    try {
      if (!_isLoaded) await loadModel();
      final rawOutput = await _runModel(imagePath);
      if (rawOutput == null ||
          rawOutput.length != _numClasses ||
          rawOutput.any((value) => !value.isFinite)) {
        return null;
      }

      final scores = _softmax(rawOutput);
      int maxIdx = 0;
      double maxScore = -1.0;
      for (int i = 0; i < scores.length; i++) {
        if (scores[i] > maxScore) {
          maxScore = scores[i];
          maxIdx = i;
        }
      }

      return AnalysisResult(
        imagePath: imagePath,
        date: DateTime.now(),
        scores: scores,
        // Keep the legacy field false. No malignancy grouping is supported.
        isMalignant: false,
        predictedClassIndex: maxIdx,
      );
    } catch (error, stackTrace) {
      debugPrint('[InferenceService] Inference failed: $error');
      debugPrint('$stackTrace');
      return null;
    }
  }

  /// Numerical stable softmax implementation.
  List<double> _softmax(List<double> logits) {
    final maxLogit = logits.reduce(math.max);
    final exps = logits.map((logit) => math.exp(logit - maxLogit)).toList();
    final sumExps = exps.reduce((a, b) => a + b);
    return exps.map((exp) => exp / sumExps).toList();
  }

  /// Exposes raw outputs only to integration tests for pinned parity checks.
  @visibleForTesting
  Future<List<double>?> runOutputForTesting(String imagePath) async {
    if (!_isLoaded) await loadModel();
    return _runModel(imagePath);
  }

  /// Generates a perturbation-based sensitivity overlay for one output class.
  /// This is intentionally not called Grad-CAM: the deployed TFLite model does
  /// not expose gradients or an activation tensor. A null result means masking
  /// patches did not produce a stable enough score change to draw a map.
  Future<String?> generateOcclusionSensitivityMap(
    String imagePath,
    int classIndex,
  ) async {
    if (classIndex < 0 || classIndex >= _numClasses) return null;
    try {
      final imageBytes = await _readImageBytes(imagePath);
      if (imageBytes == null) return null;
      final modelBytes =
          (await rootBundle.load(_modelAsset)).buffer.asUint8List();
      final result = await compute<Map<String, Object>, Map<String, Object>>(
        _buildOcclusionMap,
        <String, Object>{
          'model': modelBytes,
          'image': imageBytes,
          'classIndex': classIndex,
        },
        debugLabel: 'dermalens-occlusion-map',
      );
      final png = result['png'];
      if (result['hasSignal'] != true || png is! Uint8List) return null;
      final directory = await getTemporaryDirectory();
      final output = File(
          '${directory.path}/dermalens_sensitivity_${DateTime.now().microsecondsSinceEpoch}.png');
      await output.writeAsBytes(png, flush: true);
      return output.path;
    } catch (error, stackTrace) {
      debugPrint('[InferenceService] Sensitivity map failed: $error');
      debugPrint('$stackTrace');
      return null;
    }
  }

  Future<List<double>?> _runModel(String imagePath) async {
    final interpreter = _interpreter;
    if (interpreter == null) return null;
    final bytes = await _readImageBytes(imagePath);
    if (bytes == null) return null;
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final resized =
        img.copyResize(decoded, width: _inputSize, height: _inputSize);
    final input = _buildNchwInput(resized);
    final output = List.generate(1, (_) => List<double>.filled(_numClasses, 0));
    interpreter.run(input, output);
    return output.single;
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isLoaded = false;
  }

  List<List<List<List<double>>>> _buildNchwInput(img.Image image) {
    final input = List.generate(
      1,
      (_) => List.generate(
        3,
        (_) => List.generate(
            _inputSize, (_) => List<double>.filled(_inputSize, 0)),
      ),
    );
    for (var y = 0; y < _inputSize; y++) {
      for (var x = 0; x < _inputSize; x++) {
        final pixel = image.getPixel(x, y);
        // Normalize 0-255 to 0-1, then apply ImageNet stats.
        final channels = [pixel.r / 255.0, pixel.g / 255.0, pixel.b / 255.0];
        for (var channel = 0; channel < 3; channel++) {
          input[0][channel][y][x] =
              (channels[channel] - _mean[channel]) / _std[channel];
        }
      }
    }
    return input;
  }

  Future<Uint8List?> _readImageBytes(String path) async {
    try {
      if (path.startsWith('assets/')) {
        return (await rootBundle.load(path)).buffer.asUint8List();
      }
      final file = File(path);
      if (await file.exists()) return await file.readAsBytes();
      return null;
    } catch (error) {
      debugPrint('[InferenceService] Could not read image: $error');
      return null;
    }
  }
}

/// Worker-isolate implementation. It masks a 5x5 grid, reruns the model, and
/// visualizes the change in the selected raw class score. It is not a lesion
/// detector and should not be described as Grad-CAM.
Map<String, Object> _buildOcclusionMap(Map<String, Object> arguments) {
  final modelBytes = arguments['model'] as Uint8List;
  final imageBytes = arguments['image'] as Uint8List;
  final targetClass = arguments['classIndex'] as int;
  final source = img.decodeImage(imageBytes);
  if (source == null) return <String, Object>{'hasSignal': false};

  final interpreter = Interpreter.fromBuffer(
    modelBytes,
    options: InterpreterOptions()..threads = 2,
  );
  try {
    interpreter.allocateTensors();
    final baseImage =
        img.copyResize(source, width: _inputSize, height: _inputSize);
    final baseline = _runInterpreter(interpreter, baseImage);
    const gridSize = 5;
    final changes = List.generate(
      gridSize,
      (_) => List<double>.filled(gridSize, 0),
    );
    var largestChange = 0.0;

    var averageRed = 0.0;
    var averageGreen = 0.0;
    var averageBlue = 0.0;
    for (var y = 0; y < baseImage.height; y += 8) {
      for (var x = 0; x < baseImage.width; x += 8) {
        final pixel = baseImage.getPixel(x, y);
        averageRed += pixel.r;
        averageGreen += pixel.g;
        averageBlue += pixel.b;
      }
    }
    const sampleCount = 28 * 28;
    averageRed /= sampleCount;
    averageGreen /= sampleCount;
    averageBlue /= sampleCount;

    for (var row = 0; row < gridSize; row++) {
      for (var column = 0; column < gridSize; column++) {
        final masked = img.Image.from(baseImage);
        final left = (column * _inputSize / gridSize).floor();
        final top = (row * _inputSize / gridSize).floor();
        final right = ((column + 1) * _inputSize / gridSize).ceil();
        final bottom = ((row + 1) * _inputSize / gridSize).ceil();
        for (var y = top; y < bottom; y++) {
          for (var x = left; x < right; x++) {
            masked.setPixelRgba(
              x,
              y,
              averageRed.round(),
              averageGreen.round(),
              averageBlue.round(),
              255,
            );
          }
        }
        final changed = _runInterpreter(interpreter, masked);
        final scoreDrop =
            math.max(0.0, baseline[targetClass] - changed[targetClass]);
        changes[row][column] = scoreDrop;
        largestChange = math.max(largestChange, scoreDrop);
      }
    }

    if (largestChange < 0.0001) {
      return <String, Object>{'hasSignal': false};
    }

    final lowResolution = img.Image(width: gridSize, height: gridSize);
    for (var row = 0; row < gridSize; row++) {
      for (var column = 0; column < gridSize; column++) {
        final value = (changes[row][column] / largestChange).clamp(0.0, 1.0);
        lowResolution.setPixelRgba(
          column,
          row,
          (245 * value).round(),
          (60 * (1 - value)).round(),
          (245 * (1 - value)).round(),
          255,
        );
      }
    }
    final heatmap = img.copyResize(
      lowResolution,
      width: source.width,
      height: source.height,
      interpolation: img.Interpolation.linear,
    );
    final overlay = img.Image.from(source);
    for (var y = 0; y < source.height; y++) {
      for (var x = 0; x < source.width; x++) {
        final base = source.getPixel(x, y);
        final heat = heatmap.getPixel(x, y);
        const alpha = 0.44;
        overlay.setPixelRgba(
          x,
          y,
          (base.r * (1 - alpha) + heat.r * alpha).round(),
          (base.g * (1 - alpha) + heat.g * alpha).round(),
          (base.b * (1 - alpha) + heat.b * alpha).round(),
          255,
        );
      }
    }
    return <String, Object>{
      'hasSignal': true,
      'png': Uint8List.fromList(img.encodePng(overlay)),
    };
  } finally {
    interpreter.close();
  }
}

List<double> _runInterpreter(Interpreter interpreter, img.Image image) {
  final input = List.generate(
    1,
    (_) => List.generate(
      3,
      (_) => List.generate(
        _inputSize,
        (_) => List<double>.filled(_inputSize, 0),
      ),
    ),
  );
  for (var y = 0; y < _inputSize; y++) {
    for (var x = 0; x < _inputSize; x++) {
      final pixel = image.getPixel(x, y);
      final channels = [pixel.r / 255.0, pixel.g / 255.0, pixel.b / 255.0];
      for (var channel = 0; channel < 3; channel++) {
        input[0][channel][y][x] =
            (channels[channel] - _mean[channel]) / _std[channel];
      }
    }
  }
  final output = <List<double>>[List<double>.filled(_numClasses, 0)];
  interpreter.run(input, output);
  return output.single;
}
