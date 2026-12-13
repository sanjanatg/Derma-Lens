import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/inference_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AnalysisResult — data object returned by InferenceService
// ─────────────────────────────────────────────────────────────────────────────

/// Holds the full output of one FairDermNet inference pass.
///
/// Key fields for UI and clinical display:
///   [label]            — top-1 class name
///   [confidence]       — top-1 softmax probability
///   [isMalignant]      — true if malignant probability >= [clinicalThreshold]
///   [malignantProb]    — sum of softmax probs for malignant classes 0–3
///   [allPredictions]   — map of all 8 class names → probability
///   [clinicalThreshold]— threshold used for the binary decision
class AnalysisResult {
  final String              label;
  final double              confidence;
  final Map<String, double> allPredictions;
  final String              imagePath;
  final DateTime            date;

  // Clinical decision fields
  final bool   isMalignant;
  final double malignantProb;
  final double clinicalThreshold;

  // Temporary OOD / uniform-skin guardrail (closed-set 8-class model has no "normal skin" class)
  final bool   noLesionDetected;
  final double lesionContrast;
  final double centerDelta;

  // Real on-device Grad-CAM & FairnessAttention Fitzpatrick outputs
  final Uint8List? croppedOriginalBytes;
  final Uint8List? gradCamOverlayBytes;
  final int?       fitzpatrickType; // 1..6 from FairnessAttention branch

  AnalysisResult({
    required this.label,
    required this.confidence,
    required this.allPredictions,
    required this.imagePath,
    required this.date,
    this.isMalignant          = false,
    this.malignantProb        = 0.0,
    this.clinicalThreshold    = 0.5,
    this.noLesionDetected     = false,
    this.lesionContrast       = 0.0,
    this.centerDelta          = 0.0,
    this.croppedOriginalBytes,
    this.gradCamOverlayBytes,
    this.fitzpatrickType,
  });

  /// True when malignancy probability is genuinely high (>= 50%), vs borderline screening flag.
  bool get isHighRisk => !noLesionDetected && malignantProb >= 0.50;

  /// True when above the 96%-sensitivity triage cutoff (0.1012) but below 50%.
  bool get isNeedsReview => !noLesionDetected && isMalignant && malignantProb < 0.50;

  /// Risk tier string for UI display.
  String get riskTier {
    if (noLesionDetected) return 'No distinct lesion detected';
    if (isHighRisk) return 'High risk — consult a dermatologist';
    if (isNeedsReview) return 'Needs review — above screening threshold';
    return 'Low risk';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Providers
// ─────────────────────────────────────────────────────────────────────────────

final analysisResultProvider = StateProvider<AnalysisResult?>((ref) => null);

final inferenceServiceProvider = Provider<InferenceService>((ref) {
  final svc = InferenceService();
  // Dispose when the provider is torn down (e.g. hot-restart in dev)
  ref.onDispose(svc.dispose);
  return svc;
});
