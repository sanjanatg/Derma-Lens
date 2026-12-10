import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dermalens_app/models/analysis_result.dart';
import 'package:dermalens_app/services/inference_service.dart';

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
