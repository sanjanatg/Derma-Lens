import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:dermalens_app/app_router.dart';
import 'package:dermalens_app/theme/app_theme.dart';

/// Pre-scan symptom intake — stepped form that leads into the scan.
/// Note: symptom info is for user reference only; it is NOT fed to the model.
class SymptomCheckerScreen extends StatefulWidget {
  const SymptomCheckerScreen({super.key});

  @override
  State<SymptomCheckerScreen> createState() => _SymptomCheckerScreenState();
}

class _SymptomCheckerScreenState extends State<SymptomCheckerScreen> {
  // Step 01 — body region
  String? _region;

  // Step 02 — duration
  String? _duration;

  // Step 03 — changes (multi-select)
  final _changes = <String>{};

  static const _regions = [
    'Head / Scalp',
    'Face',
    'Neck',
    'Chest / Torso',
    'Back',
    'Arm',
    'Hand',
    'Leg',
    'Foot',
    'Other',
  ];

  static const _durations = ['<1 week', '1–4 weeks', '1+ months'];

  static const _changeOptions = [
    ('Growing', Icons.trending_up_rounded),
    ('Bleeding', Icons.water_drop_outlined),
    ('Itching', Icons.back_hand_outlined),
    ('Color change', Icons.color_lens_outlined),
    ('None', Icons.check_circle_outline_rounded),
  ];

  Future<void> _copyNote() async {
    final parts = <String>[
      if (_region != null) 'Region: $_region',
      if (_duration != null) 'Duration: $_duration',
      if (_changes.isNotEmpty) 'Changes: ${_changes.join(', ')}',
    ];
    if (parts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one option first.')),
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: parts.join('\n')));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Note copied — not saved or analyzed by DermaLens.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: Row(
          children: [
            Semantics(
              image: true,
              label: 'DermaLens logo',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/AI Dermatology Leaf Lens.png',
                  width: 28,
                  height: 28,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Text('DermaLens'),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.surfaceContainerHigh,
              child: const Icon(Icons.person_outline_rounded,
                  size: 20, color: AppColors.onSurfaceVariant),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          // ── Page header ─────────────────────────────────────────────
          Text('Symptom Checker', style: text.headlineMedium),
          const SizedBox(height: 6),
          Text(
            'Help us understand the context of your scan. This information stays on your device and is not analyzed by the model.',
            style:
                text.bodyMedium?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 28),

          // ── STEP 01 — Where is the lesion? ──────────────────────────
          _StepLabel(number: '01', title: 'Where is the lesion?'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _regions.map((r) {
              final sel = _region == r;
              return GestureDetector(
                onTap: () => setState(() => _region = sel ? null : r),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: sel
                        ? AppColors.primaryContainer
                        : AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: sel
                          ? AppColors.primaryContainer
                          : AppColors.outlineVariant,
                    ),
                  ),
                  child: Text(r,
                      style: text.bodyMedium?.copyWith(
                        color: sel
                            ? AppColors.onPrimaryContainer
                            : AppColors.onSurface,
                        fontWeight:
                            sel ? FontWeight.w700 : FontWeight.w400,
                      )),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Text('Tap a region to select',
              style: text.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontStyle: FontStyle.italic)),
          const SizedBox(height: 28),

          // ── STEP 02 — Duration ───────────────────────────────────────
          _StepLabel(number: '02', title: 'How long have you noticed it?'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _durations.map((d) {
              final sel = _duration == d;
              return GestureDetector(
                onTap: () => setState(() => _duration = sel ? null : d),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 12),
                  decoration: BoxDecoration(
                    color: sel
                        ? AppColors.onSurface
                        : AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: sel
                          ? AppColors.onSurface
                          : AppColors.outlineVariant,
                    ),
                  ),
                  child: Text(d,
                      style: text.bodyMedium?.copyWith(
                        color: sel ? Colors.white : AppColors.onSurface,
                        fontWeight:
                            sel ? FontWeight.w700 : FontWeight.w400,
                      )),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 28),

          // ── STEP 03 — Changes ────────────────────────────────────────
          _StepLabel(number: '03', title: 'Any changes recently?'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _changeOptions.map((opt) {
              final sel = _changes.contains(opt.$1);
              return GestureDetector(
                onTap: () => setState(() {
                  if (opt.$1 == 'None') {
                    _changes.clear();
                    _changes.add('None');
                  } else {
                    _changes.remove('None');
                    if (sel) {
                      _changes.remove(opt.$1);
                    } else {
                      _changes.add(opt.$1);
                    }
                  }
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: sel
                        ? AppColors.primaryFixed
                        : AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: sel
                          ? AppColors.primary
                          : AppColors.outlineVariant,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(opt.$2,
                          size: 16,
                          color: sel
                              ? AppColors.onPrimaryContainer
                              : AppColors.onSurfaceVariant),
                      const SizedBox(width: 6),
                      Text(opt.$1,
                          style: text.bodyMedium?.copyWith(
                            color: sel
                                ? AppColors.onPrimaryContainer
                                : AppColors.onSurface,
                            fontWeight: sel
                                ? FontWeight.w700
                                : FontWeight.w400,
                          )),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 32),

          // ── Primary CTA — go directly to scan ───────────────────────
          FilledButton.icon(
            onPressed: () => context.go(AppRoutes.scan),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.onSurface,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 58),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.center_focus_weak_rounded),
            label: const Text('Analyse Symptoms + Scan'),
          ),
          const SizedBox(height: 10),

          // ── Secondary — skip ─────────────────────────────────────────
          TextButton(
            onPressed: () => context.go(AppRoutes.scan),
            child: const Text('Skip to direct scan'),
          ),
          const SizedBox(height: 10),

          // ── Copy note ────────────────────────────────────────────────
          OutlinedButton.icon(
            onPressed: _copyNote,
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy note to clipboard'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Step label widget
// ─────────────────────────────────────────────────────────────────────────────
class _StepLabel extends StatelessWidget {
  const _StepLabel({required this.number, required this.title});
  final String number;
  final String title;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('STEP $number',
            style: text.labelSmall?.copyWith(
              color: AppColors.primary,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w700,
            )),
        const SizedBox(height: 2),
        Text(title, style: text.titleLarge),
      ],
    );
  }
}
