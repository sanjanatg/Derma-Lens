import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../data/lesion_classes.dart';
import '../models/analysis_result.dart';

class PdfReportService {
  const PdfReportService();

  Future<void> shareAnalysisReport(AnalysisResult result) async {
    final imageBytes = await _readImage(result.imagePath);
    final regionImage = imageBytes == null || result.focusRegion == null
        ? null
        : _markSelectedArea(imageBytes, result.focusRegion!);
    final sensitivityBytes = result.sensitivityImagePath == null
        ? null
        : await _readImage(result.sensitivityImagePath!);
    final document = pw.Document(
      title: 'DermaLens research image report',
      author: 'DermaLens research prototype',
      subject: 'Experimental on-device model output',
    );

    final ranked = List<int>.generate(
      result.scores.length.clamp(0, lesionClasses.length),
      (index) => index,
    )..sort((a, b) => result.scores[b].compareTo(result.scores[a]));
    final topClasses = ranked.take(5).toList();
    final date = result.date.toLocal();
    final dateLabel =
        '${date.year}-${_twoDigits(date.month)}-${_twoDigits(date.day)} ${_twoDigits(date.hour)}:${_twoDigits(date.minute)}';

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (_) => pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 18),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'DERMALENS  /  RESEARCH JOURNAL',
                style: pw.TextStyle(
                  fontSize: 9,
                  color: PdfColor.fromHex('#5A6241'),
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(dateLabel, style: const pw.TextStyle(fontSize: 9)),
            ],
          ),
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 18),
          child: pw.Text(
            'Research prototype - not a diagnosis - ${context.pageNumber}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ),
        build: (_) => [
          pw.Text(
            'Image analysis summary',
            style: pw.TextStyle(
              fontSize: 24,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#1C1C18'),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'A private, user-requested export of this on-device research run.',
            style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey800),
          ),
          pw.SizedBox(height: 18),
          if (regionImage != null)
            _imagePanel(
                regionImage, 'Original capture with your manual area guide')
          else if (imageBytes != null)
            _imagePanel(imageBytes, 'Original capture'),
          if (result.focusRegion != null)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text(
                'The outlined area was placed by the user. It is not an automatic lesion detection or segmentation.',
                style:
                    const pw.TextStyle(fontSize: 9, color: PdfColors.grey800),
              ),
            ),
          pw.SizedBox(height: 18),
          pw.Container(
            padding: const pw.EdgeInsets.all(13),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F1EEE7'),
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Research interpretation',
                  style: pw.TextStyle(
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'Scores below are uncalibrated relative model outputs. They are not probabilities, a malignancy assessment, or a diagnosis. The model had no reliable malignancy-ranking signal for FST V-VI in the held-out DDI evaluation (AUC 0.484; 95% CI 0.382-0.585; n=207). Capture modality also affected outputs.',
                  style: const pw.TextStyle(fontSize: 10, lineSpacing: 3),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Top model outputs',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          if (topClasses.isEmpty)
            pw.Text('No readable model scores were returned.')
          else
            ...topClasses.asMap().entries.map((entry) {
              final info = lesionClasses[entry.value];
              final score = result.scores[entry.value];
              final safeScore = score.isFinite ? score : 0.0;
              return pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 9),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
                  ),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(
                      width: 28,
                      child: pw.Text('${entry.key + 1}.'),
                    ),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            info.title,
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                          ),
                          pw.SizedBox(height: 3),
                          pw.Text(info.description,
                              style: const pw.TextStyle(fontSize: 9)),
                          pw.SizedBox(height: 3),
                          pw.UrlLink(
                            destination: info.sourceUrl,
                            child: pw.Text(
                              'Source: ${info.sourceName}',
                              style: pw.TextStyle(
                                fontSize: 8,
                                color: PdfColor.fromHex('#5A6241'),
                                decoration: pw.TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 10),
                    pw.Text('${(safeScore * 100).toStringAsFixed(1)}%'),
                  ],
                ),
              );
            }),
          pw.SizedBox(height: 4),
          pw.Text(
            'The displayed percentages are normalized model scores only; they are not calibrated confidence values or patient-level risks.',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Image sensitivity map',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (sensitivityBytes != null) ...[
            _imagePanel(
                sensitivityBytes, 'Exploratory occlusion sensitivity overlay'),
            pw.SizedBox(height: 6),
            pw.Text(
              'This is not Grad-CAM. It visualizes score changes when coarse patches are masked. It is not lesion localization or clinical evidence.',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800),
            ),
          ] else
            pw.Text(
              'No sensitivity map was generated for this run. The deployed model does not expose the gradients required for true Grad-CAM.',
              style: const pw.TextStyle(fontSize: 10),
            ),
          pw.SizedBox(height: 18),
          pw.Container(
            padding: const pw.EdgeInsets.all(13),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#FCF9F2'),
              borderRadius: pw.BorderRadius.circular(12),
              border: pw.Border.all(color: PdfColor.fromHex('#C7C7BB')),
            ),
            child: pw.Text(
              'This research report is not a diagnosis or treatment recommendation. A visual model cannot rule out skin cancer. If a spot is new, changing, itchy, painful, or bleeding, contact a qualified clinician. Sharing this PDF sends its contents to the app you choose in the share sheet.',
              style: const pw.TextStyle(fontSize: 10, lineSpacing: 3),
            ),
          ),
        ],
      ),
    );

    await Printing.sharePdf(
      bytes: await document.save(),
      filename: 'dermalens-research-${_dateToken(date)}.pdf',
      subject: 'DermaLens research image report',
      body: 'On-device research output; not a medical diagnosis.',
    );
  }

  Future<Uint8List?> _readImage(String path) async {
    try {
      final file = File(path);
      if (path.isEmpty || !await file.exists()) return null;
      return await file.readAsBytes();
    } catch (error) {
      debugPrint('[PdfReportService] Could not read image: $error');
      return null;
    }
  }

  Uint8List _markSelectedArea(Uint8List bytes, List<double> region) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null || region.length < 4) return bytes;
    final x1 = (region[0].clamp(0.0, 1.0) * decoded.width).round();
    final y1 = (region[1].clamp(0.0, 1.0) * decoded.height).round();
    final x2 = (region[2].clamp(0.0, 1.0) * decoded.width).round();
    final y2 = (region[3].clamp(0.0, 1.0) * decoded.height).round();
    img.drawRect(
      decoded,
      x1: x1,
      y1: y1,
      x2: x2,
      y2: y2,
      color: img.ColorRgb8(229, 237, 194),
      thickness: math.max(2, decoded.width ~/ 240).toInt(),
    );
    return Uint8List.fromList(img.encodeJpg(decoded, quality: 88));
  }

  pw.Widget _imagePanel(Uint8List bytes, String label) {
    final image = pw.MemoryImage(bytes);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.ClipRRect(
          horizontalRadius: 12,
          verticalRadius: 12,
          child: pw.Image(image, height: 235, fit: pw.BoxFit.contain),
        ),
        pw.SizedBox(height: 5),
        pw.Text(label,
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
      ],
    );
  }

  String _twoDigits(int value) => value.toString().padLeft(2, '0');

  String _dateToken(DateTime date) =>
      '${date.year}${_twoDigits(date.month)}${_twoDigits(date.day)}_${_twoDigits(date.hour)}${_twoDigits(date.minute)}';
}
