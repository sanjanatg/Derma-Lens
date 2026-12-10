import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:dermalens_app/app_router.dart';
import 'package:dermalens_app/data/lesion_classes.dart';
import 'package:dermalens_app/providers/analysis_provider.dart';
import 'package:dermalens_app/providers/history_provider.dart';
import 'package:dermalens_app/theme/app_theme.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scans = ref.watch(historyProvider);
    final ready = ref.read(historyProvider.notifier).ready;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: FutureBuilder<void>(
          future: ready,
          builder: (context, snapshot) {
            final isLoading = snapshot.connectionState != ConnectionState.done;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
              children: [
                // ── Top app bar row ─────────────────────────────────────
                Row(
                  children: [
                    Semantics(
                      image: true,
                      label: 'DermaLens logo',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.asset(
                          'assets/AI Dermatology Leaf Lens.png',
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Good day 👋',
                              style: text.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              )),
                          Text('DermaLens Health Journal',
                              style: text.bodySmall?.copyWith(
                                  color: AppColors.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Profile & settings',
                      onPressed: () => context.go(AppRoutes.profile),
                      icon: const Icon(Icons.person_outline_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Stats row ────────────────────────────────────────────
                if (!isLoading)
                  _StatsRow(
                    totalScans: scans.length,
                    lastScanDaysAgo: scans.isEmpty
                        ? null
                        : DateTime.now()
                            .difference(scans.first.date)
                            .inDays,
                  ),
                if (!isLoading) const SizedBox(height: 20),

                // ── CTA hero card ────────────────────────────────────────
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF3B3028), Color(0xFF251D19)],
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Text(
                              'ON-DEVICE RESEARCH',
                              style: text.labelSmall?.copyWith(
                                color: AppColors.primaryFixed,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text('Ready to Scan?',
                              style: text.headlineMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              )),
                          const SizedBox(height: 8),
                          Text(
                            'Explore experimental model outputs with clear limits and educational sources.',
                            style: text.bodyMedium?.copyWith(
                              color: Colors.white.withValues(alpha: 0.80),
                            ),
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: () => context.go(AppRoutes.scan),
                            icon: const Icon(
                                Icons.center_focus_strong_rounded),
                            label: const Text('Start Scan'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primaryContainer,
                              foregroundColor: AppColors.onPrimaryContainer,
                              minimumSize: const Size.fromHeight(50),
                              shape: const StadiumBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Decorative glow blob
                    Positioned(
                      right: -20,
                      bottom: -20,
                      child: Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              AppColors.primary.withValues(alpha: 0.15),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 26),

                // ── Recent Scans ─────────────────────────────────────────
                Row(
                  children: [
                    Expanded(
                        child: Text('Recent Scans', style: text.titleLarge)),
                    TextButton(
                      onPressed: () => context.go(AppRoutes.history),
                      child: const Text('View All'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (isLoading)
                  const Center(child: CircularProgressIndicator())
                else if (scans.isEmpty)
                  const _EmptyLibrary()
                else ...[
                  ...scans.take(3).map((scan) {
                    final isMalignant = scan.predictedClassIndex >= 0 &&
                        scan.predictedClassIndex <= 3;
                    final label = scan.predictedClassIndex >= 0 &&
                            scan.predictedClassIndex < lesionClasses.length
                        ? lesionClasses[scan.predictedClassIndex].title
                        : 'No ranked output';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ScanHistoryCard(
                        scan: scan,
                        label: label,
                        isMalignant: isMalignant,
                        onTap: () {
                          ref
                              .read(analysisResultProvider.notifier)
                              .state = scan;
                          context.push(AppRoutes.results);
                        },
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 18),

                // ── Educational bento card ───────────────────────────────
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.secondaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text('LEARN',
                                  style: text.labelSmall?.copyWith(
                                    color: AppColors.onSecondaryContainer,
                                    letterSpacing: 1.4,
                                  )),
                            ),
                            const SizedBox(height: 8),
                            Text('ABCDEs of Skin Health',
                                style: text.titleLarge),
                            const SizedBox(height: 4),
                            Text(
                              'Understanding early warning signs of irregular spots.',
                              style: text.bodySmall?.copyWith(
                                  color: AppColors.onSurfaceVariant,
                                  height: 1.5),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                _ExploreChip(
                                  label: 'Lesion Guide',
                                  onTap: () =>
                                      context.go(AppRoutes.learn),
                                ),
                                const SizedBox(width: 8),
                                _ExploreChip(
                                  label: 'Symptom Log',
                                  onTap: () => context
                                      .push(AppRoutes.symptomNotes),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // ── Disclaimer banner ────────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAE6DC),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline,
                          color: AppColors.primary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'The model does not assess clinical risk. New or changing spots should be discussed with a qualified clinician.',
                          style: text.bodySmall?.copyWith(height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

}

// ─────────────────────────────────────────────────────────────────────────────
// Stats Row
// ─────────────────────────────────────────────────────────────────────────────
class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.totalScans, this.lastScanDaysAgo});

  final int totalScans;
  final int? lastScanDaysAgo;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final lastLabel = lastScanDaysAgo == null
        ? '—'
        : lastScanDaysAgo == 0
            ? 'Today'
            : '${lastScanDaysAgo}d';
    return Row(
      children: [
        _StatPill(label: 'Total Scans', value: '$totalScans'),
        const SizedBox(width: 10),
        _StatPill(label: 'Last Scan', value: lastLabel),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text('Find Clinician',
                    style: text.labelSmall
                        ?.copyWith(color: AppColors.onSurfaceVariant),
                    textAlign: TextAlign.center),
                const SizedBox(height: 2),
                const Icon(Icons.location_on_rounded,
                    color: AppColors.primary, size: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(label,
                style: text.labelSmall
                    ?.copyWith(color: AppColors.onSurfaceVariant),
                textAlign: TextAlign.center),
            const SizedBox(height: 2),
            Text(value,
                style: text.titleLarge?.copyWith(color: AppColors.primary),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Scan history card (rich Stitch style)
// ─────────────────────────────────────────────────────────────────────────────
class _ScanHistoryCard extends StatelessWidget {
  const _ScanHistoryCard({
    required this.scan,
    required this.label,
    required this.isMalignant,
    required this.onTap,
  });

  final dynamic scan;
  final String label;
  final bool isMalignant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cardColor = AppColors.chestnut;
    final badgeColor =
        isMalignant ? AppColors.malignant : AppColors.primary;
    final badgeLabel = isMalignant ? 'HIGH RISK' : 'BENIGN';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(
                File(scan.imagePath),
                width: 60,
                height: 60,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 60,
                  height: 60,
                  color: AppColors.surfaceContainerHighest,
                  child: const Icon(Icons.image_outlined,
                      color: Colors.white54),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: text.titleSmall
                          ?.copyWith(color: Colors.white)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(badgeLabel,
                            style: text.labelSmall?.copyWith(
                              color: Colors.white,
                              letterSpacing: 0.8,
                            )),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _formatDate(scan.date),
                          style: text.bodySmall?.copyWith(
                              color: Colors.white70),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white38),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) =>
      '${date.day}/${date.month}/${date.year}';
}

// ─────────────────────────────────────────────────────────────────────────────
// Explore chip
// ─────────────────────────────────────────────────────────────────────────────
class _ExploreChip extends StatelessWidget {
  const _ExploreChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.primaryContainer,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  )),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty state
// ─────────────────────────────────────────────────────────────────────────────
class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: AppColors.primaryFixed,
              child: const Icon(Icons.eco_rounded,
                  color: AppColors.onPrimaryContainer, size: 32),
            ),
            const SizedBox(height: 14),
            Text('No scans yet.',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text('Start your first scan to begin monitoring your skin health.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant),
                textAlign: TextAlign.center),
          ],
        ),
      );
}
