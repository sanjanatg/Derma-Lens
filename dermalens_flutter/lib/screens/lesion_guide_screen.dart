import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:dermalens_app/data/lesion_classes.dart';
import 'package:dermalens_app/theme/app_theme.dart';

/// Lesion Guide — 2-column card grid (strictly 8 classes, NO Bowen's Disease).
/// No clinical photographs — uses colored icon tiles per GEMINI.md rules.
class LesionGuideScreen extends StatefulWidget {
  const LesionGuideScreen({super.key});

  @override
  State<LesionGuideScreen> createState() => _LesionGuideScreenState();
}

enum _LesionFilter { all, malignant, benign }

class _LesionGuideScreenState extends State<LesionGuideScreen> {
  _LesionFilter _filter = _LesionFilter.all;

  static final _aadAbcde = Uri.parse(
      'https://www.aad.org/public/diseases/skin-cancer/abcdes-melanoma');
  static final _nhsMelanoma = Uri.parse(
      'https://www.nhs.uk/conditions/melanoma-skin-cancer/symptoms/');

  Future<void> _openSource(BuildContext context, Uri uri) async {
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this source.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this source.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    // Strictly 8 classes, indices 0-7. isMalignant = index <= 3.
    final filtered = lesionClasses.asMap().entries.where((e) {
      final mal = e.key <= 3;
      if (_filter == _LesionFilter.malignant) return mal;
      if (_filter == _LesionFilter.benign) return !mal;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset(
                'assets/AI Dermatology Leaf Lens.png',
                width: 26,
                height: 26,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 8),
            const Text('DermaLens'),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding:
                const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Lesion Guide', style: text.headlineMedium),
                const SizedBox(height: 4),
                Text(
                  'Know what to look for. Early detection and understanding your skin is the first step toward lasting health.',
                  style: text.bodySmall
                      ?.copyWith(color: AppColors.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                // ── Filter chips ───────────────────────────────────────
                Row(
                  children: [
                    _FilterPill(
                        label: 'All',
                        selected: _filter == _LesionFilter.all,
                        onTap: () =>
                            setState(() => _filter = _LesionFilter.all)),
                    const SizedBox(width: 8),
                    _FilterPill(
                        label: 'Malignant',
                        selected: _filter == _LesionFilter.malignant,
                        onTap: () => setState(
                            () => _filter = _LesionFilter.malignant)),
                    const SizedBox(width: 8),
                    _FilterPill(
                        label: 'Benign',
                        selected: _filter == _LesionFilter.benign,
                        onTap: () => setState(
                            () => _filter = _LesionFilter.benign)),
                  ],
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),

          // ── 2-column grid ──────────────────────────────────────────
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.82,
              ),
              itemCount: filtered.length + 1, // +1 for ABCDE card at end
              itemBuilder: (context, i) {
                if (i < filtered.length) {
                  final entry = filtered[i];
                  return _LesionGridCard(
                    index: entry.key,
                    info: entry.value,
                    onTap: () => _showDetail(context, entry.key, entry.value),
                  );
                }
                // Self-examination advice footer card spanning conceptually
                return _SelfExamCard(
                  onAad: () => _openSource(context, _aadAbcde),
                  onNhs: () => _openSource(context, _nhsMelanoma),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showDetail(BuildContext context, int index, LesionClassInfo info) {
    final isMalignant = index <= 3;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.outlineVariant,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                _LesionIconTile(index: index, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(info.code,
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(
                                color: isMalignant
                                    ? AppColors.malignant
                                    : AppColors.benign,
                                letterSpacing: 1.2,
                              )),
                      Text(info.title,
                          style:
                              Theme.of(context).textTheme.headlineSmall),
                      _BadgePill(isMalignant: isMalignant),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(info.description,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(height: 1.55)),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(info.sourceUrl),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(info.sourceName),
            ),
            const SizedBox(height: 10),
            Text(
              'Educational reference only — not a substitute for professional assessment.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 2-column lesion card
// ─────────────────────────────────────────────────────────────────────────────
class _LesionGridCard extends StatelessWidget {
  const _LesionGridCard({
    required this.index,
    required this.info,
    required this.onTap,
  });
  final int index;
  final LesionClassInfo info;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isMalignant = index <= 3;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Coloured icon tile (no clinical photos per GEMINI.md)
            Expanded(
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(14)),
                child: _LesionIconTile(index: index),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(info.code,
                          style: text.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          )),
                      const SizedBox(width: 6),
                      _BadgePill(isMalignant: isMalignant),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(info.title,
                      style: text.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Coloured icon tile (replaces clinical photos)
// ─────────────────────────────────────────────────────────────────────────────
class _LesionIconTile extends StatelessWidget {
  const _LesionIconTile({required this.index, this.size});
  final int index;
  final double? size;

  static const _palette = [
    Color(0xFF8B2020), // MEL — dark red
    Color(0xFFB04040), // BCC — red-brown
    Color(0xFFB06020), // SCC — amber-brown
    Color(0xFFD4903A), // AK  — tan-gold
    Color(0xFF5A6241), // NV  — sage
    Color(0xFF7A8A5A), // BKL — olive
    Color(0xFF8A7060), // DF  — dusty taupe
    Color(0xFF5B3A7A), // VASC— purple
  ];

  static const _icons = [
    Icons.warning_amber_rounded,       // MEL
    Icons.hexagon_outlined,            // BCC
    Icons.layers_outlined,             // SCC
    Icons.wb_sunny_outlined,           // AK
    Icons.circle_outlined,             // NV
    Icons.texture_rounded,             // BKL
    Icons.blur_circular_rounded,       // DF
    Icons.water_drop_outlined,         // VASC
  ];

  @override
  Widget build(BuildContext context) {
    final color = _palette[index.clamp(0, 7)];
    final icon = _icons[index.clamp(0, 7)];
    final s = size;
    if (s != null) {
      return Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: color, size: s * 0.52),
      );
    }
    return Container(
      color: color.withValues(alpha: 0.12),
      child: Center(child: Icon(icon, color: color, size: 40)),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Risk badge pill
// ─────────────────────────────────────────────────────────────────────────────
class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.isMalignant});
  final bool isMalignant;

  @override
  Widget build(BuildContext context) {
    final label = isMalignant ? 'HIGH RISK' : 'BENIGN';
    final bg = isMalignant ? AppColors.malignantBg : AppColors.benignBg;
    final fg = isMalignant ? AppColors.malignant : AppColors.benign;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: fg,
              letterSpacing: 0.5)),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Self-exam card (shown as last item)
// ─────────────────────────────────────────────────────────────────────────────
class _SelfExamCard extends StatelessWidget {
  const _SelfExamCard({required this.onAad, required this.onNhs});
  final VoidCallback onAad;
  final VoidCallback onNhs;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEAE6DC),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline,
                  size: 16, color: AppColors.primary),
              const SizedBox(width: 6),
              Text('Self-Examination Advice',
                  style: text.labelMedium
                      ?.copyWith(color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'While this guide provides general information, it is not a substitute for professional diagnosis.',
            style: text.bodySmall?.copyWith(height: 1.4),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: onAad,
            child: Text('AAD — ABCDEs',
                style: text.labelSmall?.copyWith(
                  color: AppColors.primary,
                  decoration: TextDecoration.underline,
                )),
          ),
          const SizedBox(height: 2),
          GestureDetector(
            onTap: onNhs,
            child: Text('NHS — Melanoma symptoms',
                style: text.labelSmall?.copyWith(
                  color: AppColors.primary,
                  decoration: TextDecoration.underline,
                )),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Filter pill
// ─────────────────────────────────────────────────────────────────────────────
class _FilterPill extends StatelessWidget {
  const _FilterPill(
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
          child: Text(label,
              style: TextStyle(
                fontSize: 13,
                fontWeight:
                    selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? AppColors.onPrimaryContainer
                    : AppColors.onSurfaceVariant,
              )),
        ),
      );
}
