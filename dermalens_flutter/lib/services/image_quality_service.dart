import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class ImageQualityReport {
  const ImageQualityReport({required this.issues});

  final List<String> issues;
  bool get isUsable => issues.isEmpty;
}

/// Checks only basic technical image properties. It cannot determine whether
/// an image is medically suitable or within the model's training domain.
class ImageQualityService {
  const ImageQualityService();

  Future<ImageQualityReport> inspectFile(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      return inspectBytes(bytes);
    } catch (_) {
      return const ImageQualityReport(
          issues: ['The image could not be opened. Please retake it.']);
    }
  }

  @visibleForTesting
  ImageQualityReport inspectBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return const ImageQualityReport(
          issues: ['The image format could not be read.']);
    }

    final issues = <String>[];
    if (decoded.width < 320 || decoded.height < 320) {
      issues.add('Use an image at least 320 × 320 pixels.');
    }

    var totalBrightness = 0.0;
    var darkPixels = 0;
    var brightPixels = 0;
    var samples = 0;
    final strideX = (decoded.width / 96).ceil().clamp(1, decoded.width).toInt();
    final strideY =
        (decoded.height / 96).ceil().clamp(1, decoded.height).toInt();
    for (var y = 0; y < decoded.height; y += strideY) {
      for (var x = 0; x < decoded.width; x += strideX) {
        final pixel = decoded.getPixel(x, y);
        final luminance =
            0.2126 * pixel.r + 0.7152 * pixel.g + 0.0722 * pixel.b;
        totalBrightness += luminance;
        if (luminance < 8) darkPixels++;
        if (luminance > 248) brightPixels++;
        samples++;
      }
    }

    final average = totalBrightness / samples;
    if (average < 32 || average > 225) {
      issues
          .add('The image looks too dark or too bright. Adjust the lighting.');
    }
    if (darkPixels / samples > 0.55 || brightPixels / samples > 0.55) {
      issues.add('Large parts of the image are underexposed or washed out.');
    }

    // A sampled Laplacian variance catches uniformly blurred/flat captures.
    // This is a conservative technical check, not a clinical quality score.
    final gray = img.grayscale(img.copyResize(decoded, width: 96, height: 96));
    var laplacianSum = 0.0;
    var laplacianSquaredSum = 0.0;
    var laplacianSamples = 0;
    for (var y = 1; y < gray.height - 1; y++) {
      for (var x = 1; x < gray.width - 1; x++) {
        final center = gray.getPixel(x, y).r.toDouble();
        final laplacian = 4 * center -
            gray.getPixel(x - 1, y).r.toDouble() -
            gray.getPixel(x + 1, y).r.toDouble() -
            gray.getPixel(x, y - 1).r.toDouble() -
            gray.getPixel(x, y + 1).r.toDouble();
        laplacianSum += laplacian;
        laplacianSquaredSum += laplacian * laplacian;
        laplacianSamples++;
      }
    }
    final mean = laplacianSum / laplacianSamples;
    final variance = laplacianSquaredSum / laplacianSamples - mean * mean;
    if (variance < 10) {
      issues.add(
          'The image may be out of focus. Retake it with the lesion sharp.');
    }

    return ImageQualityReport(issues: issues);
  }
}
