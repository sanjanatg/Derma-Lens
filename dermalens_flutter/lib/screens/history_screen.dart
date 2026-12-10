import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:dermalens_app/app_router.dart';
import 'package:dermalens_app/data/lesion_classes.dart';
import 'package:dermalens_app/models/analysis_result.dart';
import 'package:dermalens_app/providers/analysis_provider.dart';
import 'package:dermalens_app/providers/history_provider.dart';
import 'package:dermalens_app/theme/app_theme.dart';

/// Filter categories shown in the chip row.
enum _HistoryFilter { all, highRisk, benign, recent }

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  _HistoryFilter _filter = _HistoryFilter.all;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<AnalysisResult> _filtered(List<AnalysisResult> scans) {
    var list = scans;
    // Search
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      list = list.where((s) {
        final label = s.predictedClassIndex >= 0 &&
                s.predictedClassIndex < lesionClasses.length
            ? lesionClasses[s.predictedClassIndex].title.toLowerCase()
            : '';
        return label.contains(q);
      }).toList();
    }
    // Filter chip
    switch (_filter) {
      case _HistoryFilter.highRisk:
        list = list
            .where((s) => s.predictedClassIndex >= 0 &&
                s.predictedClassIndex <= 3)
            .toList();
        break;
      case _HistoryFilter.benign:
        list = list
            .where((s) => s.predictedClassIndex >= 4 &&
                s.predictedClassIndex <= 7)
            .toList();
        break;
      case _HistoryFilter.recent:
        final cutoff =
            DateTime.now().subtract(const Duration(days: 7));
        list = list.where((s) => s.date.isAfter(cutoff)).toList();
        break;
      case _HistoryFilter.all:
        break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final scans = ref.watch(historyProvider);
    final ready = ref.read(historyProvider.notifier).ready;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Scan History'),
        actions: [
          if (scans.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_rounded),
              tooltip: 'Clear all scans',
              onPressed: () => _confirmClear(context, ref),
            ),
        ],
      ),
      body: FutureBuilder<void>(
        future: ready,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (scans.isEmpty) {
            return _EmptyHistory(onScan: () => context.go(AppRoutes.scan));
          }

          final filtered = _filtered(scans);

          return Column(
            children: [
              // ── Search bar ──────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search scans…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: AppColors.surfaceContainerLowest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(99),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                  ),
                ),
              ),
              // ── Filter chips ────────────────────────────────────────
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: 'All Scans',
                        selected: _filter == _HistoryFilter.all,
                        onTap: () =>
                            setState(() => _filter = _HistoryFilter.all),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'High Risk',
                        selected: _filter == _HistoryFilter.highRisk,
                        onTap: () => setState(
                            () => _filter = _HistoryFilter.highRisk),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'Benign',
                        selected: _filter == _HistoryFilter.benign,
                        onTap: () => setState(
                            () => _filter = _HistoryFilter.benign),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'Recent',
                        selected: _filter == _HistoryFilter.recent,
                        onTap: () => setState(
                            () => _filter = _HistoryFilter.recent),
                      ),
                    ],
                  ),
                ),
              ),
              // ── List ────────────────────────────────────────────────
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text('No scans match.',
                            style: text.bodyMedium?.copyWith(
                                color: AppColors.onSurfaceVariant)),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final scan = filtered[index];
                          final isMalignant =
                              scan.predictedClassIndex >= 0 &&
                                  scan.predictedClassIndex <= 3;
                          final label = scan.predictedClassIndex >= 0 &&
                                  scan.predictedClassIndex <
                                      lesionClasses.length
                              ? lesionClasses[scan.predictedClassIndex]
                                  .title
                              : 'No ranked output';
                          return Padding(
                            padding:
                                const EdgeInsets.only(bottom: 10),
                            child: _HistoryCard(
                              scan: scan,
                              label: label,
                              isMalignant: isMalignant,
                              onTap: () {
                                ref
                                    .read(analysisResultProvider
                                        .notifier)
                                    .state = scan;
                                context.push(AppRoutes.results);
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear History?'),
        content:
            const Text('This will delete all saved scans permanently.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      ref.read(historyProvider.notifier).clearHistory();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// History Card — Stitch "chestnut" card style
// ─────────────────────────────────────────────────────────────────────────────
class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.scan,
    required this.label,
    required this.isMalignant,
    required this.onTap,
  });

  final AnalysisResult scan;
  final String label;
  final bool isMalignant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final badgeColor =
        isMalignant ? AppColors.malignant : AppColors.primary;
    final badgeLabel = isMalignant ? 'HIGH RISK' : 'BENIGN';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.chestnut,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(
                File(scan.imagePath),
                width: 64,
                height: 64,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 64,
                  height: 64,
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(label,
                            style: text.titleSmall
                                ?.copyWith(color: Colors.white),
                            overflow: TextOverflow.ellipsis),
                      ),
                      Text(_dateShort(scan.date),
                          style: text.bodySmall
                              ?.copyWith(color: Colors.white60)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: badgeColor,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(badgeLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        )),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, color: Colors.white38),
          ],
        ),
      ),
    );
  }

  String _dateShort(DateTime date) =>
      '${_mon(date.month)} ${date.day}';

  String _mon(int m) => const [
        '',
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ][m];
}

// ─────────────────────────────────────────────────────────────────────────────
// Filter chip
// ─────────────────────────────────────────────────────────────────────────────
class _FilterChip extends StatelessWidget {
  const _FilterChip(
      {required this.label,
      required this.selected,
      required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primaryContainer
                : AppColors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight:
                  selected ? FontWeight.w700 : FontWeight.w500,
              color: selected
                  ? AppColors.onPrimaryContainer
                  : AppColors.onSurfaceVariant,
            ),
          ),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty state
// ─────────────────────────────────────────────────────────────────────────────
class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory({required this.onScan});
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 44,
            backgroundColor: AppColors.surfaceContainer,
            child: const Icon(Icons.eco_rounded,
                color: AppColors.primary, size: 36),
          ),
          const SizedBox(height: 16),
          Text('No scans yet.',
              style: text.titleMedium),
          const SizedBox(height: 6),
          Text(
            'Start your first scan to begin\nmonitoring your skin health.',
            style: text.bodySmall
                ?.copyWith(color: AppColors.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onScan,
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              minimumSize: const Size(180, 48),
            ),
            child: const Text('Start Scan'),
          ),
        ],
      ),
    );
  }
}
