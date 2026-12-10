import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:dermalens_app/app_router.dart';
import 'package:dermalens_app/theme/app_theme.dart';

class DermatologistScreen extends StatefulWidget {
  const DermatologistScreen({super.key});

  @override
  State<DermatologistScreen> createState() => _DermatologistScreenState();
}

class _DermatologistScreenState extends State<DermatologistScreen> {
  final _locationController = TextEditingController();
  bool _openingMap = false;

  @override
  void dispose() {
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _openMapSearch() async {
    if (_openingMap) return;
    setState(() => _openingMap = true);
    final location = _locationController.text.trim();
    final query = location.isEmpty
        ? 'dermatologist near me'
        : 'dermatologist near $location';
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': query,
    });
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open a map app or browser.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open a map app or browser.')),
        );
      }
    } finally {
      if (mounted) setState(() => _openingMap = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Find a Dermatologist'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.profile);
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // ── Hero card ───────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.primaryFixed,
                  child: const Icon(Icons.location_searching_rounded,
                      color: AppColors.onPrimaryContainer),
                ),
                const SizedBox(height: 14),
                Text('Find nearby clinicians',
                    style: text.headlineSmall),
                const SizedBox(height: 6),
                Text(
                  'DermaLens does not maintain a verified provider directory. Results come from the map service you choose.',
                  style: text.bodySmall
                      ?.copyWith(color: AppColors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // ── Search input ────────────────────────────────────────────
          TextField(
            controller: _locationController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _openMapSearch(),
            decoration: InputDecoration(
              labelText: 'Area, city, or postal code (optional)',
              hintText: 'For example, Bengaluru',
              prefixIcon: const Icon(Icons.search_rounded),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // ── CTA button ──────────────────────────────────────────────
          FilledButton.icon(
            onPressed: _openingMap ? null : _openMapSearch,
            icon: _openingMap
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.open_in_new_rounded),
            label: const Text('Search Maps'),
          ),
          const SizedBox(height: 20),
          // ── Disclaimer ──────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFEAE6DC),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline,
                    color: AppColors.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Your location is not requested by DermaLens. Search results, distance, availability, and booking are provided by the external map service.',
                    style: text.bodySmall?.copyWith(height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // ── Quick tips ──────────────────────────────────────────────
          Text('What to look for', style: text.titleMedium),
          const SizedBox(height: 10),
          ...const [
            _Tip(
                icon: Icons.verified_outlined,
                text:
                    'Confirm the clinician is a licensed dermatologist in your area.'),
            _Tip(
                icon: Icons.calendar_month_outlined,
                text:
                    'Check availability and confirm the appointment directly.'),
            _Tip(
                icon: Icons.photo_camera_outlined,
                text:
                    'Bring the PDF report from DermaLens as a research reference — not a diagnosis.'),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tip row widget
// ─────────────────────────────────────────────────────────────────────────────
class _Tip extends StatelessWidget {
  const _Tip({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primary, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(height: 1.5)),
            ),
          ],
        ),
      );
}
