import 'dart:convert';

class AnalysisResult {
  const AnalysisResult({
    required this.imagePath,
    required this.date,
    required this.scores,
    @Deprecated('Retained only to read older saved history records.')
    required this.isMalignant,
    required this.predictedClassIndex,
    this.focusRegion,
    this.sensitivityImagePath,
  });

  final String imagePath;
  final DateTime date;
  final List<double> scores;

  /// Legacy field. It is never shown as a risk assessment.
  final bool isMalignant;
  final int predictedClassIndex;

  /// Normalized [left, top, right, bottom] of the user's manual focus guide.
  final List<double>? focusRegion;

  /// Optional on-device occlusion sensitivity image. This is not Grad-CAM.
  final String? sensitivityImagePath;

  AnalysisResult copyWith({
    String? imagePath,
    List<double>? focusRegion,
    String? sensitivityImagePath,
    bool clearSensitivityImagePath = false,
  }) =>
      AnalysisResult(
        imagePath: imagePath ?? this.imagePath,
        date: date,
        scores: scores,
        isMalignant: isMalignant,
        predictedClassIndex: predictedClassIndex,
        focusRegion: focusRegion ?? this.focusRegion,
        sensitivityImagePath: clearSensitivityImagePath
            ? null
            : sensitivityImagePath ?? this.sensitivityImagePath,
      );

  Map<String, Object?> toJson() => {
        'imagePath': imagePath,
        'date': date.toIso8601String(),
        'scores': scores,
        'isMalignant': isMalignant,
        'predictedClassIndex': predictedClassIndex,
        'focusRegion': focusRegion,
        'sensitivityImagePath': sensitivityImagePath,
      };

  factory AnalysisResult.fromJson(Map<String, dynamic> json) => AnalysisResult(
        imagePath: json['imagePath'] as String? ?? '',
        date:
            DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
        scores: (json['scores'] as List<dynamic>?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            List.filled(8, 0.0),
        isMalignant: json['isMalignant'] as bool? ?? false,
        predictedClassIndex: json['predictedClassIndex'] as int? ?? -1,
        focusRegion: (json['focusRegion'] as List<dynamic>?)
            ?.map((value) => (value as num).toDouble())
            .toList(),
        sensitivityImagePath: json['sensitivityImagePath'] as String?,
      );

  static String encodeList(List<AnalysisResult> results) =>
      jsonEncode(results.map((result) => result.toJson()).toList());

  static List<AnalysisResult> decodeList(String encoded) =>
      (jsonDecode(encoded) as List<dynamic>)
          .map((item) => AnalysisResult.fromJson(item as Map<String, dynamic>))
          .toList();
}
