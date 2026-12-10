import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:dermalens_app/app_router.dart';
import 'package:dermalens_app/data/lesion_classes.dart';
import 'package:dermalens_app/models/analysis_result.dart';
import 'package:dermalens_app/providers/analysis_provider.dart';
import 'package:dermalens_app/providers/history_provider.dart';
import 'package:dermalens_app/services/pdf_report_service.dart';
import 'package:dermalens_app/theme/app_theme.dart';

class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key});

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  bool _saving = false;
  bool _saved = false;
  bool _exporting = false;
  bool _generatingMap = false;

  Future<void> _saveScan() async {
    final result = ref.read(analysisResultProvider);
    if (result == null || _saving || _saved) return;
    setState(() => _saving = true);
    try {
      final savedResult =
          await ref.read(historyProvider.notifier).addScan(result);
      await _deleteTemporaryFile(result.imagePath);
      if (result.sensitivityImagePath != null) {
        await _deleteTemporaryFile(result.sensitivityImagePath!);
      }
      if (!mounted) return;
      ref.read(analysisResultProvider.notifier).state = savedResult;
      setState(() => _saved = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Research scan saved on this device.')),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save this scan.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteTemporaryFile(String path) async {
    if (path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<void> _generateSensitivityMap() async {
    final result = ref.read(analysisResultProvider);
    if (result == null || _generatingMap || result.imagePath.isEmpty) return;
    setState(() => _generatingMap = true);
    try {
      final path = await ref
          .read(inferenceServiceProvider)
          .generateOcclusionSensitivityMap(
            result.imagePath,
            result.predictedClassIndex,
          );
      if (!mounted) return;
      if (path == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Masking image areas did not produce a stable sensitivity map.',
            ),
          ),
        );
      } else {
        ref.read(analysisResultProvider.notifier).state =
            result.copyWith(sensitivityImagePath: path);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not create the sensitivity map.')),
        );
      }
    } finally {
      if (mounted) setState(() => _generatingMap = false);
    }
  }

  Future<void> _exportReport() async {
    final result = ref.read(analysisResultProvider);
    if (result == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      await const PdfReportService().shareAnalysisReport(result);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not create the PDF report.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(analysisResultProvider);
    if (result == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Analysis result')),
        body: Center(
          child: FilledButton(
            onPressed: () => context.go(AppRoutes.scan),
            child: const Text('Start a scan'),
          ),
        ),
      );
    }

    final savedRecord = result.imagePath.isNotEmpty &&
        ref
            .watch(historyProvider)
            .any((item) => item.imagePath == result.imagePath);
    final ranking = List<int>.generate(
      result.scores.length.clamp(0, lesionClasses.length),
      (index) => index,
    )..sort((a, b) => result.scores[b].compareTo(result.scores[a]));
    final topClasses = ranking.take(5).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Research result'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go(AppRoutes.home),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            _ResultImage(result: result),
            if (result.focusRegion != null) ...[
              const SizedBox(height: 8),
              Text(
                'The frame marks the area you selected manually. The model does not detect or segment a lesion.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppColors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 20),
            const _ResearchNotice(),
            const SizedBox(height: 20),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Experimental model output'),
              subtitle: const Text('May look arbitrary; not a diagnosis'),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'The model cannot tell whether this photo contains a lesion. Its scores are uncalibrated and had no reliable ranking signal in the evaluated darker skin-tone group. Treat the order and percentages as arbitrary model behavior, not disease likelihood.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                          height: 1.45,
                        ),
                  ),
                ),
                if (topClasses.isEmpty)
                  const Text('No readable model scores were returned.')
                else
                  ...topClasses.asMap().entries.map(
                        (entry) => _ScoreCard(
                          rank: entry.key + 1,
                          info: lesionClasses[entry.value],
                          score: result.scores[entry.value],
                        ),
                      ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('About these dataset labels',
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                ...topClasses
                    .map((index) => _ClassInfoCard(info: lesionClasses[index])),
              ],
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Experimental image sensitivity'),
              subtitle: const Text('Not Grad-CAM or lesion detection'),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'This overlay shows how model scores changed when coarse image patches were masked. It can highlight irrelevant image features and does not identify a spot.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.onSurfaceVariant,
                          height: 1.45,
                        ),
                  ),
                ),
                if (result.sensitivityImagePath != null &&
                    File(result.sensitivityImagePath!).existsSync()) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.file(
                      File(result.sensitivityImagePath!),
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                      'Redder areas caused a larger score change when masked.'),
                ] else
                  FilledButton.tonalIcon(
                    onPressed: _generatingMap ? null : _generateSensitivityMap,
                    icon: _generatingMap
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.local_fire_department_outlined),
                    label: Text(
                      _generatingMap
                          ? 'Building map on this device…'
                          : 'Generate exploratory map',
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const _CareDisclaimer(),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _exporting ? null : _exportReport,
              icon: _exporting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined),
              label: Text(_exporting ? 'Preparing PDF…' : 'Export PDF report'),
            ),
            if (!savedRecord) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _saving || _saved ? null : _saveScan,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(_saved ? Icons.check_rounded : Icons.save_outlined),
                label:
                    Text(_saved ? 'Saved on this device' : 'Save to history'),
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.go(AppRoutes.scan),
              child: const Text('Start a new scan'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultImage extends StatelessWidget {
  const _ResultImage({required this.result});

  final AnalysisResult result;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: AspectRatio(
          aspectRatio: 0.80,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.file(
                File(result.imagePath),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => ColoredBox(
                  color: AppColors.surfaceContainerHigh,
                  child: const Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
              if (result.focusRegion case final region?)
                CustomPaint(painter: _RegionPainter(region: region)),
            ],
          ),
        ),
      );
}

class _RegionPainter extends CustomPainter {
  const _RegionPainter({required this.region});

  final List<double> region;

  @override
  void paint(Canvas canvas, Size size) {
    if (region.length < 4) return;
    final rect = Rect.fromLTRB(
      region[0] * size.width,
      region[1] * size.height,
      region[2] * size.width,
      region[3] * size.height,
    );
    final paint = Paint()
      ..color = const Color(0xFFE5EDC2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(18)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_RegionPainter oldDelegate) =>
      oldDelegate.region != region;
}

class _ResearchNotice extends StatelessWidget {
  const _ResearchNotice();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.primaryFixed.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Research output only. In the held-out DDI evaluation, the model had no reliable malignancy-ranking signal for FST V-VI (AUC 0.484; 95% CI 0.382-0.585; n=207). Capture style also affected outputs. This score cannot tell whether a spot is benign or cancerous.',
        ),
      );
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.rank,
    required this.info,
    required this.score,
  });

  final int rank;
  final LesionClassInfo info;
  final double score;

  @override
  Widget build(BuildContext context) {
    final safeScore = score.isFinite ? score.clamp(0.0, 1.0) : 0.0;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: AppColors.primaryFixed,
                  child: Text('$rank'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(info.title,
                      style: Theme.of(context).textTheme.titleSmall),
                ),
                Text('${(safeScore * 100).toStringAsFixed(1)}%',
                    style: Theme.of(context).textTheme.labelLarge),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: safeScore,
                minHeight: 6,
                backgroundColor: AppColors.surfaceContainerHigh,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClassInfoCard extends StatelessWidget {
  const _ClassInfoCard({required this.info});

  final LesionClassInfo info;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ExpansionTile(
          title: Text(info.title),
          subtitle: const Text('Educational label context'),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(info.description),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(info.sourceUrl),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(info.sourceName),
              ),
            ),
          ],
        ),
      );
}

class _CareDisclaimer extends StatelessWidget {
  const _CareDisclaimer();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          'This report is not a diagnosis or treatment recommendation. A visual model cannot rule out skin cancer. Contact a qualified clinician about a new, changing, itchy, painful, or bleeding spot.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.45),
        ),
      );
}
