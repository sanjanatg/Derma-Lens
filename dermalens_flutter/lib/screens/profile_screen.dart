import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:dermalens_app/app_router.dart';
import 'package:dermalens_app/providers/history_provider.dart';
import 'package:dermalens_app/theme/app_theme.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scans = ref.watch(historyProvider);
    final text = Theme.of(context).textTheme;
    final totalScans = scans.length;
    final malignantCount =
        scans.where((s) => s.predictedClassIndex >= 0 && s.predictedClassIndex <= 3).length;
    final benignCount =
        scans.where((s) => s.predictedClassIndex >= 4 && s.predictedClassIndex <= 7).length;

    // Streak: days in a row up to today with at least one scan
    final streak = _computeStreak(scans.map((s) => s.date).toList());

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
          children: [
            // ── Header ────────────────────────────────────────────────
            Text('Your Skin Health', style: text.headlineMedium),
            const SizedBox(height: 20),

            // ── Streak hero card ──────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainer,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: AppColors.primaryContainer, width: 5),
                      color: AppColors.surfaceContainerLowest,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('🔥', style: TextStyle(fontSize: 28)),
                        Text('$streak Day',
                            style: text.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        Text('Streak',
                            style: text.labelSmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                              letterSpacing: 1.2,
                            )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Keep the momentum',
                      style:
                          text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    'Regular monitoring helps you catch changes over time.',
                    style: text.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant, height: 1.5),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Stats pills ───────────────────────────────────────────
            Row(
              children: [
                _StatPill(
                    label: 'Total Scans',
                    value: '$totalScans',
                    color: AppColors.onSurface),
                const SizedBox(width: 10),
                _StatPill(
                    label: 'Malignant Flags',
                    value: '$malignantCount',
                    color: AppColors.malignant),
                const SizedBox(width: 10),
                _StatPill(
                    label: 'Benign Results',
                    value: '$benignCount',
                    color: AppColors.primary),
              ],
            ),
            const SizedBox(height: 24),

            // ── Actions ───────────────────────────────────────────────
            Text('Actions', style: text.titleLarge),
            const SizedBox(height: 10),
            _ProfileAction(
              icon: Icons.history_rounded,
              title: 'Scan History',
              subtitle: 'View or remove scans stored on this device',
              onTap: () => context.push(AppRoutes.history),
            ),
            _ProfileAction(
              icon: Icons.location_on_outlined,
              title: 'Find a Dermatologist',
              subtitle: 'Open a map search when you choose',
              onTap: () => context.push(AppRoutes.clinicians),
            ),
            _ProfileAction(
              icon: Icons.info_outline_rounded,
              title: 'About & Limitations',
              subtitle: 'Research status, model limits, and data handling',
              onTap: () => context.push(AppRoutes.about),
            ),
            const SizedBox(height: 24),

            // ── Privacy ───────────────────────────────────────────────
            Text('Privacy & Data', style: text.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Images are not saved unless you choose Save. Saved images stay in this app\u2019s private storage until you delete them or clear app data. The app does not upload scan images.',
              style:
                  text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: scans.isEmpty
                  ? null
                  : () => _confirmDelete(context, ref),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete all saved images'),
            ),
            const SizedBox(height: 10),
            Text(
              'No notifications, language, or theme preference is shown until that feature is supported.',
              style: text.bodySmall
                  ?.copyWith(color: AppColors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  int _computeStreak(List<DateTime> dates) {
    if (dates.isEmpty) return 0;
    final days = dates
        .map((d) => DateTime(d.year, d.month, d.day))
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));
    int streak = 0;
    var cursor = DateTime(
        DateTime.now().year, DateTime.now().month, DateTime.now().day);
    for (final day in days) {
      if (day == cursor || day == cursor.subtract(const Duration(days: 1))) {
        streak++;
        cursor = day;
      } else {
        break;
      }
    }
    return streak;
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all saved images?'),
        content: const Text(
            'This removes saved scan images and records from this device.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete all')),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(historyProvider.notifier).clearHistory();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stat pill widget
// ─────────────────────────────────────────────────────────────────────────────
class _StatPill extends StatelessWidget {
  const _StatPill(
      {required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Container(
        padding:
            const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(value,
                style: text.headlineSmall?.copyWith(
                    color: color, fontWeight: FontWeight.w800),
                textAlign: TextAlign.center),
            const SizedBox(height: 2),
            Text(label,
                style: text.labelSmall
                    ?.copyWith(color: AppColors.onSurfaceVariant),
                textAlign: TextAlign.center,
                maxLines: 2),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Profile action row
// ─────────────────────────────────────────────────────────────────────────────
class _ProfileAction extends StatelessWidget {
  const _ProfileAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: Icon(icon, color: AppColors.primary),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}
