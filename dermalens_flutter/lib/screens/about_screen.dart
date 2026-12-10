import 'package:flutter/material.dart';

import 'package:dermalens_app/theme/app_theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About DermaLens')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          // ── Hero section ───────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF3B3028), Color(0xFF251D19)],
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.science_outlined,
                    size: 36, color: AppColors.primaryFixed),
                const SizedBox(height: 14),
                Text('DermaLens',
                    style:
                        text.headlineMedium?.copyWith(color: Colors.white)),
                const SizedBox(height: 6),
                Text('Academic research prototype',
                    style:
                        text.bodyMedium?.copyWith(color: Colors.white70)),
                const SizedBox(height: 20),
                // ── Stat badge pills (8-class taxonomy — CORRECT per GEMINI.md) ──
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: const [
                    _HeroBadge(
                        icon: Icons.layers_outlined,
                        label: '8 Lesion Classes'),
                    _HeroBadge(
                        icon: Icons.phone_android_outlined,
                        label: 'On-Device'),
                    _HeroBadge(
                        icon: Icons.science_outlined,
                        label: 'Research Only'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'DermaLens explores an 8-class skin-lesion image model. It is not a medical device, diagnostic service, or substitute for professional care. No clinical or ethics approval is asserted by this app.',
            style: text.bodyMedium?.copyWith(height: 1.5),
          ),
          const SizedBox(height: 22),
          const _InfoCard(
            title: 'Important model limitations',
            body:
                'In the project\u2019s held-out DDI evaluation, the FST V\u2013VI subset had a malignancy-ranking AUC of 0.484 (95\u00a0CI 0.382\u20130.585; n=207). Image-capture modality also influenced model outputs. The app displays only experimental relative model scores; they are not calibrated probabilities, diagnoses, or risk levels.',
          ),
          const SizedBox(height: 12),
          const _InfoCard(
            title: 'How images are handled',
            body:
                'The camera first writes a temporary capture in app-managed temporary storage. Retaking or discarding a capture removes that temporary file. It is copied to this app\u2019s private saved_scans folder only when you choose Save, and remains there until you delete it, use Delete all, or clear app data. Scan images are excluded from Android backup and iOS backup. The scan workflow does not upload images; clinician map searches open an external map service only when you request them.',
          ),
          const SizedBox(height: 12),
          const _InfoCard(
            title: 'Input limits',
            body:
                'The app cannot reliably detect every unsupported or out-of-distribution image, and it has no validated abstention threshold. The camera workflow accepts ordinary camera photos only; dermoscopic images and other image types are unsupported. Even an image that passes technical checks may be unsuitable. The manual focus frame is not automatic lesion detection.',
          ),
          const SizedBox(height: 12),
          const _InfoCard(
            title: 'Ethics and language status',
            body:
                'This prototype does not assert ethics approval or a public study consent protocol. Hindi and Kannada translations are partial and have not been reviewed by fluent clinical speakers; English is the complete interface language.',
          ),
          const SizedBox(height: 12),
          const _InfoCard(
            title: 'No unsupported promises',
            body:
                'DermaLens does not claim HIPAA compliance, encryption of saved images, fairness correction at inference, or Grad-CAM explanations. The optional occlusion sensitivity overlay is not a Grad-CAM map, lesion segmentation, or clinical evidence. Basic photo checks only flag unreadable, low-resolution, poorly lit, or likely out-of-focus captures.',
          ),
        ],
      ),
    );
  }
}

class _HeroBadge extends StatelessWidget {
  const _HeroBadge({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: AppColors.primaryFixed),
            const SizedBox(width: 6),
            Text(label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                )),
          ],
        ),
      );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(body,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(height: 1.5)),
            ],
          ),
        ),
      );
}
